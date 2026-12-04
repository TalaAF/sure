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
