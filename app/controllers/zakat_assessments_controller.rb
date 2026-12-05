# Records a completed hawl's estimated Zakat as an obligation, after the user
# has reviewed it. Property valuations, and continuity on days without data,
# must be confirmed explicitly when they apply.
class ZakatAssessmentsController < ApplicationController
  include ZakatGateable

  def create
    overview = Zakat::Overview.new(user: Current.user)
    hawl = overview.calculation.completed_hawls.find { |h| h.end_date.iso8601 == params[:hawl_end_date].to_s }

    if hawl.nil? || !hawl.assessable?
      return redirect_to zakat_path, alert: t(".not_assessable")
    end

    missing = overview.required_confirmations(hawl).reject { |key| confirmed?(key) }
    if missing.any?
      return redirect_to zakat_path, alert: t(".#{missing.first}")
    end

    ZakatAssessment.record!(user: Current.user, hawl: hawl)
    redirect_to zakat_path, notice: t(".success")
  rescue ActiveRecord::RecordInvalid, ActiveRecord::RecordNotUnique
    redirect_to zakat_path, alert: t(".already_recorded")
  end

  private
    def confirmed?(key)
      ActiveModel::Type::Boolean.new.cast(params[key]) == true
    end
end
