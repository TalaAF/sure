class ImportZakatMetalPricesJob < ApplicationJob
  queue_as :scheduled

  def perform
    Zakat::MetalPriceImporter.new.import
  end
end
