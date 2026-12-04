class ZakatController < ApplicationController
  include ZakatGateable

  def show
    @breadcrumbs = [ [ t("breadcrumbs.home"), root_path ], [ t("breadcrumbs.zakat"), nil ] ]
  end
end
