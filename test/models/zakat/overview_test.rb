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

  test "derives karat prices from the pure gold price" do
    @family.zakat_metal_prices.create!(metal: "gold", date: Date.current, price_per_gram: 120, currency: @family.currency)

    prices = @overview.karat_prices.transform_values(&:amount)

    assert_equal [ 24, 22, 21, 18, 14, 9 ], prices.keys
    assert_equal [ BigDecimal("120"), BigDecimal("110"), BigDecimal("105"), BigDecimal("90"), BigDecimal("70"), BigDecimal("45") ], prices.values
  end

  test "counts accounts that need review" do
    assert_equal @overview.account_groups.values.flatten.count { |row| row.classification.status == :needs_review },
                 @overview.needs_review_count
    assert @overview.needs_review_count.positive?
  end
end
