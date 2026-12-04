# Decides how one account takes part in a user's Zakat estimate. It reads the
# account type and the user's Zakat details only; it never computes amounts.
#
# Statuses:
# - zakatable:    counts toward the estimate under a documented rule
# - exempt:       documented as not subject to Zakat
# - needs_review: the user's details are incomplete, or the ruling that would
#                 decide it is not documented yet (see docs/zakat.md)
# - unsupported:  outside the MVP, so Sure makes no judgement either way
#
# Only rules with a source in Zakat::Rules::SOURCES decide zakatable or exempt.
class Zakat::AssetClassifier
  Classification = Data.define(:status, :reason, :source) do
    def initialize(status:, reason:, source: nil)
      super
    end
  end

  UNSUPPORTED_TYPES = %w[Investment Crypto Vehicle].freeze
  LIABILITY_TYPES = %w[CreditCard Loan OtherLiability].freeze

  def initialize(user:)
    @user = user
  end

  def classify(account)
    return unsupported(:outside_mvp) if UNSUPPORTED_TYPES.include?(account.accountable_type)
    return unsupported(:owned_by_someone_else) unless account.owned_by?(user)

    profile = account.zakat_asset_profile
    return unsupported(:shared_ownership) if profile&.ownership == "shared"
    return needs_review(:ownership_unconfirmed) unless profile&.ownership == "sole"

    case account.accountable_type
    when "Depository"
      zakatable(:cash, :cash_nisab)
    when *LIABILITY_TYPES
      # Decision 2/95 governs deductions; its installment period and interest
      # treatment are still pending, so liabilities wait for Task 7.
      needs_review(:debt_rules_pending, source: :debt_deduction)
    when "Property"
      classify_property(profile)
    when "OtherAsset"
      classify_other_asset(profile)
    else
      unsupported(:outside_mvp)
    end
  end

  private
    attr_reader :user

    # Fatawa vol. 6, pp. 66-67. A rental's income is not lost: it is assessed
    # through the cash balances it is kept in, so the property value is exempt.
    def classify_property(profile)
      case profile.purpose
      when "personal_residence" then exempt(:personal_residence, :property)
      when "rental" then exempt(:rental_property_value, :property)
      when "resale" then zakatable(:trade_goods, :property)
      else needs_review(:purpose_missing)
      end
    end

    # Gold and silver held for savings or trading are zakatable (Fatawa vol. 6,
    # p. 65; Israa 159, p. 65). Jewellery worn for permissible adornment,
    # within customary limits and not kept as savings, is exempt (Zakah
    # booklet, p. 40). Other kinds of asset have no supported treatment.
    def classify_other_asset(profile)
      return needs_review(:asset_kind_unknown) if profile.metal.nil?

      case profile.purpose
      when "savings", "trading"
        zakatable(:"held_for_#{profile.purpose}", profile.gold? ? :gold : :precious_metals)
      when "personal_use" then exempt(:personal_jewellery, :jewellery_exemption)
      else needs_review(:purpose_missing)
      end
    end

    def zakatable(reason, source)
      Classification.new(status: :zakatable, reason: reason, source: source)
    end

    def exempt(reason, source)
      Classification.new(status: :exempt, reason: reason, source: source)
    end

    def needs_review(reason, source: nil)
      Classification.new(status: :needs_review, reason: reason, source: source)
    end

    def unsupported(reason)
      Classification.new(status: :unsupported, reason: reason)
    end
end
