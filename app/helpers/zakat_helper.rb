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

  # "4 Dec 2026 (13 Jumada al-Akhirah 1448 AH)"
  def zakat_date(date)
    hijri = Zakat::HijriCalendar.to_hijri(date)
    t("zakat.dates.with_hijri", date: format_date(date), day: hijri.day,
      month: t("zakat.dates.hijri_months")[hijri.month - 1], year: hijri.year)
  end

  # Why the estimate is incomplete, as one message.
  def zakat_incomplete_message(overview)
    gap = overview.calculation.relevant_gap

    overview.incomplete_reasons.map do |reason|
      if reason == :missing_data
        t("zakat.summary.incomplete.missing_data.#{gap.reason}", date: format_date(gap.date), currency: overview.currency)
      else
        t("zakat.summary.incomplete.#{reason}")
      end
    end.join(" ")
  end

  # Where a price came from and the date it was published.
  def zakat_price_source(price)
    t("zakat.dates.price_source", source: t("zakat.metal_prices.sources.#{price.source}"), date: format_date(price.date))
  end
end
