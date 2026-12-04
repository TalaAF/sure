require "test_helper"

class ZakatControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:family_admin)
    sign_in @user
    ensure_tailwind_build
  end

  test "redirects users without preview access to the dashboard" do
    set_preferences(preview: false, zakat: true)

    get zakat_path

    assert_redirected_to root_path
    assert_equal I18n.t("preview.not_enabled"), flash[:alert]
  end

  test "redirects preview users who have not enabled zakat to preferences" do
    set_preferences(preview: true, zakat: false)

    get zakat_path

    assert_redirected_to settings_preferences_path
    assert_equal I18n.t("zakat.not_enabled"), flash[:alert]
  end

  test "renders the zakat page with the estimate disclaimer when enabled" do
    set_preferences(preview: true, zakat: true)

    get zakat_path

    assert_response :success
    assert_match I18n.t("zakat.show.estimate_disclaimer"), response.body
    assert_select "a[href='#{zakat_path}']"
  end

  test "the dashboard lists accounts by category and shows no calculated figures yet" do
    set_preferences(preview: true, zakat: true)

    get zakat_path

    assert_response :success
    %i[cash gold silver property debts].each { |group| assert_select "#zakat_group_#{group}" }
    assert_select "#zakat_group_cash", text: /#{accounts(:depository).name}/
    assert_select "#zakat_breakdown", text: /#{I18n.t("zakat.breakdown.pending")}/
    assert_select "a[href='#{zakat_metal_prices_path}'][data-turbo-frame='modal']"
  end

  test "the nisab selector defaults to gold and saves silver for this user only" do
    set_preferences(preview: true, zakat: true)
    get zakat_path
    assert_select "[aria-current='true']", text: I18n.t("zakat.nisab_selector.bases.gold")

    patch zakat_path(nisab_basis: "silver")
    assert_redirected_to zakat_path
    assert_equal "silver", @user.reload.zakat_nisab_basis
    assert_equal "gold", users(:family_member).zakat_nisab_basis

    patch zakat_path(nisab_basis: "platinum")
    assert_equal "silver", @user.reload.zakat_nisab_basis
  end

  test "nav shows the zakat entry only when zakat is enabled" do
    set_preferences(preview: true, zakat: false)
    get root_path
    assert_response :success
    assert_select "a[href='#{zakat_path}']", count: 0

    set_preferences(preview: true, zakat: true)
    get root_path
    assert_response :success
    assert_select "a[href='#{zakat_path}']"
  end

  private
    def set_preferences(preview:, zakat:)
      @user.update!(preferences: @user.preferences.merge(
        "preview_features_enabled" => preview,
        "zakat_enabled" => zakat
      ))
    end
end
