class ZakatController < ApplicationController
  include ZakatGateable

  def show
    @breadcrumbs = [ [ t("breadcrumbs.home"), root_path ], [ t("breadcrumbs.zakat"), nil ] ]
    @overview = Zakat::Overview.new(user: Current.user)
  end

  # Saves the user's Zakat settings: the nisab basis, whether personal-use
  # jewellery is included, and a confirmed hawl start date (blank clears it).
  def update
    if params.key?(:hawl_start_confirmed_on) && !valid_confirmed_start?
      return redirect_to zakat_path, alert: t(".invalid_start_date")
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

    def valid_confirmed_start?
      params[:hawl_start_confirmed_on].blank? || (confirmed_start.present? && confirmed_start <= Date.current)
    end
end
