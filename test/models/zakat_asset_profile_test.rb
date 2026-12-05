require "test_helper"

class ZakatAssetProfileTest < ActiveSupport::TestCase
  test "ownership can be confirmed on cash and liability accounts" do
    %i[depository credit_card loan other_liability].each do |name|
      profile = ZakatAssetProfile.new(account: accounts(name), ownership: "sole")
      assert profile.valid?, "#{name}: #{profile.errors.full_messages.to_sentence}"
    end
  end

  test "ownership left blank keeps the sole-ownership assumption; only shared is shared" do
    profile = ZakatAssetProfile.new(account: accounts(:depository), ownership: "")

    assert profile.valid?
    assert_nil profile.ownership
    assert_not profile.shared?
    assert ZakatAssetProfile.new(ownership: "shared").shared?
  end

  test "investment, crypto and vehicle accounts are not supported" do
    %i[investment crypto vehicle].each do |name|
      profile = ZakatAssetProfile.new(account: accounts(name), ownership: "sole")
      assert_not profile.valid?, name.to_s
      assert profile.errors.of_kind?(:account, :unsupported)
    end
  end

  test "purpose must fit the account type" do
    assert ZakatAssetProfile.new(account: accounts(:property), purpose: "rental").valid?
    assert_not ZakatAssetProfile.new(account: accounts(:property), purpose: "savings").valid?
    assert ZakatAssetProfile.new(account: accounts(:other_asset), purpose: "savings").valid?
    assert_not ZakatAssetProfile.new(account: accounts(:depository), purpose: "savings").valid?
  end

  test "gold needs weight and karat, and no silver purity" do
    profile = ZakatAssetProfile.new(account: accounts(:other_asset), metal: "gold", weight_grams: 20, karat: 21,
                                    purpose: "savings", acquired_on: Date.new(2024, 1, 1))
    assert profile.valid?

    profile.purity_permille = 925
    assert_not profile.valid?
    assert profile.errors.of_kind?(:purity_permille, :present)

    profile.purity_permille = nil
    profile.karat = 20
    assert_not profile.valid?

    profile.karat = 9
    assert profile.valid?

    profile.karat = 21
    profile.weight_grams = nil
    assert_not profile.valid?
  end

  test "silver needs weight and purity, and no karat" do
    profile = ZakatAssetProfile.new(account: accounts(:other_asset), metal: "silver", weight_grams: 500, purity_permille: 925)
    assert profile.valid?

    profile.karat = 21
    assert_not profile.valid?
    assert profile.errors.of_kind?(:karat, :present)

    profile.karat = nil
    profile.purity_permille = 1001
    assert_not profile.valid?
  end

  test "metal details are rejected outside other asset accounts" do
    profile = ZakatAssetProfile.new(account: accounts(:property), metal: "gold", weight_grams: 10, karat: 24)

    assert_not profile.valid?
    assert profile.errors.of_kind?(:metal, :present)
  end

  test "pure grams convert gold to 24K and silver by purity" do
    gold = ZakatAssetProfile.new(metal: "gold", weight_grams: BigDecimal("20"), karat: 21)
    silver = ZakatAssetProfile.new(metal: "silver", weight_grams: BigDecimal("500"), purity_permille: 925)
    incomplete = ZakatAssetProfile.new(metal: "gold", weight_grams: BigDecimal("20"))

    assert_equal BigDecimal("17.5"), gold.pure_grams
    assert_equal BigDecimal("462.5"), silver.pure_grams
    assert_nil incomplete.pure_grams
  end

  test "weight without a metal and future acquisition dates are rejected" do
    assert_not ZakatAssetProfile.new(account: accounts(:other_asset), weight_grams: 10).valid?
    assert_not ZakatAssetProfile.new(account: accounts(:property), acquired_on: Date.current + 1).valid?
    assert_not ZakatAssetProfile.new(account: accounts(:depository), acquired_on: Date.current).valid?
  end

  test "debt choices apply to liabilities only, and a fixed amount must be positive" do
    assert ZakatAssetProfile.new(account: accounts(:loan), debt_deduction: "full").valid?
    assert ZakatAssetProfile.new(account: accounts(:loan), debt_deduction: "amount", debt_deduction_amount: 500).valid?
    assert_not ZakatAssetProfile.new(account: accounts(:loan), debt_deduction: "amount").valid?
    assert_not ZakatAssetProfile.new(account: accounts(:loan), debt_deduction: "none", debt_deduction_amount: 500).valid?
    assert_not ZakatAssetProfile.new(account: accounts(:loan), debt_deduction: "half").valid?
    assert_not ZakatAssetProfile.new(account: accounts(:depository), debt_deduction: "full").valid?
  end

  test "credit cards are deducted in full by default; other liabilities have no default" do
    assert_equal "full", ZakatAssetProfile.new(account: accounts(:credit_card)).effective_debt_deduction
    assert_equal "none", ZakatAssetProfile.new(account: accounts(:credit_card), debt_deduction: "none").effective_debt_deduction
    assert_nil ZakatAssetProfile.new(account: accounts(:loan)).effective_debt_deduction
  end
end
