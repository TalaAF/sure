# Records a completed hawl's estimated Zakat as an obligation, after the user
# has reviewed it. Property valuations, and continuity on days without data,
# must be confirmed explicitly when they apply. A hawl that overlaps one
# already recorded is refused, so no months are counted twice.
class ZakatAssessmentsController < ApplicationController
  include ZakatGateable

  def create
    overview = Zakat::Overview.new(user: Current.user)
    finish = Date.iso8601(params[:hawl_end_date].to_s)
    if Current.user.zakat_assessments.exists?(hawl_end_date: finish)
      return redirect_to zakat_path(tab: "history"), alert: t(".already_recorded")
    end

    hawl = overview.unrecorded_hawls.find do |candidate|
      candidate.end_date == finish &&
        (params[:hawl_start_date].blank? || candidate.start_date.iso8601 == params[:hawl_start_date])
    end

    if hawl.nil? || !hawl.assessable?
      return redirect_to zakat_path(tab: "history"), alert: t(".not_assessable")
    end

    if params.key?(:reviewed_amount) &&
        (params[:reviewed_amount] != hawl.zakat.amount.to_s("F") || params[:reviewed_currency] != hawl.zakat.currency.iso_code)
      return redirect_to zakat_path(tab: "history"), alert: t(".amount_changed")
    end

    if (recorded = overview.overlapping_assessment(hawl))
      return redirect_to zakat_path(tab: "history"), alert: t(".overlaps", date: helpers.format_date(recorded.hawl_end_date))
    end

    missing = overview.required_confirmations(hawl).reject { |key| confirmed?(key) }
    if missing.any?
      return redirect_to zakat_path(tab: "history"), alert: t(".#{missing.first}")
    end

    ZakatAssessment.record!(user: Current.user, hawl: hawl)
    redirect_to zakat_path(tab: "history"), notice: t(".success")
  rescue Date::Error
    redirect_to zakat_path(tab: "history"), alert: t(".not_assessable")
  rescue ActiveRecord::RecordInvalid, ActiveRecord::RecordNotUnique
    redirect_to zakat_path(tab: "history"), alert: t(".already_recorded")
  end

  private
    def confirmed?(key)
      ActiveModel::Type::Boolean.new.cast(params[key]) == true
    end
end
