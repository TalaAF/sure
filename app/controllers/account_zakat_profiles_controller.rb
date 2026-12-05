class AccountZakatProfilesController < ApplicationController
  include ZakatGateable, StreamExtensions

  before_action :set_account
  before_action :set_profile

  def show
  end

  def update
    if @profile.update(profile_params)
      frame_redirect_to return_path, notice: t(".success")
    else
      render :show, status: :unprocessable_entity
    end
  end

  private
    # Back to the Zakat tab the form was opened from, otherwise the account.
    def return_path
      tab = params[:zakat_tab].presence_in(ZakatController::TABS)
      tab ? zakat_path(tab: tab) : account_path(@account)
    end

    # Only the account's owner declares its Zakat details, and only for the
    # account types that take part in the estimate.
    def set_account
      @account = Current.user.accessible_accounts.find(params[:account_id])

      unless @account.owned_by?(Current.user) && ZakatAssetProfile.supported?(@account)
        redirect_to account_path(@account), alert: t("account_zakat_profiles.not_allowed")
      end
    end

    def set_profile
      @profile = @account.zakat_asset_profile || @account.build_zakat_asset_profile
    end

    def profile_params
      attrs = params.require(:zakat_asset_profile).permit(
        :ownership, :purpose, :metal, :weight_grams, :karat, :purity_permille, :acquired_on,
        :debt_deduction, :debt_deduction_amount
      )
      attrs[:debt_deduction_amount] = nil if attrs.key?(:debt_deduction) && attrs[:debt_deduction] != "amount"
      clear_fields_for_other_metals(attrs)
    end

    # The form hides and stops submitting the fields of the metals that aren't
    # selected, so values saved under a previous metal would otherwise linger
    # and fail validation. Clear them when the metal is submitted.
    def clear_fields_for_other_metals(attrs)
      return attrs unless attrs.key?(:metal)

      metal = attrs[:metal].presence
      attrs[:weight_grams] = nil if metal.nil?
      attrs[:karat] = nil unless metal == "gold"
      attrs[:purity_permille] = nil unless metal == "silver"
      attrs
    end
end
