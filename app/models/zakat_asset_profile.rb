# A user's Zakat details for one of their accounts: whether they own it alone,
# what it is held for, and for gold or silver its weight, purity and date of
# acquisition. Sure never infers ownership from `accounts.owner_id`; an account
# counts toward Zakat only once its owner confirms sole ownership here.
class ZakatAssetProfile < ApplicationRecord
  OWNERSHIPS = %w[sole shared].freeze
  METALS = %w[gold silver].freeze

  # Account types that take part in the Zakat estimate, with the purposes each
  # can be held for. Investments, crypto and vehicles are outside the MVP.
  PURPOSES = {
    "Depository" => [],
    "CreditCard" => [],
    "Loan" => [],
    "OtherLiability" => [],
    "Property" => %w[personal_residence rental resale],
    "OtherAsset" => %w[personal_use savings trading]
  }.freeze

  belongs_to :account

  normalizes :ownership, :purpose, :metal, with: ->(value) { value.presence }

  validate :account_type_supported
  validates :ownership, inclusion: { in: OWNERSHIPS }, allow_nil: true
  validates :purpose, inclusion: { in: ->(profile) { profile.purposes } }, allow_nil: true
  validates :acquired_on, absence: true, unless: -> { purposes.any? }
  validates :acquired_on, comparison: { less_than_or_equal_to: -> { Date.current } }, allow_nil: true

  validates :metal, inclusion: { in: METALS }, allow_nil: true
  validates :metal, absence: true, unless: :metal_supported?
  validates :weight_grams, numericality: { greater_than: 0 }, if: :metal
  validates :weight_grams, absence: true, unless: :metal
  validates :karat, numericality: { only_integer: true, in: 1..24 }, if: :gold?
  validates :karat, absence: true, unless: :gold?
  validates :purity_permille, numericality: { only_integer: true, in: 1..1000 }, if: :silver?
  validates :purity_permille, absence: true, unless: :silver?

  def self.supported?(account)
    PURPOSES.key?(account.accountable_type)
  end

  def purposes
    PURPOSES.fetch(account&.accountable_type, [])
  end

  def metal_supported?
    account&.accountable_type == "OtherAsset"
  end

  # Grams of pure metal: 24K gold equivalent, or fine silver. Nil when the
  # details are incomplete.
  def pure_grams
    return if weight_grams.nil?

    if gold? && karat
      weight_grams * karat / BigDecimal(24)
    elsif silver? && purity_permille
      weight_grams * purity_permille / BigDecimal(1000)
    end
  end

  def gold?
    metal == "gold"
  end

  def silver?
    metal == "silver"
  end

  private
    def account_type_supported
      errors.add(:account, :unsupported) unless account && self.class.supported?(account)
    end
end
