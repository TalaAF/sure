require "test_helper"

class ZakatMetalPriceTest < ActiveSupport::TestCase
  setup do
    @family = families(:dylan_family)
  end

  test "valid with a metal, a past or current date, a positive price and a known currency" do
    assert build_price.valid?
  end

  test "rejects future dates, non-positive prices, unknown metals and currencies" do
    assert_not build_price(date: Date.current + 1).valid?
    assert_not build_price(price_per_gram: 0).valid?
    assert_not build_price(metal: "platinum").valid?
    assert_not build_price(currency: "ZZZ").valid?
  end

  test "one price per metal, currency and day" do
    build_price.save!

    assert_not build_price.valid?
    assert build_price(currency: "EUR").valid?
    assert build_price(metal: "silver").valid?
  end

  private
    def build_price(**attrs)
      @family.zakat_metal_prices.build({ metal: "gold", date: Date.current, price_per_gram: 100, currency: "USD" }.merge(attrs))
    end
end
