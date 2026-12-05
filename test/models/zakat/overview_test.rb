require "test_helper"

class Zakat::OverviewTest < ActiveSupport::TestCase
  setup do
    @user = users(:family_admin)
    @family = @user.family
    @overview = Zakat::Overview.new(user: @user)
  end

  test "groups the user's own accounts into Zakat categories" do
    accounts(:other_asset).create_zakat_asset_profile!(metal: "gold", weight_grams: 10, karat: 21)

    groups = @overview.account_groups.transform_values { |rows| rows.map(&:account) }

    assert_includes groups[:cash], accounts(:depository)
    assert_includes groups[:gold], accounts(:other_asset)
    assert_includes groups[:property], accounts(:property)
    assert_includes groups[:debts], accounts(:loan)
    assert_includes groups[:debts], accounts(:credit_card)
    assert_includes groups[:other], accounts(:investment)
    assert_empty groups[:silver]
  end

  test "leaves out accounts the user can see but does not own" do
    overview = Zakat::Overview.new(user: users(:family_member))

    assert_not_includes overview.account_groups.values.flatten.map(&:account), accounts(:depository)
  end

  test "keeps the user's own accounts marked as shared, as unsupported" do
    accounts(:depository).create_zakat_asset_profile!(ownership: "shared")

    row = @overview.account_groups[:cash].find { |r| r.account == accounts(:depository) }

    assert_equal [ :unsupported, :shared_ownership ], [ row.classification.status, row.classification.reason ]
  end

  test "nisab defaults to 85 grams of gold and can use 595 grams of silver" do
    @family.zakat_metal_prices.create!(metal: "gold", date: Date.current, price_per_gram: 100, currency: @family.currency)
    @family.zakat_metal_prices.create!(metal: "silver", date: Date.current, price_per_gram: BigDecimal("1.2"), currency: @family.currency)

    assert_equal [ "gold", 85, BigDecimal("8500") ], [ @overview.nisab.basis, @overview.nisab.grams, @overview.nisab.value.amount ]

    @user.update!(preferences: @user.preferences.merge("zakat_nisab_basis" => "silver"))
    nisab = Zakat::Overview.new(user: @user).nisab
    assert_equal [ "silver", 595, BigDecimal("714") ], [ nisab.basis, nisab.grams, nisab.value.amount ]
  end

  test "nisab has no value without a price" do
    assert_nil @overview.nisab.value
  end

  test "lists shared accounts with the left-out accounts, not under their category" do
    shared = accounts(:depository)
    shared.create_zakat_asset_profile!(ownership: "shared")
    overview = Zakat::Overview.new(user: @user)

    assert_not_includes overview.section_rows(:cash).map(&:account), shared
    assert_includes overview.left_out_rows.map(&:account), shared
    assert overview.section_rows(:cash, :gold, :silver, :property, :debts).none? { |row| row.classification.status == :unsupported }
    assert_equal overview.account_groups[:other].size + overview.account_groups.except(:other).values.flatten.count { |row| row.classification.status == :unsupported },
                 overview.left_out_rows.size
  end

  test "counts accounts that need review" do
    assert_equal @overview.account_groups.values.flatten.count { |row| row.classification.status == :needs_review },
                 @overview.needs_review_count
    assert @overview.needs_review_count.positive?
  end

  test "status is undetermined when today cannot be priced" do
    assert_nil @overview.calculation.current_hawl
    assert @overview.calculation.today_unknown?
    assert_equal :undetermined, @overview.status
  end

  test "a running hawl is in progress, and unverified when it may have started earlier" do
    @family.update!(currency: "USD")
    price_gold_since(Date.current - 20)
    savings = @family.accounts.create!(name: "Savings", owner: @user, balance: 0, currency: "USD", accountable: Depository.new)
    savings.balances.create!(date: Date.current - 20, balance: 1_000_000, start_cash_balance: 1_000_000, currency: "USD")
    overview = Zakat::Overview.new(user: @user)

    assert overview.calculation.current_hawl
    assert_equal :unverified, overview.status
    assert_equal 12, overview.hawl_cycle.months.size
    assert_includes overview.readiness_items.map(&:kind), :start_unknown
  end

  test "status is below the nisab when today is valued under it" do
    @family.update!(currency: "USD")
    price_gold_since(Date.current - 5)
    @user.accessible_accounts.where(owner: @user).find_each { |account| account.create_zakat_asset_profile!(ownership: "shared") if ZakatAssetProfile.supported?(account) }
    overview = Zakat::Overview.new(user: @user)

    assert_nil overview.calculation.current_hawl
    assert_not overview.calculation.today_unknown?
    assert_equal :below_nisab, overview.status
    assert_nil overview.hawl_cycle
  end

  test "readiness lists each account that needs review with its reason" do
    items = @overview.readiness_items.select { |item| item.kind == :account_review }
    review_rows = @overview.account_groups.values.flatten.select { |row| row.classification.status == :needs_review }

    assert_equal review_rows.map(&:account), items.map(&:account)
    assert_equal review_rows.map { |row| row.classification.reason }, items.map(&:reason)
  end

  private
    def price_gold_since(date)
      ExchangeRate.upsert_all((date..Date.current).map { |day|
        { from_currency: "XAU", to_currency: "USD", date: day, rate: Zakat::MetalPrice::TROY_OUNCE_GRAMS * 100 }
      }, unique_by: %i[from_currency to_currency date])
    end
end
