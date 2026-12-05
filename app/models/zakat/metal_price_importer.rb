# Imports daily gold and silver prices from MetalpriceAPI, stored as XAU→USD
# and XAG→USD exchange rates per troy ounce, one row per day the API
# publishes. Stored prices are kept, so history builds up day by day.
#
# The free plan serves only the last 30 days, so the first run (and a run
# after a long outage) fetches at most that window; earlier days stay without
# a price. Later runs fetch from the first missing date in that window: two
# requests a day, one per metal. A date's price is final from 00:05 GMT the
# next day, so imports stop at yesterday.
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
      start_date = window.find { |date| CODES.any? { |code| !stored.include?([ code, date ]) } }
      return unless start_date

      response = provider.fetch_daily_prices(start_date: start_date, end_date: end_date)
      return report_failure(response.error, start_date) unless response.success?

      rows = response.data.map do |price|
        { from_currency: price.metal, to_currency: "USD", date: price.date, rate: price.per_troy_ounce }
      end
      ExchangeRate.upsert_all(rows, unique_by: %i[from_currency to_currency date]) if rows.any?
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

    def report_failure(error, start_date)
      message = "Could not import gold and silver prices: #{error&.message}"
      Rails.logger.warn(message)
      DebugLogEntry.capture(category: "zakat_metal_prices", level: "warn", message: message,
                            source: self.class.name, provider: provider,
                            metadata: { start_date: start_date.to_s, end_date: end_date.to_s,
                                        error_class: error&.class&.name, failure_code: error.try(:failure_code) }.compact)
    end
end
