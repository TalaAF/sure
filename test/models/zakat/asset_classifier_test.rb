require "test_helper"

class Zakat::AssetClassifierTest < ActiveSupport::TestCase
  setup do
    @owner = users(:family_admin)
    @classifier = Zakat::AssetClassifier.new(user: @owner)
  end

  ACQUIRED = Date.new(2024, 1, 1)

  # [account fixture, Zakat details, expected status, expected reason, expected source]
  CASES = [
    [ :investment,      { ownership: nil },                                                        :unsupported,  :outside_scope,         nil ],
    [ :crypto,          { ownership: nil },                                                        :unsupported,  :outside_scope,         nil ],
    [ :vehicle,         { ownership: nil },                                                        :unsupported,  :outside_scope,         nil ],
    [ :depository,      nil,                                                                       :zakatable,    :cash,                  :cash_nisab ],
    [ :depository,      { ownership: nil },                                                        :zakatable,    :cash,                  :cash_nisab ],
    [ :depository,      { ownership: "shared" },                                                   :unsupported,  :shared_ownership,      nil ],
    [ :depository,      { ownership: "sole" },                                                     :zakatable,    :cash,                  :cash_nisab ],
    [ :credit_card,     nil,                                                                       :deductible,   :debt_full,             :debt_deduction ],
    [ :credit_card,     { ownership: "sole" },                                                     :deductible,   :debt_full,             :debt_deduction ],
    [ :credit_card,     { debt_deduction: "none" },                                                :not_deducted, :debt_not_deducted,     nil ],
    [ :loan,            { ownership: "sole" },                                                     :needs_review, :debt_choice_missing,   :debt_deduction ],
    [ :loan,            { debt_deduction: "full" },                                                :deductible,   :debt_full,             :debt_deduction ],
    [ :loan,            { debt_deduction: "amount", debt_deduction_amount: 1_000 },                :deductible,   :debt_amount,           :debt_deduction ],
    [ :other_liability, { ownership: "sole" },                                                     :needs_review, :debt_choice_missing,   :debt_deduction ],
    [ :other_liability, { debt_deduction: "none" },                                                :not_deducted, :debt_not_deducted,     nil ],
    [ :loan,            { ownership: "shared" },                                                   :unsupported,  :shared_ownership,      nil ],
    [ :property,        nil,                                                                       :needs_review, :purpose_missing,       nil ],
    [ :other_asset,     nil,                                                                       :needs_review, :asset_kind_unknown,    nil ],
    [ :other_asset,     { metal: "gold", weight_grams: 10, karat: 21, purpose: "savings", acquired_on: ACQUIRED },        :zakatable,    :held_for_savings,      :gold ],
    [ :property,        { ownership: "sole" },                                                     :needs_review, :purpose_missing,       nil ],
    [ :property,        { ownership: "sole", purpose: "personal_residence" },                      :exempt,       :personal_residence,    :property ],
    [ :property,        { ownership: "sole", purpose: "rental" },                                  :exempt,       :rental_property_value, :property ],
    [ :property,        { ownership: "sole", purpose: "resale" },                                  :zakatable,    :trade_goods,           :property ],
    [ :other_asset,     { ownership: "sole" },                                                     :needs_review, :asset_kind_unknown,    nil ],
    [ :other_asset,     { ownership: "sole", metal: "gold", weight_grams: 10, karat: 21 },         :needs_review, :purpose_missing,       nil ],
    [ :other_asset,     { ownership: "sole", purpose: "savings" },                                 :needs_review, :asset_kind_unknown,    nil ],
    [ :other_asset,     { ownership: "sole", metal: "gold", weight_grams: 10, karat: 21, purpose: "savings", acquired_on: ACQUIRED },                    :zakatable, :held_for_savings,   :gold ],
    [ :other_asset,     { ownership: "sole", metal: "gold", weight_grams: 10, karat: 21, purpose: "trading", acquired_on: ACQUIRED },                    :zakatable, :held_for_trading,   :gold ],
    [ :other_asset,     { ownership: "sole", metal: "gold", weight_grams: 10, karat: 21, purpose: "personal_use" },               :exempt,    :personal_jewellery, :jewellery_exemption ],
    [ :other_asset,     { ownership: "sole", metal: "silver", weight_grams: 500, purity_permille: 925, purpose: "savings", acquired_on: ACQUIRED },       :zakatable, :held_for_savings,   :precious_metals ],
    [ :other_asset,     { ownership: "sole", metal: "silver", weight_grams: 500, purity_permille: 925, purpose: "trading", acquired_on: ACQUIRED },       :zakatable, :held_for_trading,   :precious_metals ],
    [ :other_asset,     { ownership: "sole", metal: "silver", weight_grams: 500, purity_permille: 925, purpose: "personal_use" },  :exempt,    :personal_jewellery, :jewellery_exemption ],
    [ :other_asset,     { ownership: "shared", metal: "gold", weight_grams: 10, karat: 21, purpose: "savings", acquired_on: ACQUIRED },                  :unsupported, :shared_ownership, nil ]
  ].freeze

  CASES.each do |fixture, details, status, reason, source|
    test "#{fixture} with #{details.inspect} is #{status} (#{reason})" do
      account = accounts(fixture)
      account.create_zakat_asset_profile!(details) if details && ZakatAssetProfile.supported?(account)

      result = @classifier.classify(account.reload)

      assert_equal [ status, reason, source ], [ result.status, result.reason, result.source ]
    end
  end

  test "a counted metal needs its acquisition date and complete purity" do
    account = accounts(:other_asset)
    account.create_zakat_asset_profile!(metal: "gold", weight_grams: 10, karat: 21, purpose: "savings")

    result = @classifier.classify(account.reload)

    assert_equal [ :needs_review, :metal_details_missing ], [ result.status, result.reason ]
  end

  test "personal jewellery is always exempt, even with a leftover include preference" do
    account = accounts(:other_asset)
    account.create_zakat_asset_profile!(metal: "gold", weight_grams: 10, karat: 21, purpose: "personal_use", acquired_on: ACQUIRED)
    @owner.update!(preferences: @owner.preferences.merge("zakat_include_personal_jewellery" => true))

    result = Zakat::AssetClassifier.new(user: @owner).classify(account.reload)

    assert_equal [ :exempt, :personal_jewellery ], [ result.status, result.reason ]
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
