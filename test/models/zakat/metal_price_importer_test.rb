require "test_helper"

class Zakat::MetalPriceImporterTest < ActiveSupport::TestCase
  setup do
    @yesterday = Date.new(2026, 11, 9)
    @earliest = @yesterday - (Zakat::MetalPriceImporter::BACKFILL_DAYS - 1)
    @provider = mock("metalprice_api")
    @user = users(:family_admin)
    @user.update!(preferences: @user.preferences.merge("preview_features_enabled" => true, "zakat_enabled" => true))
    @user.family.update!(currency: "ILS")
    ExchangeRate.stubs(:import_provider_rates)
  end

  test "the first run backfills only the free plan's window and stores USD prices per troy ounce" do
    assert @earliest > @yesterday - 30
    @provider.expects(:fetch_daily_prices).with(start_date: @earliest, end_date: @yesterday)
      .returns(success([ price(@yesterday, "XAU", "4000"), price(@yesterday, "XAG", "50") ]))

    importer.import

    assert_equal BigDecimal("4000"), rate("XAU", @yesterday)
    assert_equal BigDecimal("50"), rate("XAG", @yesterday)
  end

  test "imports Sure's USD rate into each non-USD Zakat currency for the same window" do
    ExchangeRate.expects(:import_provider_rates).with(from: "USD", to: "ILS", start_date: @earliest, end_date: @yesterday)
    @provider.stubs(:fetch_daily_prices).returns(success([]))

    importer.import
  end

  test "later runs fetch only the days after the latest stored price and keep older prices" do
    old = ExchangeRate.create!(from_currency: "XAU", to_currency: "USD", date: @earliest - 100, rate: 3000)
    store_prices(@earliest..(@yesterday - 2))
    @provider.expects(:fetch_daily_prices).with(start_date: @yesterday - 1, end_date: @yesterday)
      .returns(success([ price(@yesterday, "XAU", "4000") ]))

    importer.import

    assert ExchangeRate.exists?(old.id)
    assert_equal BigDecimal("4000"), rate("XAU", @yesterday)
  end

  test "after a long outage it fetches no further back than the free plan allows" do
    %w[XAU XAG].each { |code| ExchangeRate.create!(from_currency: code, to_currency: "USD", date: @yesterday - 90, rate: 1) }
    @provider.expects(:fetch_daily_prices).with(start_date: @earliest, end_date: @yesterday).returns(success([]))

    importer.import
  end

  test "makes no price request when prices are up to date" do
    store_prices(@earliest..@yesterday)
    @provider.expects(:fetch_daily_prices).never

    importer.import
  end

  test "does nothing when no user has Zakat enabled, or without an API key" do
    @user.update!(preferences: @user.preferences.merge("zakat_enabled" => false))
    @provider.expects(:fetch_daily_prices).never
    ExchangeRate.expects(:import_provider_rates).never
    importer.import

    @user.update!(preferences: @user.preferences.merge("zakat_enabled" => true))
    Zakat::MetalPriceImporter.new(provider: nil, end_date: @yesterday).import
  end

  test "logs a failed import and stores no prices" do
    @provider.stubs(:fetch_daily_prices)
      .returns(Provider::Response.new(success?: false, data: nil, error: Provider::MetalpriceApi::Error.new("error 412")))

    assert_difference -> { DebugLogEntry.where(category: "zakat_metal_prices").count }, 1 do
      assert_no_difference -> { ExchangeRate.count } do
        importer.import
      end
    end
  end

  test "requests an interior missing day even when both metals have newer prices" do
    missing = @yesterday - 3
    store_prices((@earliest..@yesterday).to_a - [ missing ])
    @provider.expects(:fetch_daily_prices).with(start_date: missing, end_date: @yesterday)
      .returns(success([ price(missing, "XAU", "4000"), price(missing, "XAG", "40") ]))

    importer.import

    assert_equal BigDecimal("4000"), rate("XAU", missing)
    assert_equal BigDecimal("40"), rate("XAG", missing)
  end

  private
    def store_prices(dates)
      dates.each do |date|
        %w[XAU XAG].each { |code| ExchangeRate.create!(from_currency: code, to_currency: "USD", date: date, rate: 1) }
      end
    end

    def importer
      Zakat::MetalPriceImporter.new(provider: @provider, end_date: @yesterday)
    end

    def price(date, metal, amount)
      Provider::MetalpriceApi::Price.new(date: date, metal: metal, per_troy_ounce: BigDecimal(amount))
    end

    def success(data)
      Provider::Response.new(success?: true, data: data, error: nil)
    end

    def rate(metal, date)
      ExchangeRate.find_by!(from_currency: metal, to_currency: "USD", date: date).rate
    end
end
