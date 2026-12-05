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
    @cash = create_account(Depository.new, 10_000)
    accounts(:credit_card).create_zakat_asset_profile!(debt_deduction: "none")
    accounts(:depository).create_zakat_asset_profile!(ownership: "shared")
    accounts(:connected).create_zakat_asset_profile!(ownership: "shared")
  end

  test "records a reviewed completed hawl once, and it then leaves the awaiting list" do
    ensure_tailwind_build
    get zakat_path
    assert_select "#zakat_hawl_#{@completion.iso8601}"

    assert_difference "ZakatAssessment.count", 1 do
      post zakat_assessments_path, params: { hawl_end_date: @completion.iso8601 }
    end
    assert_redirected_to zakat_path(tab: "history")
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

  test "a hawl overlapping a recorded one cannot be recorded" do
    @user.zakat_assessments.create!(hawl_start_date: @start + 5, hawl_end_date: @completion + 5,
                                    net_wealth: 10_000, nisab: 8_500, zakat_due: 250, currency: "USD")

    get zakat_path
    assert_select "#zakat_hawl_#{@completion.iso8601} form", count: 0

    assert_no_difference "ZakatAssessment.count" do
      post zakat_assessments_path, params: { hawl_end_date: @completion.iso8601 }
    end
    assert_match(/overlaps/, flash[:alert])
  end

  test "a date that is not a completed hawl cannot be recorded" do
    assert_no_difference "ZakatAssessment.count" do
      post zakat_assessments_path, params: { hawl_end_date: (@completion - 1).iso8601 }
    end
    assert_equal I18n.t("zakat_assessments.create.not_assessable"), flash[:alert]
  end

  test "a resale property with evidence of ownership but no dated valuation blocks recording" do
    property = @family.accounts.create!(name: "Unvalued plot", owner: @user, balance: 0, currency: "USD", accountable: Property.new)
    property.update_columns(created_at: @completion.in_time_zone)
    property.create_zakat_asset_profile!(purpose: "resale")
    property.balances.create!(date: @completion, balance: 0, start_cash_balance: 0, currency: "USD")

    assert_no_difference "ZakatAssessment.count" do
      post zakat_assessments_path, params: { hawl_end_date: @completion.iso8601, valuations_confirmed: "1" }
    end
    assert_equal I18n.t("zakat_assessments.create.not_assessable"), flash[:alert]
  end

  test "a known historical interruption removes the stale pending completion" do
    get zakat_path
    assert_select "#zakat_hawl_#{@completion.iso8601}"

    @cash.balances.create!(date: @start + 10, balance: 0, start_cash_balance: 0, currency: "USD")
    @cash.balances.create!(date: @start + 11, balance: 10_000, start_cash_balance: 10_000, currency: "USD")

    get zakat_path
    assert_select "[id^=zakat_hawl_#{@completion.iso8601}]", count: 0
    assert_empty @user.reload.preferences.fetch("zakat_pending_hawls")
    assert_no_difference "ZakatAssessment.count" do
      post zakat_assessments_path, params: { hawl_end_date: @completion.iso8601, hawl_start_date: @start.iso8601 }
    end
  end

  test "missing start-day history retains a pending completion for review" do
    get zakat_path(tab: "history")
    assert_select "#zakat_hawl_#{@completion.iso8601}"
    pending = @user.reload.preferences.fetch("zakat_pending_hawls")

    ExchangeRate.where(from_currency: "XAU", date: (@start - 5)..(@start + 10)).delete_all

    get zakat_path(tab: "history")
    assert_select "#zakat_hawl_#{@completion.iso8601}_#{@start.iso8601}"
    assert_equal pending, @user.reload.preferences.fetch("zakat_pending_hawls")

    assert_no_difference "ZakatAssessment.count" do
      post zakat_assessments_path, params: { hawl_end_date: @completion.iso8601, hawl_start_date: @start.iso8601 }
    end
  end

  test "an interior gap requires continuity confirmation before recording" do
    gap = @start + 20
    ExchangeRate.where(from_currency: "XAU", to_currency: "USD", date: gap..(gap + 6)).delete_all

    get zakat_path
    assert_select "#zakat_hawl_#{@completion.iso8601} input[name='continuity_confirmed'][required]"

    assert_no_difference "ZakatAssessment.count" do
      post zakat_assessments_path, params: { hawl_end_date: @completion.iso8601 }
    end
    assert_equal I18n.t("zakat_assessments.create.continuity_confirmed"), flash[:alert]

    assert_difference "ZakatAssessment.count", 1 do
      post zakat_assessments_path, params: { hawl_end_date: @completion.iso8601, continuity_confirmed: "1" }
    end
  end

  test "a changed amount must be reviewed again" do
    assert_no_difference "ZakatAssessment.count" do
      post zakat_assessments_path, params: { hawl_end_date: @completion.iso8601, hawl_start_date: @start.iso8601,
                                            reviewed_amount: "249.0", reviewed_currency: "USD" }
    end
    assert_equal I18n.t("zakat_assessments.create.amount_changed"), flash[:alert]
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
      if accountable.is_a?(Property)
        account.entries.create!(date: @start, name: "Valuation", amount: balance, currency: "USD", entryable: Valuation.new)
      else
        account.balances.create!(date: @start, balance: balance, start_cash_balance: balance, currency: "USD")
      end
      account
    end
end
