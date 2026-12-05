# What the Zakat page shows before the calculation runs: the user's own
# accounts grouped by Zakat category with their classification, the metal
# prices, and the nisab threshold for the chosen basis. It computes no Zakat.
class Zakat::Overview
  GROUPS = %i[cash gold silver property debts other].freeze
  # Expenses offered for linking as a payment: the latest, from the last
  # Hijri year.
  LINKABLE_YEARS = 1
  LINKABLE_LIMIT = 50

  Row = Data.define(:account, :classification)
  # Something the user can act on to make the estimate complete or to move a
  # hawl forward. kind: :completed_hawls, :account_review, :missing_data,
  # :nisab_price or :start_unknown.
  ReadinessItem = Data.define(:kind, :account, :reason, :date, :count) do
    def initialize(kind:, account: nil, reason: nil, date: nil, count: nil)
      super
    end
  end
  Nisab = Data.define(:basis, :grams, :price) do
    def value
      price&.value_of(grams)
    end
  end

  attr_reader :user, :as_of

  def initialize(user:, as_of: Date.current)
    @user = user
    @as_of = as_of
  end

  def currency
    user.family.currency
  end

  def metal_prices
    @metal_prices ||= ZakatAssetProfile::METALS.index_with do |metal|
      Zakat::MetalPrice.find(family: user.family, metal: metal, currency: currency, date: as_of)
    end
  end

  # Today's nisab, priced as an assessment is: a local price entered for
  # today, otherwise the latest market price.
  def nisab
    basis = user.zakat_nisab_basis
    grams = basis == "gold" ? Zakat::Rules::CASH_NISAB_GOLD_GRAMS : Zakat::Rules::SILVER_NISAB_GRAMS
    price = Zakat::MetalPrice.for_assessment(family: user.family, metal: basis, currency: currency, date: as_of)
    Nisab.new(basis: basis, grams: grams, price: price)
  end

  # The estimate on the user's net zakatable wealth. Disabled (closed or
  # sold) accounts are included so their history still counts up to the day
  # they were disabled.
  def calculation
    @calculation ||= begin
      counted = rows.select { |row| row.classification.status == :zakatable }.map(&:account)
      metals, accounts = counted.partition { |account| account.accountable_type == "OtherAsset" }
      debts = rows.select { |row| row.classification.status == :deductible }.map(&:account)
      Zakat::Calculation.new(user: user, accounts: accounts, debts: debts, metals: metals, as_of: as_of)
    end
  end

  # The line-by-line estimate on a date: a hawl's completion date, or today.
  def breakdown(date = as_of)
    @breakdowns ||= {}
    @breakdowns[date] ||= Zakat::Breakdown.new(overview: self, date: date)
  end

  # Why the estimate may be incomplete: accounts left out until reviewed, a
  # day in the running hawl (or today) that could not be valued, or a hawl
  # that may have started earlier.
  def incomplete_reasons
    current = calculation.current_hawl
    [
      (:needs_review if needs_review_count.positive?),
      (:missing_data if calculation.relevant_gap),
      (:start_unknown if current&.may_have_started_earlier)
    ].compact
  end

  # Where the user stands today, from the calculation:
  # - in_progress: a hawl is running and every day of it was valued
  # - unverified:  a hawl is running, but some days lack data or it may have
  #                started earlier than Sure can see
  # - below_nisab: today's net is known and below the nisab, so no hawl runs
  # - undetermined: today cannot be valued, so Sure cannot tell
  def status
    current = calculation.current_hawl
    if current
      current.continuity_unverified? || current.may_have_started_earlier ? :unverified : :in_progress
    elsif calculation.today_unknown?
      :undetermined
    else
      :below_nisab
    end
  end

  def hawl_cycle
    @hawl_cycle ||= Zakat::HawlCycle.for(calculation.current_hawl)
  end

  # What needs the user's attention, most pressing first. Each item points at
  # an existing form; nothing here is scored.
  def readiness_items
    @readiness_items ||= begin
      current = calculation.current_hawl
      gap = calculation.relevant_gap
      hawls = unrecorded_hawls
      items = []
      items << ReadinessItem.new(kind: :completed_hawls, count: hawls.size) if hawls.any?
      account_groups.values.flatten.select { |row| row.classification.status == :needs_review }.each do |row|
        items << ReadinessItem.new(kind: :account_review, account: row.account, reason: row.classification.reason)
      end
      items << ReadinessItem.new(kind: :missing_data, reason: gap.reason, date: gap.date) if gap
      items << ReadinessItem.new(kind: :nisab_price, reason: nisab.basis) if nisab.price.nil? && gap&.reason != :price
      items << ReadinessItem.new(kind: :start_unknown, date: current.start_date) if current&.may_have_started_earlier && calculation.confirmable_start_range
      items
    end
  end

  # Completed hawls the user has recorded, most recent first. They stay
  # listed whatever the calculation shows today.
  def assessments
    @assessments ||= user.zakat_assessments.recent_first.includes(payments: { entry: :account }).to_a
  end

  # Remember completed periods shown for review. Amounts and eligibility
  # always come from the current calculation.
  def remember_completed_hawls
    dates = calculation.completed_hawls.map { |hawl| [ hawl.start_date.iso8601, hawl.end_date.iso8601 ] }
    recorded = assessments.map { |assessment| assessment.hawl_end_date.iso8601 }
    pending = user.preferences&.fetch("zakat_pending_hawls", []) || []
    return if pending == retained_periods(pending | dates, recorded)

    user.with_locked_preferences do |prefs|
      prefs["zakat_pending_hawls"] = retained_periods(prefs.fetch("zakat_pending_hawls", []) | dates, recorded)
    end
  end

  def unrecorded_hawls
    recorded = assessments.map(&:hawl_end_date).to_set
    current = calculation.completed_hawls
    pending = user.preferences&.fetch("zakat_pending_hawls", []) || []
    saved = retained_periods(pending, recorded.map(&:iso8601)).map do |start, finish|
      start = Date.iso8601(start)
      finish = Date.iso8601(finish)
      hawl = calculation.completed_hawl_on(finish)
      if hawl&.start_date == start
        hawl
      else
        Zakat::Calculation::Hawl.new(start_date: start, end_date: finish, total: nil, nisab: nil,
          price: nil, may_have_started_earlier: false, start_confirmed: false, unverified_days: 0, first_unverified_on: nil)
      end
    end
    (current + saved).uniq { |hawl| [ hawl.start_date, hawl.end_date ] }
      .reject { |hawl| recorded.include?(hawl.end_date) }.sort_by(&:end_date).reverse
  end

  def period_changed?(hawl)
    calculation.completed_hawl_on(hawl.end_date)&.start_date != hawl.start_date
  end

  # What the user must confirm before recording a completed hawl: the market
  # value of any property held for resale, and their wealth on days without
  # data.
  def required_confirmations(hawl)
    [
      (:valuations_confirmed if breakdown(hawl.end_date).property.any?),
      (:continuity_confirmed if hawl.continuity_unverified?)
    ].compact
  end

  # A recorded hawl, other than this hawl itself, whose period overlaps it.
  # Recording both would count the same months twice, so such a hawl cannot
  # be recorded.
  def overlapping_assessment(hawl)
    assessments.find do |assessment|
      assessment.hawl_end_date != hawl.end_date && assessment.overlaps?(hawl.start_date, hawl.end_date)
    end
  end

  # The recalculated hawl for a recorded assessment, if it still completes on
  # the same date.
  def hawl_for(assessment)
    calculation.completed_hawl_on(assessment.hawl_end_date)
  end

  # Recent expense transactions in the user's own accounts that can be linked
  # as a Zakat payment (each one only once).
  def linkable_expenses
    @linkable_expenses ||= ZakatPayment.eligible_expenses(user)
      .where(date: Zakat::HijriCalendar.add_years(as_of, -LINKABLE_YEARS)..as_of)
      .where.not(id: ZakatPayment.where.not(entry_id: nil).select(:entry_id))
      .includes(:account).order(date: :desc).limit(LINKABLE_LIMIT).to_a
  end

  # The user's own visible accounts, grouped and classified. Accounts shared
  # with the user but owned by someone else are not theirs to pay Zakat on.
  def account_groups
    @account_groups ||= begin
      groups = rows.select { |row| row.account.status.in?(Account::VISIBLE_STATUSES) }.group_by { |row| group_for(row.account) }
      GROUPS.index_with { |group| groups.fetch(group, []) }
    end
  end

  # The rows listed under the given categories: those Sure assesses.
  def section_rows(*groups)
    groups.flat_map { |group| account_groups.fetch(group) }.reject { |row| unassessed?(row) }
  end

  # Rows listed apart as not included: accounts outside every category, and
  # those Sure does not assess (shared, or owned by someone else).
  def left_out_rows
    (GROUPS - [ :other ]).flat_map { |group| account_groups.fetch(group) }.select { |row| unassessed?(row) } + account_groups[:other]
  end

  def needs_review_count
    account_groups.values.flatten.count { |row| row.classification.status == :needs_review }
  end

  # The user's own accounts, classified, including disabled ones; accounts
  # being deleted are left out.
  def rows
    @rows ||= begin
      classifier = Zakat::AssetClassifier.new(user: user)
      user.accessible_accounts.where(owner: user).where.not(status: "pending_deletion")
        .includes(:zakat_asset_profile, :accountable).alphabetically
        .map { |account| Row.new(account: account, classification: classifier.classify(account)) }
    end
  end

  private

    def retained_periods(periods, recorded)
      periods.reject do |start, finish|
        recorded.include?(finish) || calculation.interrupted_between?(Date.iso8601(start), Date.iso8601(finish))
      end
    end
    def unassessed?(row)
      row.classification.status == :unsupported
    end

    def group_for(account)
      case account.accountable_type
      when "Depository" then :cash
      when "Property" then :property
      when "CreditCard", "Loan", "OtherLiability" then :debts
      when "OtherAsset"
        account.zakat_asset_profile&.metal&.to_sym || :other
      else :other
      end
    end
end
