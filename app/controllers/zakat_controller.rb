class ZakatController < ApplicationController
  before_action :require_preview_features!
  before_action :require_zakat_enabled!

  def show
    @breadcrumbs = [ [ t("breadcrumbs.home"), root_path ], [ t("breadcrumbs.zakat"), nil ] ]
  end

  private
    def require_zakat_enabled!
      return if Current.user.zakat_enabled?

      redirect_to settings_preferences_path, alert: t("zakat.not_enabled")
    end
end
