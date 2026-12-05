# A Zakat payment against a recorded assessment. Two kinds:
# - a linked expense: an expense transaction already in Sure. Its amount and
#   date are copied from the transaction, converted at Sure's stored rate. The
#   money left the account, so the account balance already reflects it.
# - a payment record only: an amount and date the user enters. It changes no
#   account balance.
# Payments only reduce what remains due on the assessment. They are never
# deducted from zakatable wealth, so nothing is deducted twice.
class ZakatPayment < ApplicationRecord
  belongs_to :zakat_assessment
  belongs_to :entry, optional: true

  before_validation :copy_from_entry, if: :entry
  before_validation :round_amount

  validates :amount, numericality: { greater_than: 0 }
  validates :paid_on, :currency, presence: true
  validates :entry_id, uniqueness: true, allow_nil: true
  validate :entry_is_own_expense, if: :entry

  def self.eligible_expenses(user)
    Entry.where(account_id: user.accessible_accounts.where(owner: user).where.not(status: "pending_deletion").select(:id))
      .where(entryable_type: "Transaction", excluded: false, date: ..Date.current).where("entries.amount > 0")
      .where(entryable_id: Transaction.excluding_pending.where(transfer_id: nil).where.not(kind: Transaction::TRANSFER_KINDS).select(:id))
  end

  def visible_linked_entry(user)
    entry if entry&.account&.owned_by?(user) && entry.account.family_id == user.family_id
  end

  def linked_expense?
    entry_id.present?
  end

  def amount_money
    Money.new(amount, currency).for_display
  end

  private
    def round_amount
      self.amount = amount_money.amount if amount && currency.present?
    end

    def copy_from_entry
      self.paid_on = entry.date
      self.currency = zakat_assessment&.currency
      self.amount = converted_entry_amount
    end

    # Nil when Sure has no stored rate on or before the expense's date.
    def converted_entry_amount
      return entry.amount if entry.currency == currency

      rate = ExchangeRate.where(from_currency: entry.currency, to_currency: currency, date: ..entry.date)
        .where("rate > 0").order(date: :desc).first&.rate
      entry.amount * rate if rate
    end

    # Only an expense in an account the assessment's user owns.
    def entry_is_own_expense
      user = zakat_assessment&.user
      unless user && self.class.eligible_expenses(user).exists?(entry.id)
        errors.add(:entry, :invalid)
      end
      errors.add(:entry, :no_exchange_rate) if amount.nil? && errors[:entry].empty?
    end
end
