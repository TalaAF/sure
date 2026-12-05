require "test_helper"

class Zakat::BreakdownTest < ActiveSupport::TestCase
  setup do
    @user = users(:family_admin)
    @family = @user.family
    @family.update!(currency: "USD")
    @as_of = Date.new(2026, 11, 1)
    @start = Zakat::HijriCalendar.add_years(@as_of, -1) - 10
    @completion = Zakat::HijriCalendar.add_years(@start, 1)
    rows = (@start - 5..@as_of).map { |date| { from_currency: "XAU", to_currency: "USD", date: date, rate: Zakat::MetalPrice::TROY_OUNCE_GRAMS * 100 } }
    ExchangeRate.upsert_all(rows, unique_by: %i[from_currency to_currency date])

    @cash = create_account("Savings", Depository.new, 8_000)
    @property = create_account("Plot", Property.new, 3_000, profile: { purpose: "resale" })
    @property.entries.create!(date: @start, name: "Initial valuation", amount: 2_000, currency: "USD", entryable: Valuation.new)
    @property.entries.create!(date: @start + 20, name: "Valuation", amount: 3_000, currency: "USD", entryable: Valuation.new)
    @gold = create_account("Coins", OtherAsset.new, 0, profile: { metal: "gold", weight_grams: 24, karat: 21, purpose: "savings", acquired_on: @start })
    @card = create_account("Card", CreditCard.new, 500)
    @residence = create_account("Home", Property.new, 100_000, profile: { purpose: "personal_residence" })
  end

  test "lists each included, deducted and excluded account, with totals that match the hawl scan" do
    overview = Zakat::Overview.new(user: @user, as_of: @as_of)
    breakdown = overview.breakdown(@completion)

    assert_includes breakdown.cash.map(&:account), @cash
    assert_equal [ [ @property, Money.new(3_000, "USD"), @start + 20 ] ], breakdown.property.map { |l| [ l.account, l.value, l.valued_on ] }
    assert_equal [ [ @gold, BigDecimal(21), Money.new(2_100, "USD") ] ], breakdown.metals.map { |l| [ l.account, l.pure_grams, l.value ] }
    assert_equal [ [ @card, "full", Money.new(500, "USD") ] ], breakdown.debts.map { |l| [ l.account, l.choice, l.deducted ] }
    assert_includes breakdown.excluded.map(&:account), @residence

    hawl = overview.calculation.completed_hawls.find { |h| h.end_date == @completion }
    assert_equal hawl.total, breakdown.net
    assert_equal Money.new(8_500, "USD"), breakdown.nisab
    assert_equal hawl.zakat, breakdown.zakat
    assert breakdown.complete?
  end

  test "a value that cannot be determined makes the breakdown incomplete, never zero" do
    ExchangeRate.where(from_currency: "XAU", date: (@as_of - 10)..@as_of).delete_all

    breakdown = Zakat::Overview.new(user: @user, as_of: @as_of).breakdown

    assert_nil breakdown.metals.first.value
    assert_not breakdown.complete?
    assert_nil breakdown.zakat
  end

  test "shows the outstanding debt separately from the capped deduction" do
    @card.create_zakat_asset_profile!(debt_deduction: "amount", debt_deduction_amount: 200)

    line = Zakat::Overview.new(user: @user, as_of: @as_of).breakdown(@completion).debts.find { |debt| debt.account == @card }

    assert_equal Money.new(500, "USD"), line.balance
    assert_equal Money.new(200, "USD"), line.deducted
  end

  test "subtotals a group of lines, or gives nil when one cannot be valued" do
    breakdown = Zakat::Overview.new(user: @user, as_of: @as_of).breakdown(@completion)

    assert_equal Money.new(2_100, "USD"), breakdown.subtotal(breakdown.metals)
    assert_equal breakdown.assets_total, breakdown.subtotal(breakdown.cash + breakdown.property + breakdown.metals)
    assert_equal @card, breakdown.line_for(@card).account
    assert_kind_of Zakat::Breakdown::DebtLine, breakdown.line_for(@card)
    assert_kind_of Zakat::Breakdown::AssetLine, breakdown.line_for(@cash)

    ExchangeRate.where(from_currency: "XAU", date: (@as_of - 10)..@as_of).delete_all
    today = Zakat::Overview.new(user: @user, as_of: @as_of).breakdown
    assert_nil today.subtotal(today.metals)
  end

  private
    def create_account(name, accountable, balance, profile: nil)
      account = @family.accounts.create!(name: "#{name} #{SecureRandom.hex(3)}", owner: @user, balance: 0, currency: "USD",
                                         accountable: accountable)
      account.create_zakat_asset_profile!(profile) if profile
      account.balances.create!(date: @start, balance: balance, start_cash_balance: balance, currency: "USD")
      account
    end
end
