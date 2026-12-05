require "test_helper"

class AccountZakatProfilesControllerTest < ActionDispatch::IntegrationTest
  setup do
    @owner = users(:family_admin)
    @member = users(:family_member)
    enable_zakat(@owner)
    sign_in @owner
  end

  test "owner sees the form and confirms sole ownership of a cash account" do
    account = accounts(:depository)

    get account_zakat_profile_path(account)
    assert_response :success
    assert_select "select[name='zakat_asset_profile[ownership]']"
    assert_select "select[name='zakat_asset_profile[metal]']", count: 0

    patch account_zakat_profile_path(account), params: { zakat_asset_profile: { ownership: "sole" } }

    assert_redirected_to account_path(account)
    assert_equal "sole", account.reload.zakat_asset_profile.ownership
  end

  test "a form opened from a Zakat tab returns to that tab, and ignores any other target" do
    account = accounts(:depository)

    get account_zakat_profile_path(account, zakat_tab: "assets")
    assert_select "input[type='hidden'][name='zakat_tab'][value='assets']"

    patch account_zakat_profile_path(account), params: { zakat_tab: "assets", zakat_asset_profile: { ownership: "sole" } }
    assert_redirected_to zakat_path(tab: "assets")

    patch account_zakat_profile_path(account), params: { zakat_tab: "https://example.com", zakat_asset_profile: { ownership: "sole" } }
    assert_redirected_to account_path(account)
  end

  test "owner records gold held as savings on an other asset account" do
    account = accounts(:other_asset)

    patch account_zakat_profile_path(account), params: { zakat_asset_profile: {
      ownership: "sole", purpose: "savings", metal: "gold", weight_grams: "50", karat: "21", acquired_on: "2024-01-15"
    } }

    assert_redirected_to account_path(account)
    profile = account.reload.zakat_asset_profile
    assert_equal [ "gold", 50, 21, Date.new(2024, 1, 15) ], [ profile.metal, profile.weight_grams, profile.karat, profile.acquired_on ]
  end

  test "updating an existing profile keeps a single row" do
    account = accounts(:depository)
    account.create_zakat_asset_profile!(ownership: "sole")

    assert_no_difference "ZakatAssetProfile.count" do
      patch account_zakat_profile_path(account), params: { zakat_asset_profile: { ownership: "shared" } }
    end
    assert_equal "shared", account.reload.zakat_asset_profile.ownership
  end

  test "invalid combinations are rejected and nothing is saved" do
    account = accounts(:other_asset)

    assert_no_difference "ZakatAssetProfile.count" do
      patch account_zakat_profile_path(account), params: { zakat_asset_profile: {
        metal: "silver", weight_grams: "100", karat: "21"
      } }
    end
    assert_response :unprocessable_entity
  end

  test "switching from gold to silver clears the stale karat" do
    account = accounts(:other_asset)
    account.create_zakat_asset_profile!(metal: "gold", weight_grams: 50, karat: 21)

    # The hidden karat field is disabled, so the browser does not submit it.
    patch account_zakat_profile_path(account), params: { zakat_asset_profile: {
      metal: "silver", weight_grams: "500", purity_permille: "925"
    } }

    assert_redirected_to account_path(account)
    profile = account.reload.zakat_asset_profile
    assert_equal [ "silver", 500, nil, 925 ], [ profile.metal, profile.weight_grams, profile.karat, profile.purity_permille ]
  end

  test "removing the metal clears weight, karat and purity" do
    account = accounts(:other_asset)
    account.create_zakat_asset_profile!(metal: "gold", weight_grams: 50, karat: 21)

    patch account_zakat_profile_path(account), params: { zakat_asset_profile: { metal: "" } }

    assert_redirected_to account_path(account)
    profile = account.reload.zakat_asset_profile
    assert_equal [ nil, nil, nil ], [ profile.metal, profile.weight_grams, profile.karat ]
  end

  test "the form shows only the fields of the saved metal" do
    account = accounts(:other_asset)
    account.create_zakat_asset_profile!(metal: "silver", weight_grams: 500, purity_permille: 925)

    get account_zakat_profile_path(account)

    assert_select "[data-presets='silver']:not(.hidden) input[name='zakat_asset_profile[purity_permille]']"
    assert_select "[data-presets='gold'].hidden select[name='zakat_asset_profile[karat]']"
  end

  test "the debt deduction editor shows the outstanding balance and informational due date" do
    card = accounts(:credit_card)
    card.accountable.update!(statement_close_day: 10, due_day: 25)

    get account_zakat_profile_path(card)

    assert_response :success
    assert_select "dl", text: /#{I18n.t("account_zakat_profiles.show.outstanding_balance")}/
    assert_select "dl", text: /#{I18n.t("account_zakat_profiles.show.payment_due")}/
    assert_select "p", text: I18n.t("account_zakat_profiles.show.payment_due_help")
    assert_select "input[name='zakat_asset_profile[debt_deduction_amount]']"
  end

  test "a liability saves a fixed deduction amount, and clears it when the choice changes" do
    account = accounts(:loan)

    patch account_zakat_profile_path(account), params: { zakat_asset_profile: { debt_deduction: "amount", debt_deduction_amount: "1200" } }
    assert_redirected_to account_path(account)
    assert_equal [ "amount", 1200 ], account.reload.zakat_asset_profile.then { |p| [ p.debt_deduction, p.debt_deduction_amount ] }

    patch account_zakat_profile_path(account), params: { zakat_asset_profile: { debt_deduction: "full" } }
    assert_equal [ "full", nil ], account.reload.zakat_asset_profile.then { |p| [ p.debt_deduction, p.debt_deduction_amount ] }
  end

  test "a member with full access to a shared account cannot declare its ownership" do
    enable_zakat(@member)
    sign_in @member
    account = accounts(:depository)

    get account_zakat_profile_path(account)
    assert_redirected_to account_path(account)

    patch account_zakat_profile_path(account), params: { zakat_asset_profile: { ownership: "sole" } }
    assert_redirected_to account_path(account)
    assert_nil account.reload.zakat_asset_profile
  end

  test "unsupported account types are refused" do
    account = accounts(:investment)

    patch account_zakat_profile_path(account), params: { zakat_asset_profile: { ownership: "sole" } }

    assert_redirected_to account_path(account)
    assert_nil account.reload.zakat_asset_profile
  end

  test "requires the user's zakat opt-in" do
    @owner.update!(preferences: @owner.preferences.merge("zakat_enabled" => false))

    patch account_zakat_profile_path(accounts(:depository)), params: { zakat_asset_profile: { ownership: "sole" } }

    assert_redirected_to settings_preferences_path
    assert_nil accounts(:depository).reload.zakat_asset_profile
  end

  test "account menu links to zakat details only for the owner with zakat enabled" do
    account = accounts(:depository)

    get account_path(account)
    assert_select "a[href='#{account_zakat_profile_path(account)}']"

    @owner.update!(preferences: @owner.preferences.merge("zakat_enabled" => false))
    get account_path(account)
    assert_select "a[href='#{account_zakat_profile_path(account)}']", count: 0
  end

  private
    def enable_zakat(user)
      user.update!(preferences: user.preferences.merge("preview_features_enabled" => true, "zakat_enabled" => true))
    end
end
