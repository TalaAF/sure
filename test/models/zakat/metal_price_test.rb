require "test_helper"

class Zakat::MetalPriceTest < ActiveSupport::TestCase
  setup do
    @family = families(:dylan_family)
    @date = Date.new(2026, 11, 1)
  end

  test "converts a stored XAU rate per troy ounce to a price per gram" do
    ExchangeRate.create!(from_currency: "XAU", to_currency: "USD", date: @date, rate: BigDecimal("3110.34768"))

    price = find("gold")

    assert_equal :provider, price.source
    assert_equal @date, price.date
    assert_equal BigDecimal("100"), price.per_gram.amount
    assert_equal "USD", price.per_gram.currency.iso_code
  end

  test "uses a manual price when no provider rate is stored" do
    manual_price("silver", @date - 3, "1.25")

    price = find("silver")

    assert_equal [ :manual, @date - 3, BigDecimal("1.25") ], [ price.source, price.date, price.per_gram.amount ]
    assert_equal 3, price.age_in_days(@date)
  end

  test "the most recent price wins, whatever its source" do
    ExchangeRate.create!(from_currency: "XAU", to_currency: "USD", date: @date - 30, rate: 2000)
    manual_price("gold", @date - 2, "75")

    assert_equal [ :manual, BigDecimal("75") ], [ find("gold").source, find("gold").per_gram.amount ]
  end

  test "on the same day the provider's price is used" do
    ExchangeRate.create!(from_currency: "XAU", to_currency: "USD", date: @date, rate: BigDecimal("3110.34768"))
    manual_price("gold", @date, "75")

    assert_equal :provider, find("gold").source
  end

  test "ignores prices after the date and prices in other currencies" do
    ExchangeRate.create!(from_currency: "XAU", to_currency: "USD", date: @date + 1, rate: 2000)
    manual_price("gold", @date + 1, "75")
    manual_price("gold", @date - 1, "300", currency: "ILS")

    assert_nil find("gold")
  end

  test "the cash nisab is 85 grams of gold at the gold price" do
    manual_price("gold", @date, "100.5")

    assert_equal BigDecimal("8542.5"), find("gold").cash_nisab.amount
    assert_raises(ArgumentError) do
      manual_price("silver", @date, "1")
      find("silver").cash_nisab
    end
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

    def manual_price(metal, date, amount, currency: "USD")
      @family.zakat_metal_prices.create!(metal: metal, date: date, price_per_gram: BigDecimal(amount), currency: currency)
    end
end
