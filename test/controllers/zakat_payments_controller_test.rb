require "test_helper"

class ZakatPaymentsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:family_admin)
    @user.update!(preferences: @user.preferences.merge("preview_features_enabled" => true, "zakat_enabled" => true))
    sign_in @user
    @assessment = @user.zakat_assessments.create!(hawl_start_date: Date.new(2025, 1, 1), hawl_end_date: Date.new(2025, 12, 21),
                                                  net_wealth: 20_000, nisab: 8_500, zakat_due: 500, currency: "USD")
  end

  test "records a payment-only record" do
    post zakat_assessment_payments_path(@assessment), params: { kind: "record_only", zakat_payment: { amount: "200", paid_on: "2025-12-25", note: "Mosque" } }

    assert_redirected_to zakat_path(tab: "history")
    payment = @assessment.payments.sole
    assert_equal [ BigDecimal(200), Date.new(2025, 12, 25), "Mosque", false ], [ payment.amount, payment.paid_on, payment.note, payment.linked_expense? ]
  end

  test "replaying the same payment form records only one payment" do
    params = { payment_id: SecureRandom.uuid, kind: "record_only", zakat_payment: { amount: "50.00", paid_on: Date.current } }

    assert_difference "ZakatPayment.count", 1 do
      2.times { post zakat_assessment_payments_path(@assessment), params: params }
    end
    assert_redirected_to zakat_path(tab: "history")
  end

  test "links an existing expense transaction" do
    entry = entries(:transaction)

    post zakat_assessment_payments_path(@assessment), params: { kind: "linked_expense", zakat_payment: { entry_id: entry.id } }

    assert_equal [ entry, entry.amount ], [ @assessment.payments.sole.entry, @assessment.payments.sole.amount ]
  end

  test "refuses an expense from an account the user cannot access" do
    other = families(:empty).accounts.create!(name: "Elsewhere", balance: 0, currency: "USD", accountable: Depository.new)
    entry = other.entries.create!(name: "Coffee", date: Date.current, amount: 10, currency: "USD", entryable: Transaction.new)

    assert_no_difference "ZakatPayment.count" do
      post zakat_assessment_payments_path(@assessment), params: { kind: "linked_expense", zakat_payment: { entry_id: entry.id } }
    end
    assert_equal I18n.t("zakat_payments.create.expense_not_found"), flash[:alert]
  end

  test "refuses an expense from an account shared with the user but owned by someone else" do
    shared = @user.family.accounts.create!(name: "Partner's", owner: users(:family_member), balance: 0, currency: "USD", accountable: Depository.new)
    shared.account_shares.create!(user: @user, permission: "full_control", include_in_finances: true)
    assert_includes @user.accessible_accounts, shared
    entry = shared.entries.create!(name: "Groceries", date: Date.current, amount: 10, currency: "USD", entryable: Transaction.new)

    assert_no_difference "ZakatPayment.count" do
      post zakat_assessment_payments_path(@assessment), params: { kind: "linked_expense", zakat_payment: { entry_id: entry.id } }
    end
    assert_equal I18n.t("zakat_payments.create.expense_not_found"), flash[:alert]
  end

  test "an invalid payment is reported, not saved" do
    assert_no_difference "ZakatPayment.count" do
      post zakat_assessment_payments_path(@assessment), params: { kind: "record_only", zakat_payment: { amount: "0", paid_on: "2025-12-25" } }
    end
    assert flash[:alert].present?
  end

  test "deletes a payment" do
    payment = @assessment.payments.create!(amount: 100, currency: "USD", paid_on: Date.current)

    delete zakat_assessment_payment_path(@assessment, payment)

    assert_redirected_to zakat_path(tab: "history")
    assert_not ZakatPayment.exists?(payment.id)
  end

  test "another user's assessment is not found" do
    member = users(:family_member)
    assessment = member.zakat_assessments.create!(hawl_start_date: Date.new(2025, 1, 1), hawl_end_date: Date.new(2025, 12, 21),
                                                  net_wealth: 1, nisab: 1, zakat_due: 1, currency: "USD")

    post zakat_assessment_payments_path(assessment), params: { kind: "record_only", zakat_payment: { amount: "1", paid_on: "2025-12-25" } }

    assert_response :not_found
    assert_empty assessment.payments
  end

  test "the page lists the assessment with its payments and their kind" do
    ensure_tailwind_build
    @assessment.payments.create!(amount: 100, currency: "USD", paid_on: Date.current)
    @assessment.payments.create!(entry: entries(:transaction))

    get zakat_path

    assert_response :success
    assert_select "##{ActionView::RecordIdentifier.dom_id(@assessment)}", text: /#{Regexp.escape(I18n.t("zakat.assessments.record_only"))}/
    assert_select "##{ActionView::RecordIdentifier.dom_id(@assessment)}", text: /#{I18n.t("zakat.assessments.statuses.partial")}/
  end
end
