# Zakat pages need preview features and the user's own Zakat opt-in.
module ZakatGateable
  extend ActiveSupport::Concern

  included do
    before_action :require_preview_features!
    before_action :require_zakat_enabled!
  end

  private
    def require_zakat_enabled!
      return if Current.user.zakat_enabled?

      redirect_to settings_preferences_path, alert: t("zakat.not_enabled")
    end
end
