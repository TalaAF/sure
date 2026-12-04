# What the Zakat page shows before the calculation runs: the user's own
# accounts grouped by Zakat category with their classification, the metal
# prices, and the nisab threshold for the chosen basis. It computes no Zakat.
class Zakat::Overview
  GROUPS = %i[cash gold silver property debts other].freeze
  KARATS = [ 24, 22, 21, 18, 14 ].freeze

  Row = Data.define(:account, :classification)
  Nisab = Data.define(:basis, :grams, :price) do
    def value
      price&.value_of(grams)
    end
  end

  attr_reader :user, :as_of

  def initialize(user:, as_of: Date.current)
    @user = user
    @as_of = as_of
  end

  def currency
    user.family.currency
  end

  def metal_prices
    @metal_prices ||= ZakatAssetProfile::METALS.index_with do |metal|
      Zakat::MetalPrice.find(family: user.family, metal: metal, currency: currency, date: as_of)
    end
  end

  def nisab
    basis = user.zakat_nisab_basis
    grams = basis == "gold" ? Zakat::Rules::CASH_NISAB_GOLD_GRAMS : Zakat::Rules::SILVER_NISAB_GRAMS
    Nisab.new(basis: basis, grams: grams, price: metal_prices[basis])
  end

  # Price per gram of gold at each common karat, derived from the pure price.
  def karat_prices
    gold = metal_prices["gold"]
    return {} unless gold

    KARATS.index_with { |karat| gold.per_gram * karat / BigDecimal(24) }
  end

  # The user's own visible accounts, grouped and classified. Accounts shared
  # with the user but owned by someone else are not theirs to pay Zakat on.
  def account_groups
    @account_groups ||= begin
      classifier = Zakat::AssetClassifier.new(user: user)
      rows = user.accessible_accounts.visible.where(owner: user)
        .includes(:zakat_asset_profile, :accountable).alphabetically
        .map { |account| Row.new(account: account, classification: classifier.classify(account)) }
      groups = rows.group_by { |row| group_for(row.account) }
      GROUPS.index_with { |group| groups.fetch(group, []) }
    end
  end

  def needs_review_count
    account_groups.values.flatten.count { |row| row.classification.status == :needs_review }
  end

  private
    def group_for(account)
      case account.accountable_type
      when "Depository" then :cash
      when "Property" then :property
      when "CreditCard", "Loan", "OtherLiability" then :debts
      when "OtherAsset"
        account.zakat_asset_profile&.metal&.to_sym || :other
      else :other
      end
    end
end
