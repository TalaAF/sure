require "test_helper"

class Zakat::AssetClassifierTest < ActiveSupport::TestCase
  setup do
    @owner = users(:family_admin)
    @classifier = Zakat::AssetClassifier.new(user: @owner)
  end

  # [account fixture, Zakat details, expected status, expected reason, expected source]
  CASES = [
    [ :investment,      { ownership: nil },                                                        :unsupported,  :outside_mvp,           nil ],
    [ :crypto,          { ownership: nil },                                                        :unsupported,  :outside_mvp,           nil ],
    [ :vehicle,         { ownership: nil },                                                        :unsupported,  :outside_mvp,           nil ],
    [ :depository,      nil,                                                                       :needs_review, :ownership_unconfirmed, nil ],
    [ :depository,      { ownership: nil },                                                        :needs_review, :ownership_unconfirmed, nil ],
    [ :depository,      { ownership: "shared" },                                                   :unsupported,  :shared_ownership,      nil ],
    [ :depository,      { ownership: "sole" },                                                     :zakatable,    :cash,                  :cash_nisab ],
    [ :credit_card,     { ownership: "sole" },                                                     :needs_review, :debt_rules_pending,    :debt_deduction ],
    [ :loan,            { ownership: "sole" },                                                     :needs_review, :debt_rules_pending,    :debt_deduction ],
    [ :other_liability, { ownership: "sole" },                                                     :needs_review, :debt_rules_pending,    :debt_deduction ],
    [ :loan,            { ownership: "shared" },                                                   :unsupported,  :shared_ownership,      nil ],
    [ :property,        { ownership: "sole" },                                                     :needs_review, :purpose_missing,       nil ],
    [ :property,        { ownership: "sole", purpose: "personal_residence" },                      :exempt,       :personal_residence,    :property ],
    [ :property,        { ownership: "sole", purpose: "rental" },                                  :exempt,       :rental_property_value, :property ],
    [ :property,        { ownership: "sole", purpose: "resale" },                                  :zakatable,    :trade_goods,           :property ],
    [ :other_asset,     { ownership: "sole" },                                                     :needs_review, :asset_kind_unknown,    nil ],
    [ :other_asset,     { ownership: "sole", metal: "gold", weight_grams: 10, karat: 21 },         :needs_review, :purpose_missing,       nil ],
    [ :other_asset,     { ownership: "sole", purpose: "savings" },                                 :needs_review, :asset_kind_unknown,    nil ],
    [ :other_asset,     { ownership: "sole", metal: "gold", weight_grams: 10, karat: 21, purpose: "savings" },                    :zakatable, :held_for_savings,   :gold ],
    [ :other_asset,     { ownership: "sole", metal: "gold", weight_grams: 10, karat: 21, purpose: "trading" },                    :zakatable, :held_for_trading,   :gold ],
    [ :other_asset,     { ownership: "sole", metal: "gold", weight_grams: 10, karat: 21, purpose: "personal_use" },               :exempt,    :personal_jewellery, :jewellery_exemption ],
    [ :other_asset,     { ownership: "sole", metal: "silver", weight_grams: 500, purity_permille: 925, purpose: "savings" },       :zakatable, :held_for_savings,   :precious_metals ],
    [ :other_asset,     { ownership: "sole", metal: "silver", weight_grams: 500, purity_permille: 925, purpose: "trading" },       :zakatable, :held_for_trading,   :precious_metals ],
    [ :other_asset,     { ownership: "sole", metal: "silver", weight_grams: 500, purity_permille: 925, purpose: "personal_use" },  :exempt,    :personal_jewellery, :jewellery_exemption ],
    [ :other_asset,     { ownership: "shared", metal: "gold", weight_grams: 10, karat: 21, purpose: "savings" },                  :unsupported, :shared_ownership, nil ]
  ].freeze

  CASES.each do |fixture, details, status, reason, source|
    test "#{fixture} with #{details.inspect} is #{status} (#{reason})" do
      account = accounts(fixture)
      account.create_zakat_asset_profile!(details) if details && ZakatAssetProfile.supported?(account)

      result = @classifier.classify(account.reload)

      assert_equal [ status, reason, source ], [ result.status, result.reason, result.source ]
    end
  end

  test "an account owned by another member is unsupported even if marked sole" do
    account = accounts(:depository)
    account.create_zakat_asset_profile!(ownership: "sole")

    result = Zakat::AssetClassifier.new(user: users(:family_member)).classify(account)

    assert_equal [ :unsupported, :owned_by_someone_else ], [ result.status, result.reason ]
  end

  test "every source a classification cites is a documented rule" do
    sources = CASES.filter_map(&:last)

    assert sources.all? { |key| Zakat::Rules::SOURCES.key?(key) }
  end
end
