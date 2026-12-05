# A user's Zakat details for one of their accounts: whether they own it alone,
# what it is held for, and for gold or silver its weight, purity and date of
# acquisition. The owner of an account in Sure is assumed to own it alone;
# marking it shared here takes it out of the estimate. A missing profile or a
# blank ownership leaves that assumption in place.
class ZakatAssetProfile < ApplicationRecord
  OWNERSHIPS = %w[sole shared].freeze
  METALS = %w[gold silver].freeze
  KARATS = [ 24, 22, 21, 18, 14, 9 ].freeze
  DEFAULT_KARAT = 21
  LIABILITY_TYPES = %w[CreditCard Loan OtherLiability].freeze
  # How much of a liability is deducted: the full balance, a fixed amount
  # (capped at the balance), or nothing.
  DEBT_DEDUCTIONS = %w[full amount none].freeze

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

  normalizes :ownership, :purpose, :metal, :debt_deduction, with: ->(value) { value.presence }

  validate :account_type_supported
  validates :ownership, inclusion: { in: OWNERSHIPS }, allow_nil: true
  validates :purpose, inclusion: { in: ->(profile) { profile.purposes } }, allow_nil: true
  validates :acquired_on, absence: true, unless: -> { purposes.any? }
  validates :acquired_on, comparison: { less_than_or_equal_to: -> { Date.current } }, allow_nil: true

  validates :metal, inclusion: { in: METALS }, allow_nil: true
  validates :metal, absence: true, unless: :metal_supported?
  validates :weight_grams, numericality: { greater_than: 0 }, if: :metal
  validates :weight_grams, absence: true, unless: :metal
  validates :karat, inclusion: { in: KARATS }, if: :gold?
  validates :karat, absence: true, unless: :gold?
  validates :purity_permille, numericality: { only_integer: true, in: 1..1000 }, if: :silver?
  validates :purity_permille, absence: true, unless: :silver?

  validates :debt_deduction, inclusion: { in: DEBT_DEDUCTIONS }, allow_nil: true, if: :liability?
  validates :debt_deduction, absence: true, unless: :liability?
  validates :debt_deduction_amount, numericality: { greater_than: 0 }, if: -> { debt_deduction == "amount" }
  validates :debt_deduction_amount, absence: true, unless: -> { debt_deduction == "amount" }

  def self.supported?(account)
    PURPOSES.key?(account.accountable_type)
  end

  def purposes
    PURPOSES.fetch(account&.accountable_type, [])
  end

  def metal_supported?
    account&.accountable_type == "OtherAsset"
  end

  def liability?
    LIABILITY_TYPES.include?(account&.accountable_type)
  end

  # The debt choice that applies: credit cards are short-term, so they are
  # deducted in full unless the user chooses otherwise. Other liabilities
  # have none until the user chooses.
  def self.default_debt_deduction(account)
    "full" if account&.accountable_type == "CreditCard"
  end

  def effective_debt_deduction
    debt_deduction || self.class.default_debt_deduction(account)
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

  def shared?
    ownership == "shared"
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
