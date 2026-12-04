module ZakatHelper
  STATUS_TONES = {
    zakatable: :success,
    exempt: :neutral,
    needs_review: :warning,
    unsupported: :neutral
  }.freeze

  def zakat_status_pill(status)
    render DS::Pill.new(label: t("zakat.statuses.#{status}"), tone: STATUS_TONES.fetch(status), size: :sm)
  end
end
