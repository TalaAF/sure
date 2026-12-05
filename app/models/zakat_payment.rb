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

  validates :amount, numericality: { greater_than: 0 }
  validates :paid_on, :currency, presence: true
  validates :entry_id, uniqueness: true, allow_nil: true
  validate :entry_is_own_expense, if: :entry

  def linked_expense?
    entry_id.present?
  end

  def amount_money
    Money.new(amount, currency)
  end

  private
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

    def entry_is_own_expense
      family = zakat_assessment&.user&.family
      unless entry.entryable_type == "Transaction" && entry.amount.positive? && entry.account.family_id == family&.id
        errors.add(:entry, :invalid)
      end
      errors.add(:entry, :no_exchange_rate) if amount.nil? && errors[:entry].empty?
    end
end
