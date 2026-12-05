require "test_helper"

class ZakatMetalAssetsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:family_admin)
    @family = @user.family
    @user.update!(preferences: @user.preferences.merge("preview_features_enabled" => true, "zakat_enabled" => true))
    sign_in @user
  end

  test "the form has the metal fields and no balance field" do
    get new_zakat_metal_asset_path

    assert_response :success
    assert_select "select[name='zakat_metal_asset[karat]'] option[selected][value='21']"
    assert_select "input[name='zakat_metal_asset[purity_permille]']"
    assert_select "input[name*='balance']", count: 0
  end

  test "shows the estimated value from the latest price" do
    @family.zakat_metal_prices.create!(metal: "gold", date: Date.current, price_per_gram: 120, currency: @family.currency)

    get new_zakat_metal_asset_path(zakat_metal_asset: { metal: "gold", weight_grams: 10, karat: 21 })

    assert_select "#zakat_metal_estimate_value", text: /1,050/
  end

  test "creates the account and its Zakat details together, valued at the latest price" do
    @family.zakat_metal_prices.create!(metal: "gold", date: Date.current, price_per_gram: 120, currency: @family.currency)

    assert_difference [ "Account.count", "ZakatAssetProfile.count" ], 1 do
      post zakat_metal_assets_path, params: { zakat_metal_asset: {
        metal: "gold", name: "Gold bracelet", weight_grams: 10, karat: 21, acquired_on: Date.current - 30, purpose: "personal_use"
      } }
    end

    account = @family.accounts.find_by!(name: "Gold bracelet")
    assert_redirected_to zakat_path(tab: "assets")
    assert_equal "OtherAsset", account.accountable_type
    assert_equal BigDecimal("1050"), account.balance
    assert_equal @family.currency, account.currency
    profile = account.zakat_asset_profile
    assert_equal [ "sole", "gold", 21, nil, "personal_use", Date.current - 30 ],
                 [ profile.ownership, profile.metal, profile.karat, profile.purity_permille, profile.purpose, profile.acquired_on ]
    assert_equal :exempt, Zakat::AssetClassifier.new(user: @user).classify(account).status
  end

  test "creates nothing and says so when there is no price" do
    assert_no_difference [ "Account.count", "ZakatAssetProfile.count" ] do
      post zakat_metal_assets_path, params: { zakat_metal_asset: {
        metal: "silver", name: "Silver coins", weight_grams: 100, purity_permille: 999, acquired_on: Date.current, purpose: "savings"
      } }
    end

    assert_response :unprocessable_entity
    assert_match(/no silver price/i, response.body)
  end

  test "rejects incomplete details" do
    @family.zakat_metal_prices.create!(metal: "silver", date: Date.current, price_per_gram: 1, currency: @family.currency)

    assert_no_difference "Account.count" do
      post zakat_metal_assets_path, params: { zakat_metal_asset: { metal: "silver", name: "", weight_grams: "", acquired_on: Date.current, purpose: "savings" } }
    end

    assert_response :unprocessable_entity
  end
end
