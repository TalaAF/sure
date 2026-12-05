# What the Zakat page shows before the calculation runs: the user's own
# accounts grouped by Zakat category with their classification, the metal
# prices, and the nisab threshold for the chosen basis. It computes no Zakat.
class Zakat::Overview
  GROUPS = %i[cash gold silver property debts other].freeze
  KARATS = ZakatAssetProfile::KARATS
  # Expenses offered for linking as a payment: the latest, from the last
  # Hijri year.
  LINKABLE_YEARS = 1
  LINKABLE_LIMIT = 50

  Row = Data.define(:account, :classification)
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
  # day that could not be valued, or a hawl that may have started earlier.
  def incomplete_reasons
    current = calculation.current_hawl
    [
      (:needs_review if needs_review_count.positive?),
      (:missing_data if calculation.gap),
      (:start_unknown if current&.may_have_started_earlier)
    ].compact
  end

  # Completed hawls the user has recorded, most recent first. They stay
  # listed whatever the calculation shows today.
  def assessments
    @assessments ||= user.zakat_assessments.recent_first.includes(payments: :entry).to_a
  end

  # Completed hawls not recorded yet. They stay listed until the user reviews
  # and records them.
  def unrecorded_hawls
    recorded = assessments.map(&:hawl_end_date).to_set
    calculation.completed_hawls.reject { |hawl| recorded.include?(hawl.end_date) }.reverse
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

  # The recalculated hawl for a recorded assessment, if it still completes on
  # the same date.
  def hawl_for(assessment)
    calculation.completed_hawls.find { |hawl| hawl.end_date == assessment.hawl_end_date }
  end

  # Recent expense transactions in the user's own accounts that can be linked
  # as a Zakat payment (each one only once).
  def linkable_expenses
    @linkable_expenses ||= Entry.where(account_id: user.accessible_accounts.where(owner: user).select(:id))
      .where(entryable_type: "Transaction").where("entries.amount > 0")
      .where(date: Zakat::HijriCalendar.add_years(as_of, -LINKABLE_YEARS)..as_of)
      .where.not(id: ZakatPayment.where.not(entry_id: nil).select(:entry_id))
      .includes(:account).order(date: :desc).limit(LINKABLE_LIMIT).to_a
  end

  # Price per gram of gold at each common karat, derived from the pure price.
  def karat_prices
    gold = metal_prices["gold"]
    return {} unless gold

    KARATS.index_with { |karat| gold.per_gram * karat / BigDecimal(24) }
  end

  # The user's own visible accounts, grouped and classified. Accounts shared
  # with the user but owned by someone else are not theirs to pay Zakat on.
  def account_groups
    @account_groups ||= begin
      groups = rows.select { |row| row.account.status.in?(Account::VISIBLE_STATUSES) }.group_by { |row| group_for(row.account) }
      GROUPS.index_with { |group| groups.fetch(group, []) }
    end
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
