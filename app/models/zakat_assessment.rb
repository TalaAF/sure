# A completed hawl the user reviewed and recorded: the Zakat estimated as due
# on its completion date, frozen at that moment. Later recalculations, or a
# new hawl, never change or remove it; the estimate is recalculated on read,
# but the recorded obligation is not. Payments against it are tracked here,
# separately from the hawl, and never feed back into the wealth calculation.
class ZakatAssessment < ApplicationRecord
  belongs_to :user
  has_many :payments, -> { order(paid_on: :desc, created_at: :desc) }, class_name: "ZakatPayment", dependent: :destroy

  validates :hawl_start_date, :hawl_end_date, :currency, presence: true
  validates :net_wealth, :nisab, :zakat_due, numericality: { greater_than_or_equal_to: 0 }
  validates :hawl_end_date, uniqueness: { scope: :user_id }
  validate :end_after_start
  validate :no_overlap, on: :create

  scope :recent_first, -> { order(hawl_end_date: :desc) }

  # Records a completed hawl from Zakat::Calculation.
  def self.record!(user:, hawl:)
    user.with_lock do
      user.zakat_assessments.create!(
        hawl_start_date: hawl.start_date, hawl_end_date: hawl.end_date,
        net_wealth: hawl.total.amount, nisab: hawl.nisab.amount, zakat_due: hawl.zakat.for_display.amount,
        currency: hawl.total.currency.iso_code
      )
    end
  end

  def zakat_due_money
    Money.new(zakat_due, currency).for_display
  end

  def paid
    Money.new(payments.sum { |payment| payment.amount_money.amount }, currency)
  end

  def remaining
    Money.new([ zakat_due_money.amount - paid.amount, 0 ].max, currency)
  end

  # Whether this hawl shares any day with the period start...end. Consecutive
  # hawls share only the day one ends and the next starts, which is not an
  # overlap.
  def overlaps?(start_date, end_date)
    start_date < hawl_end_date && end_date > hawl_start_date
  end

  def status
    amount_paid = paid.amount
    if amount_paid >= zakat_due_money.amount then :paid
    elsif amount_paid.zero? then :unpaid
    else :partial
    end
  end

  private
    def end_after_start
      errors.add(:hawl_end_date, :invalid) if hawl_start_date && hawl_end_date && hawl_end_date <= hawl_start_date
    end

    def no_overlap
      return unless user && hawl_start_date && hawl_end_date

      overlapping = user.zakat_assessments.where.not(id: id)
        .where("hawl_start_date < ? AND hawl_end_date > ?", hawl_end_date, hawl_start_date)
      errors.add(:base, :overlapping_hawl) if overlapping.exists?
    end
end
