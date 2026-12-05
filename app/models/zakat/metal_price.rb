# The price of one gram of pure gold or silver on a date, with where it came
# from and the date it was published, so every value built on it can show
# both. Read from the database only, never a provider:
# - market: the daily USD price from MetalpriceAPI, stored as an XAU→USD or
#           XAG→USD exchange rate per troy ounce (Zakat::MetalPriceImporter),
#           converted at Sure's stored USD rate into the currency on or
#           before the price's date. With no such rate there is no price.
# - manual: a dated local market price the family entered (ZakatMetalPrice)
#
# `find` gives the most recent price on or before a date, a manual one first
# on the same day; the price card uses it. `for_assessment` gives the price
# an assessment dated D uses: a manual price dated exactly D, otherwise the
# market price on or before D if it is not stale. Neither ever uses a later
# price.
class Zakat::MetalPrice
  TROY_OUNCE_GRAMS = BigDecimal("31.1034768")
  CURRENCY_CODES = { "gold" => "XAU", "silver" => "XAG" }.freeze
  # Older than a weekend: shown as stale, and not used in an assessment.
  STALE_AFTER_DAYS = 3

  attr_reader :metal, :per_gram, :date, :source

  def self.find(family:, metal:, currency:, date: Date.current)
    [ from_manual(family, metal, currency, date), from_market(metal, currency, date) ]
      .compact
      .max_by { |price| [ price.date, price.source == :manual ? 1 : 0 ] }
  end

  def self.for_assessment(family:, metal:, currency:, date:)
    manual = from_manual(family, metal, currency, date)
    return manual if manual&.date == date

    market = from_market(metal, currency, date)
    market unless market.nil? || market.stale?(date)
  end

  def self.from_manual(family, metal, currency, date)
    price = family.zakat_metal_prices
      .where(metal: metal, currency: currency)
      .where(date: ..date)
      .recent_first
      .first
    return unless price

    new(metal: metal, per_gram: Money.new(price.price_per_gram, currency), date: price.date, source: :manual)
  end

  def self.from_market(metal, currency, date)
    row = latest_rate(CURRENCY_CODES.fetch(metal), "USD", date)
    return unless row

    usd_rate = currency == "USD" ? BigDecimal(1) : latest_rate("USD", currency, row.date)&.rate
    market(metal, currency, row, usd_rate)
  end

  def self.latest_rate(from, to, date)
    ExchangeRate.where(from_currency: from, to_currency: to, date: ..date).where("rate > 0").order(date: :desc).first
  end

  # A stored XAU/XAG→USD row converted with `usd_rate` (currency per USD).
  def self.market(metal, currency, row, usd_rate)
    return unless usd_rate

    new(metal: metal, per_gram: Money.new(row.rate.to_d * usd_rate.to_d / TROY_OUNCE_GRAMS, currency), date: row.date, source: :market)
  end

  def initialize(metal:, per_gram:, date:, source:)
    @metal = metal
    @per_gram = per_gram
    @date = date
    @source = source
  end

  def per_troy_ounce
    per_gram * TROY_OUNCE_GRAMS
  end

  # The value of `grams` of pure metal at this price.
  def value_of(grams)
    per_gram * grams
  end

  # The cash nisab (darifta #310): 85 grams of 24K gold at this gold price.
  def cash_nisab
    raise ArgumentError, "the cash nisab is priced in gold" unless metal == "gold"

    value_of(Zakat::Rules::CASH_NISAB_GOLD_GRAMS)
  end

  def age_in_days(as_of = Date.current)
    (as_of - date).to_i
  end

  def stale?(as_of = Date.current)
    age_in_days(as_of) > STALE_AFTER_DAYS
  end
end
