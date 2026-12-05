module ZakatHelper
  STATUS_TONES = {
    zakatable: :success,
    deductible: :success,
    exempt: :neutral,
    not_deducted: :neutral,
    needs_review: :warning,
    unsupported: :neutral
  }.freeze

  def zakat_status_pill(status)
    render DS::Pill.new(label: t("zakat.statuses.#{status}"), tone: STATUS_TONES.fetch(status), size: :sm)
  end

  JOURNEY_TONES = {
    in_progress: :success,
    unverified: :warning,
    below_nisab: :neutral,
    undetermined: :warning
  }.freeze

  # "4 Dec 2026 (13 Jumada al-Akhirah 1448 AH)"
  def zakat_date(date)
    hijri = Zakat::HijriCalendar.to_hijri(date)
    t("zakat.dates.with_hijri", date: format_date(date), day: hijri.day,
      month: zakat_hijri_month(hijri.month), year: hijri.year)
  end

  # "13 Jumada al-Akhirah 1448 AH"
  def zakat_hijri_date(date)
    hijri = Zakat::HijriCalendar.to_hijri(date)
    t("zakat.dates.hijri", day: hijri.day, month: zakat_hijri_month(hijri.month), year: hijri.year)
  end

  def zakat_hijri_month(number)
    t("zakat.dates.hijri_months")[number - 1]
  end

  def zakat_journey_pill(status)
    render DS::Pill.new(label: t("zakat.journey.statuses.#{status}"), tone: JOURNEY_TONES.fetch(status), marker: false, show_dot: true)
  end

  # The twelve months of the running hawl for DS::SegmentRing, each titled
  # with its Hijri month and Gregorian span.
  def zakat_cycle_segments(cycle)
    (cycle&.months || Array.new(Zakat::HawlCycle::MONTHS)).map do |month|
      next { state: :upcoming } unless month

      hijri = month.hijri
      { state: month.state,
        title: t("zakat.hawl_cycle.segment_title", number: month.number, month: zakat_hijri_month(hijri.month), year: hijri.year,
                 from: format_date(month.start_date), to: format_date(month.end_date),
                 state: t("zakat.hawl_cycle.segment_states.#{month.state}")) }
    end
  end

  # Where net wealth and the nisab sit on one bar, as percentages of the
  # larger of the two: [wealth, nisab marker]. Nil when either is unknown.
  def zakat_nisab_scale(net, nisab)
    return unless net && nisab && nisab.amount.positive?

    top = [ net.amount, nisab.amount ].max
    [ [ net.amount, 0 ].max * 100 / top, nisab.amount * 100 / top ].map(&:to_f)
  end

  # How one readiness item reads and where it leads: the existing form or
  # tab that resolves it.
  def zakat_readiness(item)
    case item.kind
    when :completed_hawls
      { icon: "calendar-check", tone: :info, text: t("zakat.readiness.completed_hawls", count: item.count),
        action: t("zakat.readiness.actions.review"), href: zakat_path(tab: "history") }
    when :account_review
      { icon: "list-checks", tone: :warning,
        text: t("zakat.readiness.account_review", name: item.account.name, reason: t("zakat.reasons.#{item.reason}")),
        action: t("zakat.readiness.actions.edit_details"), href: account_zakat_profile_path(item.account, zakat_tab: "overview"), frame: :modal }
    when :missing_data
      missing_data_readiness(item)
    when :nisab_price
      { icon: "coins", tone: :warning, text: t("zakat.readiness.nisab_price.#{item.reason}"),
        action: t("zakat.readiness.actions.add_price"), href: zakat_metal_prices_path, frame: :modal }
    when :start_unknown
      { icon: "calendar-search", tone: :info, text: t("zakat.readiness.start_unknown", date: format_date(item.date)),
        action: t("zakat.readiness.actions.confirm_start"), href: hawl_start_zakat_path, frame: :modal }
    end
  end

  # Where a price came from and the date it was published.
  def zakat_price_source(price)
    t("zakat.dates.price_source", source: t("zakat.metal_prices.sources.#{price.source}"), date: format_date(price.date))
  end

  def format_zakat_amount(money)
    return unless money

    # A small remaining amount still matters when settling an assessment.
    if money.amount.nonzero? && money.amount.round.zero?
      format_money(money, strip_insignificant_zeros: true)
    else
      format_money(money, precision: 0)
    end
  end

  def zakat_debt_total(balance, currency:, date:)
    return balance if balance.currency.iso_code == currency
    return Money.new(0, currency) if balance.amount.zero?

    rate = ExchangeRate.where(from_currency: balance.currency.iso_code, to_currency: currency, date: ..date)
      .where("rate > 0").order(date: :desc).pick(:rate)
    balance.exchange_to(currency, date: date, custom_rate: rate) if rate
  end

  # Use Sure's existing payment dates for display alongside the deduction.
  def zakat_debt_due_date(account, as_of: Date.current)
    case (liability = account.accountable)
    when Loan
      liability.amortization_schedule&.next_payment(as_of)&.date
    when CreditCard
      liability.next_payment_due_date(as_of: as_of)
    end
  end

  private
    def missing_data_readiness(item)
      text = t("zakat.summary.incomplete.missing_data.#{item.reason}", date: format_date(item.date), currency: Current.family.currency)
      if item.reason == :price
        { icon: "coins", tone: :warning, text: text, action: t("zakat.readiness.actions.add_price"), href: zakat_metal_prices_path, frame: :modal }
      else
        { icon: "database", tone: :warning, text: text, action: t("zakat.readiness.actions.review_breakdown"), href: breakdown_zakat_path, frame: :drawer }
      end
    end
end
