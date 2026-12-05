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

  test "shows queued reminders once on Overview with a link to review completed Hawls" do
    set_preferences(preview: true, zakat: true)
    @user.update!(preferences: @user.preferences.merge("zakat_reminders" => { "pending" => { "completed" => Date.current.iso8601 } }))

    get zakat_path(tab: "assets")
    assert_select "#zakat_reminders", count: 0

    get zakat_path
    assert_select "#zakat_reminders a[href=?]", zakat_path(tab: "history", anchor: "zakat_completed_hawls")

    get zakat_path
    assert_select "#zakat_reminders", count: 0
  end

  test "the page splits overview, assets and history into tabs with the limitations on demand" do
    set_preferences(preview: true, zakat: true)

    get zakat_path

    assert_response :success
    assert_select "[data-testid='zakat-tabs'] [role='tab']", count: 3
    assert_select "[role='tabpanel']:not(.hidden) #zakat_hero"
    assert_select "[role='tabpanel'].hidden #zakat_group_cash"
    %i[cash metals property debts].each { |group| assert_select "#zakat_group_#{group}" }
    assert_select "#zakat_group_cash", text: /#{accounts(:depository).name}/
    assert_select "details#zakat_about:not([open]) #zakat_limitations", text: /#{Regexp.escape(I18n.t("zakat.about.limitations.aggregation"))}/
    assert_select "#zakat_net_wealth"
    assert_select "#zakat_estimate"
    assert_select "#zakat_completed_hawls"
    assert_select "#zakat_hawl [role='img']"
    assert_select "#zakat_readiness"
    assert_select "a[href='#{zakat_metal_prices_path}'][data-turbo-frame='modal']"
    assert_select "a[href='#{settings_zakat_path}'][data-turbo-frame='drawer']"
    assert_select "a[href='#{breakdown_zakat_path}'][data-turbo-frame='drawer']"
  end

  test "opens the tab named in the URL" do
    set_preferences(preview: true, zakat: true)

    get zakat_path(tab: "history")

    assert_select "[role='tabpanel']:not(.hidden) #zakat_assessments"
    assert_select "[role='tabpanel'].hidden #zakat_hero"

    get zakat_path(tab: "bogus")
    assert_select "[role='tabpanel']:not(.hidden) #zakat_hero"
  end

  test "renders the full breakdown in a dialog" do
    set_preferences(preview: true, zakat: true)

    get breakdown_zakat_path

    assert_response :success
    assert_select "dialog #zakat_breakdown", text: /#{Regexp.escape(I18n.t("zakat.breakdown.cash"))}/
  end

  test "explains when the hawl start cannot be confirmed" do
    set_preferences(preview: true, zakat: true)

    get hawl_start_zakat_path

    assert_response :success
    assert_select "dialog", text: /#{Regexp.escape(I18n.t("zakat.update.no_start_to_confirm"))}/
    assert_select "#zakat_confirm_start", count: 0
  end

  test "the running hawl shows twelve lunar months and links its readiness items to their forms" do
    set_preferences(preview: true, zakat: true)
    @user.family.update!(currency: "USD")
    first_day = Date.current - 20
    ExchangeRate.upsert_all((first_day..Date.current).map { |date|
      { from_currency: "XAU", to_currency: "USD", date: date, rate: Zakat::MetalPrice::TROY_OUNCE_GRAMS * 100 }
    }, unique_by: %i[from_currency to_currency date])
    account = @user.family.accounts.create!(name: "Savings", owner: @user, balance: 0, currency: "USD", accountable: Depository.new)
    account.balances.create!(date: Date.current - 800, balance: 1_000_000, start_cash_balance: 1_000_000, currency: "USD")

    get zakat_path

    assert_select "#zakat_hawl [data-segment-state]", count: 12
    assert_select "#zakat_hawl a[href='#{hawl_start_zakat_path}']"
    assert_select "#zakat_readiness a[href='#{hawl_start_zakat_path}']"

    get hawl_start_zakat_path
    assert_select "dialog form#zakat_confirm_start input[name='hawl_start_confirmed_on']"
  end

  test "shows the estimate for a completed hawl with the price it used" do
    set_preferences(preview: true, zakat: true)
    family = @user.family
    family.update!(currency: "USD")
    accounts(:credit_card).create_zakat_asset_profile!(debt_deduction: "none")
    accounts(:depository).create_zakat_asset_profile!(ownership: "shared")
    accounts(:connected).create_zakat_asset_profile!(ownership: "shared")
    account = family.accounts.create!(name: "Zakat savings", owner: @user, balance: 0, currency: "USD",
                                      accountable: Depository.new)
    start = Zakat::HijriCalendar.add_years(Date.current, -1) - 10
    account.balances.create!(date: start, balance: 10_000, start_cash_balance: 10_000, currency: "USD")
    ExchangeRate.upsert_all((start..Date.current).map { |date|
      { from_currency: "XAU", to_currency: "USD", date: date, rate: Zakat::MetalPrice::TROY_OUNCE_GRAMS * 100 }
    }, unique_by: %i[from_currency to_currency date])

    get zakat_path

    assert_response :success
    assert_select "#zakat_completed_hawls", text: /250/
    assert_select "#zakat_completed_hawls", text: /#{Regexp.escape(I18n.t("zakat.metal_prices.sources.market"))}/
    assert_select "#zakat_estimate", text: /250/
  end

  test "asset and debt rows show rounded values in the family currency only" do
    set_preferences(preview: true, zakat: true)
    @user.family.update!(currency: "ILS")
    cash = accounts(:depository)
    card = accounts(:credit_card)
    cash.balances.create!(date: Date.current, currency: "USD", balance: "8253.1225", start_cash_balance: "8253.1225")
    card.balances.create!(date: Date.current, currency: "USD", balance: "1000.49", start_cash_balance: "1000.49")
    card.create_zakat_asset_profile!(debt_deduction: "amount", debt_deduction_amount: "200.1")
    ExchangeRate.create!(from_currency: "USD", to_currency: "ILS", date: Date.current, rate: 4)

    get zakat_path(tab: "assets")

    assert_response :success
    assert_select "#zakat_account_#{cash.id} .privacy-sensitive", text: "₪33,012", count: 1
    assert_select "#zakat_account_#{cash.id}", text: /Cash and savings|\$|33,012\.49/, count: 0
    assert_select "#zakat_account_#{card.id}", text: /Total debt ₪4,002.*Subtract ₪800/m
    assert_select "#zakat_account_#{card.id}", text: /\$|4,001\.96/, count: 0
  end

  test "debt rows show available due dates separately from the deduction" do
    set_preferences(preview: true, zakat: true)
    loan = accounts(:loan)
    card = accounts(:credit_card)
    card.accountable.update!(statement_close_day: 10, due_day: 25)
    card.create_zakat_asset_profile!(debt_deduction: "none")
    upcoming = loan.accountable.amortization_schedule.next_payment(Date.current)

    get zakat_path(tab: "assets")

    due_label = I18n.t("zakat.account_row.payment_due", date: "")
    loan_date = @controller.view_context.format_date(upcoming.date)
    card_date = @controller.view_context.format_date(card.accountable.next_payment_due_date)
    assert_select "#zakat_account_#{loan.id}", text: /#{Regexp.escape(due_label + loan_date)}/
    assert_select "#zakat_account_#{card.id}", text: /#{Regexp.escape(due_label + card_date)}/
    assert_select "#zakat_account_#{card.id}", text: /#{I18n.t("zakat.statuses.not_deducted")}/
    assert_select "#zakat_account_#{accounts(:other_liability).id}", text: /#{Regexp.escape(due_label)}/, count: 0
  end

  test "ignores the removed personal jewellery setting" do
    set_preferences(preview: true, zakat: true)

    patch zakat_path(include_personal_jewellery: true, tab: "assets")

    assert_redirected_to zakat_path(tab: "assets")
    assert_not @user.reload.preferences.key?("zakat_include_personal_jewellery")
  end

  test "refuses a confirmed start date when the running hawl cannot take one" do
    set_preferences(preview: true, zakat: true)

    patch zakat_path(hawl_start_confirmed_on: "2026-01-15")

    assert_equal I18n.t("zakat.update.no_start_to_confirm"), flash[:alert]
    assert_nil @user.reload.zakat_hawl_start_confirmed_on
  end

  test "saves a confirmed hawl start date within the range, explains a refused one, and clears it when blank" do
    set_preferences(preview: true, zakat: true)
    @user.family.update!(currency: "USD")
    first_day = Date.current - 20 # prices start here; the wealth was held long before
    ExchangeRate.upsert_all((first_day..Date.current).map { |date|
      { from_currency: "XAU", to_currency: "USD", date: date, rate: Zakat::MetalPrice::TROY_OUNCE_GRAMS * 100 }
    }, unique_by: %i[from_currency to_currency date])
    account = @user.family.accounts.create!(name: "Savings", owner: @user, balance: 0, currency: "USD", accountable: Depository.new)
    account.balances.create!(date: Date.current - 800, balance: 1_000_000, start_cash_balance: 1_000_000, currency: "USD")

    valid = first_day - 100
    patch zakat_path(hawl_start_confirmed_on: valid.iso8601)
    assert_equal valid, @user.reload.zakat_hawl_start_confirmed_on

    too_early = Zakat::HijriCalendar.add_years(first_day, -1) - 1
    patch zakat_path(hawl_start_confirmed_on: too_early.iso8601)
    assert_match(/Sure cannot assess a hawl it has no data for/, flash[:alert])
    assert_equal valid, @user.reload.zakat_hawl_start_confirmed_on

    patch zakat_path(hawl_start_confirmed_on: (Date.current + 1).iso8601)
    assert_equal I18n.t("zakat.update.invalid_start_date"), flash[:alert]
    assert_equal valid, @user.reload.zakat_hawl_start_confirmed_on

    patch zakat_path(hawl_start_confirmed_on: "")
    assert_nil @user.reload.zakat_hawl_start_confirmed_on
  end

  test "the settings dialog defaults to gold and saves silver for this user only" do
    set_preferences(preview: true, zakat: true)
    get settings_zakat_path
    assert_select "dialog [aria-current='true']", text: I18n.t("zakat.settings.nisab.bases.gold")
    assert_select "dialog a[data-turbo-frame='_top'][data-turbo-method='patch']", count: 2
    assert_select "dialog #zakat_price_settings a[href='#{zakat_metal_prices_path}'][data-turbo-frame='modal']"
    assert_select "dialog", text: /#{I18n.t("zakat.settings.fixed.jewellery_value")}/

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
