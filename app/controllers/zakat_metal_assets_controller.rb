# The Zakat page's own form for adding a gold or silver item. Other assets
# that aren't metal keep using the generic Other asset form.
class ZakatMetalAssetsController < ApplicationController
  include ZakatGateable, StreamExtensions

  # Also re-rendered as the details change, to refresh the estimate.
  def new
    @metal_asset = Zakat::MetalAsset.new(user: Current.user, **metal_asset_params)
  end

  def create
    @metal_asset = Zakat::MetalAsset.new(user: Current.user, **metal_asset_params)

    if @metal_asset.save
      frame_redirect_to zakat_path(tab: "assets"), notice: t(".success")
    else
      render :new, status: :unprocessable_entity
    end
  end

  private
    def metal_asset_params
      params.fetch(:zakat_metal_asset, {})
            .permit(:metal, :name, :weight_grams, :karat, :purity_permille, :acquired_on, :purpose)
            .to_h.symbolize_keys
    end
end
