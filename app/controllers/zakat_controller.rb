class ZakatController < ApplicationController
  include ZakatGateable

  def show
    @breadcrumbs = [ [ t("breadcrumbs.home"), root_path ], [ t("breadcrumbs.zakat"), nil ] ]

    family = Current.family
    @metal_prices = ZakatAssetProfile::METALS.index_with do |metal|
      Zakat::MetalPrice.find(family: family, metal: metal, currency: family.currency)
    end
    @manual_prices = family.zakat_metal_prices.where(currency: family.currency).recent_first.limit(10)
    @new_metal_price = family.zakat_metal_prices.build(date: Date.current, currency: family.currency)
  end
end
