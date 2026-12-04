# The price of one gram of pure gold or silver on a date, with where it came
# from and how old it is, so every value built on it can show both.
#
# Two sources, read from the database only (never the provider, so pages stay
# fast and the daily nisab check can look up many days):
# - provider: a stored XAU or XAG exchange rate, quoted per troy ounce
# - manual:   a price the family entered (ZakatMetalPrice)
# The most recent price on or before the date wins; on the same day the
# provider's is used. Prices after the date are never used.
class Zakat::MetalPrice
  TROY_OUNCE_GRAMS = BigDecimal("31.1034768")
  CURRENCY_CODES = { "gold" => "XAU", "silver" => "XAG" }.freeze

  attr_reader :metal, :per_gram, :date, :source

  def self.find(family:, metal:, currency:, date: Date.current)
    [ from_provider(metal, currency, date), from_manual(family, metal, currency, date) ]
      .compact
      .max_by { |price| [ price.date, price.source == :provider ? 1 : 0 ] }
  end

  def self.from_provider(metal, currency, date)
    rate = ExchangeRate.find_stored_rate(from: CURRENCY_CODES.fetch(metal), to: currency, date: date)
    return unless rate && rate.date <= date

    new(metal: metal, per_gram: Money.new(rate.rate.to_d / TROY_OUNCE_GRAMS, currency), date: rate.date, source: :provider)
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

  def initialize(metal:, per_gram:, date:, source:)
    @metal = metal
    @per_gram = per_gram
    @date = date
    @source = source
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
end
