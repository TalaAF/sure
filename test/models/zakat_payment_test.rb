require "test_helper"

class ZakatPaymentTest < ActiveSupport::TestCase
  setup do
    @user = users(:family_admin)
    @assessment = @user.zakat_assessments.create!(hawl_start_date: Date.new(2025, 1, 1), hawl_end_date: Date.new(2025, 12, 21),
                                                  net_wealth: 20_000, nisab: 8_500, zakat_due: 500, currency: "USD")
    @expense = entries(:transaction)
  end

  test "a payment record needs a positive amount and a date" do
    assert @assessment.payments.build(amount: 100, currency: "USD", paid_on: Date.current).valid?
    assert_not @assessment.payments.build(amount: 0, currency: "USD", paid_on: Date.current).valid?
    assert_not @assessment.payments.build(amount: 100, currency: "USD").valid?
  end

  test "a linked expense takes its amount and date from the transaction" do
    payment = @assessment.payments.create!(entry: @expense)

    assert payment.linked_expense?
    assert_equal [ @expense.amount, @expense.date, "USD" ], [ payment.amount, payment.paid_on, payment.currency ]
  end

  test "an expense can be linked only once" do
    @assessment.payments.create!(entry: @expense)

    assert_not @assessment.payments.build(entry: @expense).valid?
  end

  test "only the family's own expense transactions can be linked" do
    income = accounts(:depository).entries.create!(name: "Salary", date: Date.current, amount: -10, currency: "USD", entryable: Transaction.new)
    valuation = entries(:valuation)
    other_family = families(:empty).accounts.create!(name: "Elsewhere", balance: 0, currency: "USD", accountable: Depository.new)
    foreign = other_family.entries.create!(name: "Coffee", date: Date.current, amount: 10, currency: "USD", entryable: Transaction.new)

    [ income, valuation, foreign ].each do |entry|
      payment = @assessment.payments.build(entry: entry)
      assert_not payment.valid?, entry.name
      assert payment.errors.of_kind?(:entry, :invalid)
    end
  end

  test "a linked expense in another currency needs a stored exchange rate" do
    @expense.update!(currency: "EUR")

    payment = @assessment.payments.build(entry: @expense)
    assert_not payment.valid?
    assert payment.errors.of_kind?(:entry, :no_exchange_rate)

    ExchangeRate.create!(from_currency: "EUR", to_currency: "USD", date: @expense.date - 1, rate: 1.1)
    payment = @assessment.payments.build(entry: @expense)
    assert payment.valid?
    assert_equal @expense.amount * BigDecimal("1.1"), payment.amount
  end
end
