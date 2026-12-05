require "test_helper"

class ZakatAssessmentTest < ActiveSupport::TestCase
  setup do
    @user = users(:family_admin)
    @assessment = @user.zakat_assessments.create!(hawl_start_date: Date.new(2025, 1, 1), hawl_end_date: Date.new(2025, 12, 21),
                                                  net_wealth: 20_000, nisab: 8_500, zakat_due: 500, currency: "USD")
  end

  test "tracks paid and remaining amounts across partial and full payments" do
    assert_equal [ :unpaid, Money.new(500, "USD") ], [ @assessment.status, @assessment.remaining ]

    pay(200)
    assert_equal [ :partial, Money.new(200, "USD"), Money.new(300, "USD") ], [ @assessment.status, @assessment.paid, @assessment.remaining ]

    pay(400)
    assert_equal [ :paid, Money.new(0, "USD") ], [ @assessment.status, @assessment.remaining ]
  end

  test "records a completed hawl from the calculation, once per completion date" do
    hawl = Zakat::Calculation::Hawl.new(start_date: Date.new(2026, 1, 1), end_date: Date.new(2026, 12, 21),
                                        total: Money.new(10_000, "USD"), nisab: Money.new(8_500, "USD"), price: nil,
                                        may_have_started_earlier: false, start_confirmed: false, unverified_days: 0, first_unverified_on: nil)

    assessment = ZakatAssessment.record!(user: @user, hawl: hawl)

    assert_equal [ BigDecimal(10_000), BigDecimal(8_500), BigDecimal(250), "USD" ],
                 [ assessment.net_wealth, assessment.nisab, assessment.zakat_due, assessment.currency ]
    assert_raises(ActiveRecord::RecordInvalid) { ZakatAssessment.record!(user: @user, hawl: hawl) }
  end

  test "a hawl overlapping one already recorded cannot be recorded; the next consecutive hawl can" do
    overlapping = @user.zakat_assessments.build(hawl_start_date: Date.new(2025, 1, 10), hawl_end_date: Date.new(2025, 12, 30),
                                                net_wealth: 20_000, nisab: 8_500, zakat_due: 500, currency: "USD")
    assert_not overlapping.valid?
    assert overlapping.errors.of_kind?(:base, :overlapping_hawl)

    following = @user.zakat_assessments.build(hawl_start_date: Date.new(2025, 12, 21), hawl_end_date: Date.new(2026, 12, 10),
                                              net_wealth: 20_000, nisab: 8_500, zakat_due: 500, currency: "USD")
    assert following.valid?
  end

  test "a recorded obligation stays listed when the records no longer give that hawl" do
    overview = Zakat::Overview.new(user: @user)

    assert_empty overview.calculation.completed_hawls
    assert_equal [ @assessment ], overview.assessments
    assert_nil overview.hawl_for(@assessment)
  end

  private
    def pay(amount)
      @assessment.payments.create!(amount: amount, currency: "USD", paid_on: Date.new(2025, 12, 25))
      @assessment.reload
    end
end
