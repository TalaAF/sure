require "test_helper"

# Pins the verified rules so any change to them is deliberate and reviewed
# against docs/zakat.md.
class Zakat::RulesTest < ActiveSupport::TestCase
  test "cash nisab is 85 grams of 24-karat gold (darifta.ps #310)" do
    assert_equal 85, Zakat::Rules::CASH_NISAB_GOLD_GRAMS
    assert_equal 24, Zakat::Rules::NISAB_GOLD_KARAT
  end

  test "silver benchmark is 200 dirham of 2.975 grams (Israa 116, p. 55)" do
    assert_equal 595, Zakat::Rules::SILVER_NISAB_GRAMS
    assert_equal %w[gold silver], Zakat::Rules::NISAB_BASES
  end

  test "rate is a quarter of a tenth (darifta.ps fatwa #889)" do
    assert_equal BigDecimal("0.025"), Zakat::Rules::RATE
  end

  test "every rule links to its documented source" do
    assert_equal %i[rate cash_nisab silver_nisab continuous_nisab property gold precious_metals jewellery_exemption debt_deduction],
                 Zakat::Rules::SOURCES.keys
    assert Zakat::Rules::SOURCES.values.all? { |url| url.start_with?("https://") }
  end
end
