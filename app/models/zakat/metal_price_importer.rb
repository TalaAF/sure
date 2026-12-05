# Imports daily gold and silver prices from MetalpriceAPI, stored as XAU→USD
# and XAG→USD exchange rates per troy ounce, one row per day the API
# publishes. Stored prices are kept, so history builds up day by day.
#
# Fetch recent gaps first and use at most one extra request to recover
# older dates. Each request covers up to five days for one metal. At three
# requests per daily run, a 31-day month uses at most 93 requests.
#
# It also imports Sure's USD exchange rate into each Zakat user's currency for
# the same window, through Sure's configured exchange-rate provider, so prices
# can be converted. Runs from a daily job, never while a page renders.
class Zakat::MetalPriceImporter
  # Yesterday and the 28 days before it: within the free plan's 30 days with
  # a day to spare for time zones.
  BACKFILL_DAYS = 29
  CODES = Zakat::MetalPrice::CURRENCY_CODES.values

  def self.provider
    Provider::Registry.get_provider(:metalprice_api)
  end

  def initialize(provider: self.class.provider, end_date: Date.current.yesterday)
    @provider = provider
    @end_date = end_date
  end

  def import
    return unless provider

    currencies = zakat_currencies
    return if currencies.empty?

    import_prices
    import_usd_rates(currencies)
  end

  private
    attr_reader :provider, :end_date

    def earliest_date
      end_date - (BACKFILL_DAYS - 1)
    end

    def import_prices
      window = earliest_date..end_date
      stored = ExchangeRate.where(from_currency: CODES, to_currency: "USD", date: window)
        .pluck(:from_currency, :date).to_set

      days_per_request = Provider::MetalpriceApi::FREE_TIMEFRAME_DAYS
      older_gaps = {}
      CODES.each do |code|
        missing = window.reject { |date| stored.include?([ code, date ]) }
        next if missing.empty?

        latest = missing.last
        recent, older = missing.partition { |date| date > latest - days_per_request }
        import_window(code, recent.first..latest)
        older_gaps[code] = older if older.any?
      end

      # Alternate priority so persistent gaps in one metal cannot starve the other.
      code = CODES.rotate(end_date.jd % CODES.size).find { |metal| older_gaps.key?(metal) }
      if code
        first = older_gaps.fetch(code).first
        last = older_gaps.fetch(code).take_while { |date| date < first + days_per_request }.last
        import_window(code, first..last)
      end
    end

    def import_window(code, dates)
      response = provider.fetch_daily_prices(start_date: dates.begin, end_date: dates.end, metals: [ code ])
      return report_failure(response.error, dates) unless response.success?

      rows = response.data.filter_map do |price|
        next unless price.metal == code && dates.cover?(price.date)

        { from_currency: code, to_currency: "USD", date: price.date, rate: price.per_troy_ounce }
      end
      ExchangeRate.insert_all(rows, unique_by: %i[from_currency to_currency date]) if rows.any?
    end

    def import_usd_rates(currencies)
      (currencies - [ "USD" ]).each do |currency|
        ExchangeRate.import_provider_rates(from: "USD", to: currency, start_date: earliest_date, end_date: end_date)
      end
    end

    def zakat_currencies
      User.where("preferences->>'zakat_enabled' = 'true'").includes(:family)
        .select(&:zakat_enabled?).map { |user| user.family.currency }.uniq
    end

    def report_failure(error, dates)
      message = "Could not import gold and silver prices: #{error&.message}"
      Rails.logger.warn(message)
      DebugLogEntry.capture(category: "zakat_metal_prices", level: "warn", message: message,
                            source: self.class.name, provider: provider,
                            metadata: { start_date: dates.begin.to_s, end_date: dates.end.to_s,
                                        error_class: error&.class&.name, failure_code: error.try(:failure_code) }.compact)
    end
end
