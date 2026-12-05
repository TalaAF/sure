# A gold or silver item added from the Zakat page: one Other asset account
# plus its Zakat details, created together. The account balance is today's
# estimated market value (pure weight × the latest dated price, in the family
# currency), so the user never enters a balance. Without a price the item is
# not created: a value is never invented or taken as zero.
class Zakat::MetalAsset
  include ActiveModel::Model
  include ActiveModel::Attributes

  PURPOSES = %w[savings personal_use].freeze

  attribute :metal, :string, default: "gold"
  attribute :name, :string
  attribute :weight_grams, :decimal
  attribute :karat, :integer, default: ZakatAssetProfile::DEFAULT_KARAT
  attribute :purity_permille, :integer
  attribute :acquired_on, :date, default: -> { Date.current }
  attribute :purpose, :string, default: "savings"

  attr_reader :user, :account

  validates :name, presence: true
  validates :purpose, inclusion: { in: PURPOSES }
  validates :acquired_on, presence: true
  validate :profile_must_be_valid
  validate :price_must_be_available

  def initialize(user:, **attributes)
    @user = user
    super(**attributes)
  end

  def currency
    user.family.currency
  end

  # The details as the Zakat profile stores them; only the selected metal's
  # purity is kept.
  def profile_attributes
    { ownership: "sole", purpose: purpose, metal: metal, weight_grams: weight_grams, acquired_on: acquired_on,
      karat: (karat if metal == "gold"), purity_permille: (purity_permille if metal == "silver") }
  end

  def pure_grams
    profile.pure_grams
  end

  # The latest dated price for the metal: a local price or the market price.
  def price
    return unless metal.in?(ZakatAssetProfile::METALS)

    @price ||= Zakat::MetalPrice.find(family: user.family, metal: metal, currency: currency)
  end

  def estimated_value
    price.value_of(pure_grams) if price && pure_grams&.positive?
  end

  def save
    return false if invalid?

    Account.transaction do
      @account = user.family.accounts.create_and_sync(
        { name: name, balance: estimated_value.amount, currency: currency, owner: user,
          accountable_type: "OtherAsset", accountable_attributes: {} },
        opening_balance_date: (acquired_on if acquired_on > Entry.min_supported_date)
      )
      @account.lock_saved_attributes!
      @account.create_zakat_asset_profile!(profile_attributes)
    end
    true
  rescue ActiveRecord::RecordInvalid => e
    errors.add(:base, e.record.errors.full_messages.to_sentence.presence || e.message)
    false
  end

  private
    def profile
      ZakatAssetProfile.new(account: Account.new(accountable: OtherAsset.new), **profile_attributes)
    end

    def profile_must_be_valid
      candidate = profile
      return if candidate.valid?

      candidate.errors.each { |error| errors.add(error.attribute, error.message) unless error.attribute == :account }
    end

    def price_must_be_available
      errors.add(:base, :price_missing, message: I18n.t("zakat_metal_assets.errors.price_missing", metal: I18n.t("zakat_metal_assets.new.metals.#{metal}"))) if metal.in?(ZakatAssetProfile::METALS) && price.nil?
    end
end
