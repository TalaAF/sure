require "test_helper"

class ZakatMetalPricesControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:family_admin)
    @family = @user.family
    @user.update!(preferences: @user.preferences.merge("preview_features_enabled" => true, "zakat_enabled" => true))
    sign_in @user
  end

  test "adds a manual price in the family currency" do
    assert_difference "@family.zakat_metal_prices.count", 1 do
      post zakat_metal_prices_path, params: { zakat_metal_price: { metal: "gold", date: Date.current, price_per_gram: "95.5", currency: "EUR" } }
    end

    assert_redirected_to zakat_path
    price = @family.zakat_metal_prices.last
    assert_equal [ "gold", BigDecimal("95.5"), @family.currency ], [ price.metal, price.price_per_gram, price.currency ]
  end

  test "an invalid price is not saved and the reason is shown" do
    assert_no_difference "ZakatMetalPrice.count" do
      post zakat_metal_prices_path, params: { zakat_metal_price: { metal: "gold", date: Date.current + 1, price_per_gram: "95" } }
    end

    assert_redirected_to zakat_path
    assert flash[:alert].present?
  end

  test "deletes only the family's own prices" do
    own = @family.zakat_metal_prices.create!(metal: "gold", date: Date.current, price_per_gram: 95, currency: @family.currency)
    other = families(:empty).zakat_metal_prices.create!(metal: "gold", date: Date.current, price_per_gram: 95, currency: "USD")

    delete zakat_metal_price_path(other)
    assert_response :not_found
    assert ZakatMetalPrice.exists?(other.id)

    delete zakat_metal_price_path(own)
    assert_redirected_to zakat_path
    assert_not ZakatMetalPrice.exists?(own.id)
  end

  test "requires the user's zakat opt-in" do
    @user.update!(preferences: @user.preferences.merge("zakat_enabled" => false))

    assert_no_difference "ZakatMetalPrice.count" do
      post zakat_metal_prices_path, params: { zakat_metal_price: { metal: "gold", date: Date.current, price_per_gram: "95" } }
    end
    assert_redirected_to settings_preferences_path
  end

  test "the zakat page shows each price with its source, date and age, or that it is missing" do
    @family.zakat_metal_prices.create!(metal: "gold", date: Date.current - 3, price_per_gram: 95, currency: @family.currency)

    get zakat_path

    assert_response :success
    assert_select "#zakat_metal_price_gold", text: /#{I18n.t("zakat.metal_prices.sources.manual")}.*3 days old/m
    assert_select "#zakat_metal_price_silver", text: /#{I18n.t("zakat.metal_prices.missing")}/
  end
end
