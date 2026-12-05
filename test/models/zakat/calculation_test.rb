require "test_helper"

class Zakat::CalculationTest < ActiveSupport::TestCase
  setup do
    @user = users(:family_admin)
    @family = @user.family
    @family.update!(currency: "USD")
    @as_of = Date.new(2026, 11, 1)
    @account = cash_account
    # The balance starts ten days before the date one Hijri year ago, so one hawl completes.
    @start = Zakat::HijriCalendar.add_years(@as_of, -1) - 10
    @completion = Zakat::HijriCalendar.add_years(@start, 1)
    market_prices(@start - 5..@as_of, 100) # nisab: 85 g × 100 = 8,500
  end

  test "cash held above the nisab for a whole Hijri year completes a hawl at 2.5% of that day's total" do
    balance(@start, 10_000)
    balance(@completion - 5, 12_000)

    hawl = calculation.latest_hawl

    assert_equal [ @start, @completion ], [ hawl.start_date, hawl.end_date ]
    assert_equal Money.new(12_000, "USD"), hawl.total
    assert_equal Money.new(300, "USD"), hawl.zakat
    assert_equal Money.new(8_500, "USD"), hawl.nisab
    assert_equal [ :market, @completion ], [ hawl.price.source, hawl.price.date ]
    assert hawl.may_have_started_earlier
    assert_nil calculation.relevant_gap
    # The next hawl starts on the completion date.
    assert_equal @completion, calculation.current_hawl.start_date
  end

  test "a single day below the nisab breaks the hawl, which restarts when the nisab is reached again" do
    balance(@start, 10_000)
    balance(@start + 100, 1_000)
    balance(@start + 101, 10_000)

    assert_empty calculation.completed_hawls
    assert_equal @start + 101, calculation.current_hawl.start_date
    assert_equal Zakat::HijriCalendar.add_years(@start + 101, 1), calculation.current_hawl.end_date
    assert_not calculation.current_hawl.may_have_started_earlier
  end

  test "a backdated balance change is reflected the next time it is calculated" do
    balance(@start, 10_000)
    assert calculation.latest_hawl

    balance(@start + 100, 1_000)
    balance(@start + 101, 10_000)

    assert_nil calculation.latest_hawl
  end

  test "with only recent prices, the hawl is tracked from the first priced day and not confirmed as complete" do
    balance(@start - 800, 10_000)
    ExchangeRate.where(from_currency: "XAU").where(date: ...(@as_of - 28)).delete_all

    assert_empty calculation.completed_hawls
    assert_equal [ @as_of - 29, :price ], [ calculation.gap.date, calculation.gap.reason ]
    assert_equal @as_of - 28, calculation.current_hawl.start_date
    assert calculation.current_hawl.may_have_started_earlier
    assert_not calculation.today_unknown?
  end

  test "a market price is used for at most three days; after that the day is a gap, which does not reset the hawl" do
    balance(@start, 10_000)
    ExchangeRate.where(from_currency: "XAU", date: (@start + 100)..(@start + 104)).delete_all

    assert_equal [ @start + 104, :price ], [ calculation.gap.date, calculation.gap.reason ]
    hawl = calculation.latest_hawl
    assert_equal [ @start, @completion ], [ hawl.start_date, hawl.end_date ]
    assert_equal [ 2, @start + 103 ], [ hawl.unverified_days, hawl.first_unverified_on ]
    assert hawl.continuity_unverified?
    assert_equal Money.new(250, "USD"), hawl.zakat
  end

  test "a gap on the completion day leaves the hawl without an amount" do
    balance(@start, 10_000)
    ExchangeRate.where(from_currency: "XAU", date: (@completion - 4)..@completion).delete_all

    hawl = calculation.latest_hawl
    assert_equal @completion, hawl.end_date
    assert_not hawl.assessable?
    assert_nil hawl.zakat
  end

  test "a gap before any hawl never starts one" do
    balance(@start, 10_000)
    ExchangeRate.where(from_currency: "XAU", date: ..(@start + 200)).delete_all

    assert_empty calculation.completed_hawls
    assert_equal @start + 201, calculation.current_hawl.start_date
    assert calculation.current_hawl.may_have_started_earlier
  end

  test "gold is valued from its acquisition date at its pure weight and the day's price" do
    gold = metal_account("gold", acquired_on: @start + 10, weight_grams: 100, karat: 24) # 100 g × 100 = 10,000

    result = calculation(accounts: [], metals: [ gold ])

    hawl = result.latest_hawl
    assert_equal [ @start + 10, Money.new(10_000, "USD") ], [ hawl.start_date, hawl.total ]
  end

  test "a metal stops counting on the day its account was disabled, and keeps its history before" do
    gold = metal_account("gold", acquired_on: @start, weight_grams: 100, karat: 24)
    gold.update_columns(status: "disabled", disabled_at: (@completion + 5).to_time)

    result = calculation(accounts: [], metals: [ gold ])

    assert_equal @completion, result.latest_hawl.end_date
    assert_nil result.current_hawl
  end

  test "a disabled cash account contributes nothing from the day it was disabled" do
    balance(@start, 10_000)
    @account.update_columns(status: "disabled", disabled_at: (@start + 100).to_time)

    assert_empty calculation.completed_hawls
    assert_nil calculation.current_hawl
  end

  test "a held silver item with no price is a gap, not zero" do
    balance(@start, 9_000)
    silver = metal_account("silver", acquired_on: @start, weight_grams: 1_000, purity_permille: 1000)
    market_prices(@start - 5..@as_of, 1, code: "XAG")
    ExchangeRate.where(from_currency: "XAG", date: (@start + 100)..(@start + 105)).delete_all

    result = calculation(metals: [ silver ])

    assert_equal [ @start + 105, :price ], [ result.gap.date, result.gap.reason ]
    hawl = result.latest_hawl
    assert_equal @start, hawl.start_date
    assert_equal 3, hawl.unverified_days
    assert_equal Money.new(10_000, "USD"), hawl.total
  end

  test "cash and resale property are added together to reach the nisab" do
    balance(@start, 5_000)
    property = @family.accounts.create!(name: "Plot", owner: @user, balance: 0, currency: "USD", accountable: Property.new)
    property.entries.create!(date: @start, name: "Valuation", amount: 4_000, currency: "USD", entryable: Valuation.new)

    result = calculation(accounts: [ @account, property ])

    assert_equal Money.new(9_000, "USD"), result.latest_hawl.total
  end

  test "deducted debts reduce net wealth; a fixed amount is capped at the balance" do
    balance(@start, 10_000)
    card = liability(CreditCard.new, balance: 500)
    loan = liability(Loan.new, balance: 1_000, debt_deduction: "amount", debt_deduction_amount: 2_000)

    assert_equal Money.new(8_500, "USD"), calculation(debts: [ card, loan ]).latest_hawl.total
  end

  test "a debt that takes net wealth below the nisab resets the hawl" do
    balance(@start, 10_000)
    loan = liability(Loan.new, balance: 3_000, debt_deduction: "amount", debt_deduction_amount: 2_000, on: @start + 100)
    loan.balances.create!(date: @start + 101, balance: 0, start_cash_balance: 0, currency: "USD")

    result = calculation(debts: [ loan ])

    assert_empty result.completed_hawls
    assert_equal @start + 101, result.current_hawl.start_date
  end

  test "a confirmed start date applies only before the first day with data, within a Hijri year" do
    balance(@start - 800, 10_000)
    ExchangeRate.where(from_currency: "XAU").where(date: ...(@as_of - 28)).delete_all

    confirm_start(@as_of - 200)
    current = calculation.current_hawl
    assert_equal [ @as_of - 200, true, false ], [ current.start_date, current.start_confirmed, current.may_have_started_earlier ]
    assert_equal [ 200, (current.end_date - @as_of).to_i ], [ current.elapsed_days, current.remaining_days ]

    confirm_start(@as_of - 500)
    assert_equal [ @as_of - 28, true ], [ calculation.current_hawl.start_date, calculation.current_hawl.may_have_started_earlier ]
  end

  test "a confirmed start date is ignored for a hawl with data from its start" do
    balance(@start, 10_000)
    balance(@start + 100, 1_000)
    balance(@start + 101, 10_000)
    confirm_start(@start)

    assert_equal [ @start + 101, false ], [ calculation.current_hawl.start_date, calculation.current_hawl.start_confirmed ]
  end

  test "hawl dates stay fixed as the lookback moves, with consecutive annual hawls from the first priced day" do
    first = Zakat::HijriCalendar.add_years(@as_of, -3) - 50
    ends = [ 1, 2, 3 ].map { |years| Zakat::HijriCalendar.add_years(first, years) }
    market_prices(first..@as_of + 40, 100)
    balance(first - 10, 10_000)

    results = [ @as_of, @as_of + 1, @as_of + 30 ].map do |as_of|
      result = Zakat::Calculation.new(user: @user, accounts: [ @account ], as_of: as_of)
      [ result.completed_hawls.map { |hawl| [ hawl.start_date, hawl.end_date, hawl.zakat ] }, result.current_hawl.start_date ]
    end

    periods = [ first, *ends ].each_cons(2).map { |start, finish| [ start, finish, Money.new(250, "USD") ] }
    expected = [ periods, ends.last ]
    assert_equal [ expected ] * 3, results
  end

  test "with a recorded hawl, the next day lists no new hawl and the recorded one still matches" do
    first = Zakat::HijriCalendar.add_years(@as_of, -3) - 50
    market_prices(first..@as_of + 1, 100)
    balance(first - 10, 10_000)
    recorded = ZakatAssessment.record!(user: @user, hawl: calculation.latest_hawl)

    overview = Zakat::Overview.new(user: @user, as_of: @as_of + 1)
    overview.stubs(:calculation).returns(Zakat::Calculation.new(user: @user, accounts: [ @account ], as_of: @as_of + 1))

    assert_equal recorded.hawl_end_date, overview.hawl_for(recorded).end_date
    unrecorded = overview.unrecorded_hawls
    assert_equal 2, unrecorded.size
    assert_equal recorded.hawl_start_date, unrecorded.first.end_date
    assert unrecorded.none? { |hawl| overview.overlapping_assessment(hawl) }
  end

  test "an old confirmed start date is never reused for a hawl that starts after a known drop below the nisab" do
    balance(@start, 10_000)
    balance(@start + 100, 1_000) # known below on +100..+103 (the +100 price covers three days)
    ExchangeRate.where(from_currency: "XAU", date: (@start + 101)..(@start + 110)).delete_all # +104..+110: no data
    balance(@start + 111, 10_000)

    confirm_start(@start + 50)
    current = calculation.current_hawl
    assert_equal [ @start + 111, false, true ], [ current.start_date, current.start_confirmed, current.may_have_started_earlier ]
    assert_equal (@start + 104)..(@start + 110), calculation.confirmable_start_range
    assert_not calculation.confirmable_start?(@start + 103)

    confirm_start(@start + 105)
    assert_equal [ @start + 105, true ], [ calculation.current_hawl.start_date, calculation.current_hawl.start_confirmed ]
  end

  test "only gaps in the running hawl, or today, make the estimate incomplete" do
    balance(@start - 800, 10_000)
    ExchangeRate.where(from_currency: "XAU").where(date: ...(@as_of - 28)).delete_all

    assert calculation.gap # before the running hawl started
    assert_nil calculation.relevant_gap

    ExchangeRate.where(from_currency: "XAU", date: (@as_of - 10)..(@as_of - 5)).delete_all
    assert_equal [ @as_of - 5, :price ], [ calculation.relevant_gap.date, calculation.relevant_gap.reason ]
  end

  test "each day uses its own price: a later price never applies to an earlier day" do
    balance(@start, 10_000)
    market_prices(@completion + 1..@as_of, 200) # nisab 17,000 from the day after completion

    assert_equal BigDecimal(100), calculation.latest_hawl.price.per_gram.amount
    assert_nil calculation.current_hawl
  end

  test "a local price replaces the market price for its exact date only" do
    balance(@start, 10_000)
    manual_price(@completion, 110)
    manual_price(@start + 50, 1_000) # nisab 85,000 on that day only: breaks the hawl

    assert_nil calculation.latest_hawl
    assert_equal @start + 51, calculation.current_hawl.start_date

    @family.zakat_metal_prices.where(date: @start + 50).delete_all
    hawl = calculation.latest_hawl
    assert_equal [ :manual, BigDecimal(110) ], [ hawl.price.source, hawl.price.per_gram.amount ]
    assert_equal Money.new(9_350, "USD"), hawl.nisab
  end

  test "uses the silver benchmark when chosen" do
    @user.update!(preferences: @user.preferences.merge("zakat_nisab_basis" => "silver"))
    market_prices(@start - 5..@as_of, 2, code: "XAG")
    balance(@start, 1_500) # above 595 g × 2 = 1,190

    assert_equal Money.new(1_190, "USD"), calculation.latest_hawl.nisab
  end

  test "with no price at all, today cannot be determined" do
    ExchangeRate.where(from_currency: "XAU").delete_all
    balance(@start, 10_000)

    assert calculation.today_unknown?
    assert_nil calculation.latest_hawl
    assert_nil calculation.current_hawl
  end

  test "a balance with no exchange rate into the family currency cannot be checked" do
    other = cash_account(currency: "CHF")
    other.balances.create!(date: @start, balance: 10, start_cash_balance: 10, currency: "CHF")

    result = Zakat::Calculation.new(user: @user, accounts: [ @account, other ], as_of: @as_of)

    assert_equal [ @as_of, :exchange_rate ], [ result.gap.date, result.gap.reason ]
    assert result.today_unknown?
  end

  test "known zero wealth before the first priced day still limits a confirmed start" do
    first = Zakat::HijriCalendar.add_years(@as_of, -3)
    market_prices(first..@as_of, 100)
    balance(first - 5, 0)
    balance(first - 1, 10_000)
    confirm_start(first - 10)

    hawl = calculation.completed_hawls.first

    assert_equal first, hawl.start_date
    assert_not hawl.start_confirmed
  end

  test "a future-only FX rate does not make the completion day assessable" do
    balance(@start, 10_000)
    other = cash_account(currency: "CHF")
    other.balances.create!(date: @completion, balance: 10, start_cash_balance: 10, currency: "CHF")
    ExchangeRate.create!(from_currency: "CHF", to_currency: "USD", date: @completion + 1, rate: 2)

    result = calculation(accounts: [ @account, other ])

    assert_nil result.latest_hawl.zakat
    assert_equal @completion, result.latest_hawl.first_unverified_on
    assert_equal Money.new(10_020, "USD"), result.current_hawl.total
  end

  test "an out-of-calendar confirmation is ignored" do
    balance(@start, 10_000)
    confirm_start(Date.new(1000, 1, 1))

    assert_equal @start, calculation.latest_hawl.start_date
    assert_not calculation.latest_hawl.start_confirmed
  end

  test "overdrawn accounts count as zero" do
    balance(@start, 10_000)
    overdrawn = cash_account
    overdrawn.balances.create!(date: @start, balance: -5_000, start_cash_balance: -5_000, currency: "USD")

    result = Zakat::Calculation.new(user: @user, accounts: [ @account, overdrawn ], as_of: @as_of)

    assert_equal Money.new(10_000, "USD"), result.latest_hawl.total
  end

  test "the page's calculation leaves out accounts marked shared and accounts of other members" do
    @account.create_zakat_asset_profile!(ownership: "shared")
    others = cash_account(owner: users(:family_member))

    accounts = Zakat::Overview.new(user: @user, as_of: @as_of).calculation.accounts

    assert_includes accounts, accounts(:depository)
    assert_not_includes accounts, @account
    assert_not_includes accounts, others
  end

  private
    def calculation(accounts: [ @account ], debts: [], metals: [])
      Zakat::Calculation.new(user: @user, accounts:, debts:, metals:, as_of: @as_of)
    end

    def metal_account(metal, acquired_on:, **details)
      account = @family.accounts.create!(name: "#{metal} #{SecureRandom.hex(3)}", owner: @user, balance: 0, currency: "USD",
                                         accountable: OtherAsset.new)
      account.create_zakat_asset_profile!(metal:, purpose: "savings", acquired_on:, **details)
      account
    end

    def liability(accountable, balance:, on: @start, **details)
      account = @family.accounts.create!(name: "Debt #{SecureRandom.hex(3)}", owner: @user, balance: 0, currency: "USD",
                                         accountable: accountable)
      account.create_zakat_asset_profile!(details) if details.any?
      account.balances.create!(date: on, balance: balance, start_cash_balance: balance, currency: "USD")
      account
    end

    def confirm_start(date)
      @user.update!(preferences: @user.preferences.merge("zakat_hawl_start_confirmed_on" => date.iso8601))
    end

    def cash_account(currency: "USD", owner: @user)
      @family.accounts.create!(name: "Zakat cash #{SecureRandom.hex(3)}", owner: owner, balance: 0, currency: currency,
                               accountable: Depository.new)
    end

    def balance(date, amount)
      @account.balances.create!(date: date, balance: amount, start_cash_balance: amount, currency: "USD")
    end

    # A daily USD market price for every day in the range.
    def market_prices(dates, per_gram, code: "XAU")
      rows = dates.map { |date| { from_currency: code, to_currency: "USD", date: date, rate: Zakat::MetalPrice::TROY_OUNCE_GRAMS * per_gram } }
      ExchangeRate.upsert_all(rows, unique_by: %i[from_currency to_currency date])
    end

    def manual_price(date, per_gram)
      @family.zakat_metal_prices.create!(metal: "gold", date: date, price_per_gram: per_gram, currency: "USD")
    end
end
