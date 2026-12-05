# Decides how one account takes part in a user's Zakat estimate. It reads the
# account type and the user's Zakat details only; it never computes amounts.
#
# Statuses:
# - zakatable:    counts toward the estimate under a documented rule
# - exempt:       documented as not subject to Zakat
# - deductible:   a liability the user chose to deduct (in full, or up to an
#                 amount)
# - not_deducted: a liability the user chose not to deduct
# - needs_review: the user's details are incomplete, or the ruling that would
#                 decide it is not documented yet (see docs/zakat.md)
# - unsupported:  outside the calculation scope, so Sure makes no judgement
#                 either way; it is not the same as exempt
#
# Only rules with a source in Zakat::Rules::SOURCES decide zakatable or exempt,
# apart from the user's own settings (including personal jewellery, and which
# debts to deduct).
class Zakat::AssetClassifier
  Classification = Data.define(:status, :reason, :source) do
    def initialize(status:, reason:, source: nil)
      super
    end
  end

  UNSUPPORTED_TYPES = %w[Investment Crypto Vehicle].freeze

  def initialize(user:)
    @user = user
  end

  def classify(account)
    return unsupported(:outside_scope) if UNSUPPORTED_TYPES.include?(account.accountable_type)
    return unsupported(:owned_by_someone_else) unless account.owned_by?(user)

    # The user's own accounts are assumed to be solely theirs unless marked
    # shared in Zakat details; the Zakat page discloses this assumption.
    profile = account.zakat_asset_profile
    return unsupported(:shared_ownership) if profile&.shared?

    case account.accountable_type
    when "Depository"
      zakatable(:cash, :cash_nisab)
    when *ZakatAssetProfile::LIABILITY_TYPES
      classify_liability(account, profile)
    when "Property"
      classify_property(profile)
    when "OtherAsset"
      classify_other_asset(profile)
    else
      unsupported(:outside_scope)
    end
  end

  private
    attr_reader :user

    # Fatawa vol. 6, pp. 66-67. A rental's income is not lost: it is assessed
    # through the cash balances it is kept in, so the property value is exempt.
    def classify_property(profile)
      case profile&.purpose
      when "personal_residence" then exempt(:personal_residence, :property)
      when "rental" then exempt(:rental_property_value, :property)
      when "resale" then zakatable(:trade_goods, :property)
      else needs_review(:purpose_missing)
      end
    end

    # Decision 2/95 deducts currently payable debts, but leaves the
    # installment period and interest open, so the user decides per liability.
    # Credit cards default to a full deduction (ZakatAssetProfile).
    def classify_liability(account, profile)
      choice = profile ? profile.effective_debt_deduction : ZakatAssetProfile.default_debt_deduction(account)

      case choice
      when "full" then deductible(:debt_full)
      when "amount" then deductible(:debt_amount)
      when "none" then Classification.new(status: :not_deducted, reason: :debt_not_deducted)
      else needs_review(:debt_choice_missing, source: :debt_deduction)
      end
    end

    # Gold and silver held for savings or trading are zakatable (Fatawa vol. 6,
    # p. 65; Israa 159, p. 65). Jewellery worn for permissible adornment,
    # within customary limits and not kept as savings, is exempt (Zakah
    # booklet, p. 40) unless the user chooses to include it. Other kinds of
    # asset are outside the calculation scope until a kind is chosen.
    #
    # A counted item is valued from its acquisition date at its pure weight,
    # so both must be known.
    def classify_other_asset(profile)
      return needs_review(:asset_kind_unknown) if profile&.metal.nil?

      result = case profile.purpose
      when "savings", "trading"
        zakatable(:"held_for_#{profile.purpose}", profile.gold? ? :gold : :precious_metals)
      when "personal_use"
        return exempt(:personal_jewellery, :jewellery_exemption) unless user.zakat_include_personal_jewellery?

        Classification.new(status: :zakatable, reason: :personal_jewellery_included)
      else
        return needs_review(:purpose_missing)
      end

      return needs_review(:metal_details_missing) if profile.acquired_on.nil? || profile.pure_grams.nil?

      result
    end

    def zakatable(reason, source)
      Classification.new(status: :zakatable, reason: reason, source: source)
    end

    def exempt(reason, source)
      Classification.new(status: :exempt, reason: reason, source: source)
    end

    def deductible(reason)
      Classification.new(status: :deductible, reason: reason, source: :debt_deduction)
    end

    def needs_review(reason, source: nil)
      Classification.new(status: :needs_review, reason: reason, source: source)
    end

    def unsupported(reason)
      Classification.new(status: :unsupported, reason: reason)
    end
end
