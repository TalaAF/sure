class ZakatPaymentsController < ApplicationController
  include ZakatGateable

  before_action :set_assessment

  def create
    attrs = payment_params
    if params[:kind] == "linked_expense" && attrs[:entry].nil?
      return redirect_to zakat_path, alert: t(".expense_not_found")
    end

    payment = @assessment.payments.build(attrs)

    if payment.save
      redirect_to zakat_path, notice: t(".success")
    else
      redirect_to zakat_path, alert: payment.errors.full_messages.to_sentence
    end
  end

  def destroy
    @assessment.payments.find(params[:id]).destroy!
    redirect_to zakat_path, notice: t(".success")
  end

  private
    def set_assessment
      @assessment = Current.user.zakat_assessments.find(params[:assessment_id])
    end

    # A linked expense takes its amount and date from the transaction; only
    # the user's own accessible accounts' entries can be linked.
    def payment_params
      if params[:kind] == "linked_expense"
        entry = Entry.where(account_id: Current.user.accessible_accounts.select(:id)).find_by(id: params.dig(:zakat_payment, :entry_id))
        { entry: entry, note: params.dig(:zakat_payment, :note) }
      else
        attrs = params.require(:zakat_payment).permit(:amount, :paid_on, :note)
        attrs.merge(currency: @assessment.currency)
      end
    end
end
