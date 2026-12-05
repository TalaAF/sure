class ZakatPaymentsController < ApplicationController
  include ZakatGateable

  before_action :set_assessment

  def create
    payment_id = params[:payment_id].to_s.presence
    if payment_id && !payment_id.match?(/\A[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}\z/)
      return redirect_to payment_return_path, status: :see_other, alert: t(".invalid_payment")
    end
    if payment_id && @assessment.payments.exists?(payment_id)
      return redirect_to payment_return_path, status: :see_other, notice: t(".success")
    end

    attrs = payment_params
    if linked_expense? && attrs[:entry].nil?
      return redirect_to payment_return_path, status: :see_other, alert: t(".expense_not_found")
    end

    payment = @assessment.payments.build(attrs)
    payment.id = payment_id if payment_id

    if payment.save || (payment_id && @assessment.payments.exists?(payment_id))
      redirect_to payment_return_path, status: :see_other, notice: t(".success")
    else
      redirect_to payment_return_path, status: :see_other, alert: payment.errors.full_messages.to_sentence
    end
  rescue ActiveRecord::RecordNotUnique
    if payment_id && @assessment.payments.exists?(payment_id)
      redirect_to payment_return_path, status: :see_other, notice: t(".success")
    else
      redirect_to payment_return_path, status: :see_other, alert: t(".already_linked")
    end
  end

  def destroy
    @assessment.payments.find(params[:id]).destroy!
    redirect_to zakat_path(tab: "history"), notice: t(".success")
  end

  private
    def set_assessment
      @assessment = Current.user.zakat_assessments.find(params[:assessment_id])
    end

    def transaction_entry_id
      request.path_parameters[:entry_id]
    end

    def linked_expense?
      transaction_entry_id.present? || params[:kind] == "linked_expense"
    end

    def payment_return_path
      transaction_entry_id ? transaction_path(transaction_entry_id) : zakat_path(tab: "history")
    end

    # A linked expense takes its amount and date from the transaction; only
    # entries in accounts the user owns can be linked, as the page offers.
    def payment_params
      if linked_expense?
        entry = ZakatPayment.eligible_expenses(Current.user).find_by(id: transaction_entry_id || params.dig(:zakat_payment, :entry_id))
        { entry: entry, note: params.dig(:zakat_payment, :note) }
      else
        attrs = params.require(:zakat_payment).permit(:amount, :paid_on, :note)
        attrs.merge(currency: @assessment.currency)
      end
    end
end
