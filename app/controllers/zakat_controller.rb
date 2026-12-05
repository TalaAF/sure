class ZakatController < ApplicationController
  include ZakatGateable

  def show
    @breadcrumbs = [ [ t("breadcrumbs.home"), root_path ], [ t("breadcrumbs.zakat"), nil ] ]
    @overview = Zakat::Overview.new(user: Current.user)
    @overview.remember_completed_hawls
  end

  # Saves the user's Zakat settings: the nisab basis, whether personal-use
  # jewellery is included, and a confirmed hawl start date (blank clears it).
  def update
    if params.key?(:hawl_start_confirmed_on) && (error = confirmed_start_error)
      return redirect_to zakat_path, alert: error
    end

    Current.user.with_locked_preferences do |prefs|
      if (basis = params[:nisab_basis].presence_in(Zakat::Rules::NISAB_BASES))
        prefs["zakat_nisab_basis"] = basis
      end

      if params.key?(:include_personal_jewellery)
        prefs["zakat_include_personal_jewellery"] = ActiveModel::Type::Boolean.new.cast(params[:include_personal_jewellery])
      end

      if params.key?(:hawl_start_confirmed_on)
        prefs["zakat_hawl_start_confirmed_on"] = confirmed_start&.iso8601
      end
    end

    redirect_to zakat_path
  end

  private
    def confirmed_start
      return if params[:hawl_start_confirmed_on].blank?

      Date.iso8601(params[:hawl_start_confirmed_on].to_s)
    rescue Date::Error
      nil
    end

    # Nil when the date can be saved: blank (which clears it), or a date the
    # running hawl can start on (Zakat::Calculation#confirmable_start_range).
    def confirmed_start_error
      return if params[:hawl_start_confirmed_on].blank?
      return t(".invalid_start_date") if confirmed_start.nil? || confirmed_start > Date.current

      calculation = Zakat::Overview.new(user: Current.user).calculation
      range = calculation.confirmable_start_range
      return t(".no_start_to_confirm") if range.nil?

      unless calculation.confirmable_start?(confirmed_start)
        t(".start_out_of_range", from: helpers.format_date(range.first), to: helpers.format_date(range.last))
      end
    end
end
