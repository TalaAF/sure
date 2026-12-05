require "test_helper"

class ZakatAssessmentsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:family_admin)
    @user.update!(preferences: @user.preferences.merge("preview_features_enabled" => true, "zakat_enabled" => true))
    @family = @user.family
    @family.update!(currency: "USD")
    sign_in @user

    @start = Zakat::HijriCalendar.add_years(Date.current, -1) - 10
    @completion = Zakat::HijriCalendar.add_years(@start, 1)
    ExchangeRate.upsert_all((@start - 5..Date.current).map { |date|
      { from_currency: "XAU", to_currency: "USD", date: date, rate: Zakat::MetalPrice::TROY_OUNCE_GRAMS * 100 }
    }, unique_by: %i[from_currency to_currency date])
    create_account(Depository.new, 10_000)
  end

  test "records a reviewed completed hawl once, and it then leaves the awaiting list" do
    ensure_tailwind_build
    get zakat_path
    assert_select "#zakat_hawl_#{@completion.iso8601}"

    assert_difference "ZakatAssessment.count", 1 do
      post zakat_assessments_path, params: { hawl_end_date: @completion.iso8601 }
    end
    assert_redirected_to zakat_path
    assessment = @user.zakat_assessments.last
    assert_equal [ @completion, BigDecimal(250) ], [ assessment.hawl_end_date, assessment.zakat_due ]

    assert_no_difference "ZakatAssessment.count" do
      post zakat_assessments_path, params: { hawl_end_date: @completion.iso8601 }
    end
    assert_equal I18n.t("zakat_assessments.create.already_recorded"), flash[:alert]

    get zakat_path
    assert_select "#zakat_hawl_#{@completion.iso8601}", count: 0
    assert_select "##{ActionView::RecordIdentifier.dom_id(assessment)}"
  end

  test "property held for resale requires the valuation to be confirmed" do
    create_account(Property.new, 1_000, profile: { purpose: "resale" })

    ensure_tailwind_build
    get zakat_path
    assert_select "#zakat_hawl_#{@completion.iso8601}", text: /#{Regexp.escape(I18n.t("zakat.breakdown.review_valuation"))}/
    assert_select "#zakat_hawl_#{@completion.iso8601} input[name='valuations_confirmed'][required]"

    assert_no_difference "ZakatAssessment.count" do
      post zakat_assessments_path, params: { hawl_end_date: @completion.iso8601 }
    end
    assert_equal I18n.t("zakat_assessments.create.valuations_confirmed"), flash[:alert]

    assert_difference "ZakatAssessment.count", 1 do
      post zakat_assessments_path, params: { hawl_end_date: @completion.iso8601, valuations_confirmed: "1" }
    end
  end

  test "a date that is not a completed hawl cannot be recorded" do
    assert_no_difference "ZakatAssessment.count" do
      post zakat_assessments_path, params: { hawl_end_date: (@completion - 1).iso8601 }
    end
    assert_equal I18n.t("zakat_assessments.create.not_assessable"), flash[:alert]
  end

  test "is gated like the Zakat page" do
    @user.update!(preferences: @user.preferences.merge("zakat_enabled" => false))

    post zakat_assessments_path, params: { hawl_end_date: @completion.iso8601 }

    assert_redirected_to settings_preferences_path
  end

  private
    def create_account(accountable, balance, profile: nil)
      account = @family.accounts.create!(name: "Zakat #{SecureRandom.hex(3)}", owner: @user, balance: 0, currency: "USD", accountable: accountable)
      account.create_zakat_asset_profile!(profile) if profile
      account.balances.create!(date: @start, balance: balance, start_cash_balance: balance, currency: "USD")
      account
    end
end
