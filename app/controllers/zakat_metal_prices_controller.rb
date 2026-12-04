class ZakatMetalPricesController < ApplicationController
  include ZakatGateable

  # Prices are always entered in the family currency, the currency the
  # estimate is shown in.
  def create
    price = Current.family.zakat_metal_prices.build(price_params.merge(currency: Current.family.currency))

    if price.save
      redirect_to zakat_path, notice: t(".success")
    else
      redirect_to zakat_path, alert: price.errors.full_messages.to_sentence
    end
  end

  def destroy
    Current.family.zakat_metal_prices.find(params[:id]).destroy!
    redirect_to zakat_path, notice: t(".success")
  end

  private
    def price_params
      params.require(:zakat_metal_price).permit(:metal, :date, :price_per_gram)
    end
end
