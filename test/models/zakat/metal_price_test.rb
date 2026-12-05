require "test_helper"

class Zakat::MetalPriceTest < ActiveSupport::TestCase
  setup do
    @family = families(:dylan_family)
    @date = Date.new(2026, 11, 1)
  end

  test "converts a stored market rate per troy ounce to a price per gram" do
    market_price("XAU", @date - 1, "3110.34768")

    price = find("gold")

    assert_equal [ :market, @date - 1, BigDecimal("100"), "USD" ], [ price.source, price.date, price.per_gram.amount, price.per_gram.currency.iso_code ]
    assert_equal BigDecimal("3110.34768"), price.per_troy_ounce.amount
    assert_equal 1, price.age_in_days(@date)
  end

  test "the price card shows the most recent price, a local one first on the same day" do
    market_price("XAU", @date - 5, "3000")
    manual_price("gold", @date - 3, "75")
    assert_equal [ :manual, @date - 3 ], [ find("gold").source, find("gold").date ]

    market_price("XAU", @date, "3110.34768")
    assert_equal :market, find("gold").source

    manual_price("gold", @date, "80")
    assert_equal :manual, find("gold").source
  end

  test "converts the USD price at Sure's stored USD rate on or before the price's date" do
    market_price("XAU", @date - 1, "3110.34768")
    ExchangeRate.create!(from_currency: "USD", to_currency: "ILS", date: @date - 3, rate: BigDecimal("3.5"))
    ExchangeRate.create!(from_currency: "USD", to_currency: "ILS", date: @date, rate: 9)

    price = Zakat::MetalPrice.find(family: @family, metal: "gold", currency: "ILS", date: @date)

    assert_equal [ :market, @date - 1, BigDecimal("350"), "ILS" ], [ price.source, price.date, price.per_gram.amount, price.per_gram.currency.iso_code ]
  end

  test "has no market price in a currency without a stored USD rate" do
    market_price("XAU", @date - 1, "3110.34768")

    assert_nil Zakat::MetalPrice.find(family: @family, metal: "gold", currency: "ILS", date: @date)
  end

  test "an assessment uses a local price only for its exact date, otherwise a market price up to three days old" do
    market_price("XAU", @date - 3, "3110.34768")
    manual_price("gold", @date - 1, "75")

    assert_equal [ :market, @date - 3 ], assessment("gold").then { |p| [ p.source, p.date ] }

    manual_price("gold", @date, "80")
    assert_equal [ :manual, BigDecimal("80") ], assessment("gold").then { |p| [ p.source, p.per_gram.amount ] }
  end

  test "an assessment does not use a stale market price, though the price card still shows it" do
    market_price("XAU", @date - 4, "3110.34768")

    assert_nil assessment("gold")
    assert find("gold").stale?(@date)
  end

  test "never uses a later price or a price in another currency" do
    market_price("XAU", @date + 1, "3000")
    manual_price("gold", @date + 1, "75")
    manual_price("gold", @date - 1, "300", currency: "ILS")

    assert_nil find("gold")
    assert_nil assessment("gold")
  end

  test "is stale after three days" do
    market_price("XAG", @date - 4, "31.1034768")

    assert find("silver").stale?(@date)
    assert_not find("silver").stale?(@date - 1)
  end

  test "the cash nisab is 85 grams of gold at the gold price" do
    manual_price("gold", @date, "100.5")

    assert_equal BigDecimal("8542.5"), find("gold").cash_nisab.amount
  end

  test "values a holding by its pure grams without floating point" do
    manual_price("gold", @date, "100.1")
    profile = ZakatAssetProfile.new(account: accounts(:other_asset), metal: "gold", weight_grams: BigDecimal("20"), karat: 21)

    value = find("gold").value_of(profile.pure_grams)

    assert_kind_of BigDecimal, value.amount
    assert_equal BigDecimal("1751.75"), value.amount
  end

  private
    def find(metal)
      Zakat::MetalPrice.find(family: @family, metal: metal, currency: "USD", date: @date)
    end

    def assessment(metal)
      Zakat::MetalPrice.for_assessment(family: @family, metal: metal, currency: "USD", date: @date)
    end

    def market_price(code, date, per_troy_ounce)
      ExchangeRate.create!(from_currency: code, to_currency: "USD", date: date, rate: BigDecimal(per_troy_ounce))
    end

    def manual_price(metal, date, amount, currency: "USD")
      @family.zakat_metal_prices.create!(metal: metal, date: date, price_per_gram: BigDecimal(amount), currency: currency)
    end
end
