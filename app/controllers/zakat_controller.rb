class ZakatController < ApplicationController
  include ZakatGateable

  def show
    @breadcrumbs = [ [ t("breadcrumbs.home"), root_path ], [ t("breadcrumbs.zakat"), nil ] ]
    @overview = Zakat::Overview.new(user: Current.user)
  end

  # Saves the user's nisab basis (gold by default, silver as an alternative).
  def update
    basis = params[:nisab_basis].presence_in(Zakat::Rules::NISAB_BASES)

    if basis
      Current.user.with_locked_preferences { |prefs| prefs["zakat_nisab_basis"] = basis }
    end

    redirect_to zakat_path
  end
end
