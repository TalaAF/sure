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

  test "a cold start fetches recent prices and one bounded backfill window" do
    assert @earliest > @yesterday - 30
    expect_prices("XAU", (@yesterday - 4)..@yesterday, [ price(@yesterday, "XAU", "4000") ])
    expect_prices("XAG", (@yesterday - 4)..@yesterday, [ price(@yesterday, "XAG", "50") ])
    older_metal = %w[XAU XAG].rotate(@yesterday.jd % 2).first
    expect_prices(older_metal, @earliest..(@earliest + 4), [ price(@earliest, older_metal, "20") ])

    importer.import

    assert_equal BigDecimal("4000"), rate("XAU", @yesterday)
    assert_equal BigDecimal("50"), rate("XAG", @yesterday)
    assert_equal BigDecimal("20"), rate(older_metal, @earliest)
  end

  test "imports Sure's USD rate into each non-USD Zakat currency for the same window" do
    ExchangeRate.expects(:import_provider_rates).with(from: "USD", to: "ILS", start_date: @earliest, end_date: @yesterday)
    @provider.stubs(:fetch_daily_prices).returns(success([]))

    importer.import
  end

  test "a normal daily update fetches only the missing metal and preserves older prices" do
    old = ExchangeRate.create!(from_currency: "XAU", to_currency: "USD", date: @earliest - 100, rate: 3000)
    store_prices(@earliest..@yesterday)
    ExchangeRate.find_by!(from_currency: "XAU", to_currency: "USD", date: @yesterday).destroy!
    expect_prices("XAU", @yesterday..@yesterday, [ price(@yesterday, "XAU", "4000") ])

    importer.import

    assert ExchangeRate.exists?(old.id)
    assert_equal BigDecimal("4000"), rate("XAU", @yesterday)
    assert_equal BigDecimal("1"), rate("XAG", @yesterday)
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

  test "logs one failed metal request and keeps the successful metal" do
    store_prices(@earliest..(@yesterday - 1))
    @provider.expects(:fetch_daily_prices).with(start_date: @yesterday, end_date: @yesterday, metals: [ "XAU" ])
      .returns(Provider::Response.new(success?: false, data: nil, error: Provider::MetalpriceApi::Error.new("error 412")))
    expect_prices("XAG", @yesterday..@yesterday, [ price(@yesterday, "XAG", "40") ])

    assert_difference -> { DebugLogEntry.where(category: "zakat_metal_prices").count }, 1 do
      assert_difference -> { ExchangeRate.count }, 1 do
        importer.import
      end
    end
  end

  test "requests an interior missing day even when both metals have newer prices" do
    missing = @yesterday - 3
    store_prices((@earliest..@yesterday).to_a - [ missing ])
    expect_prices("XAU", missing..missing, [ price(missing, "XAU", "4000") ])
    expect_prices("XAG", missing..missing, [ price(missing, "XAG", "40") ])

    importer.import

    assert_equal BigDecimal("4000"), rate("XAU", missing)
    assert_equal BigDecimal("40"), rate("XAG", missing)
  end

  test "a recent gap and yesterday share one request without overwriting stored prices" do
    missing = @yesterday - 4
    store_prices((@earliest..@yesterday).to_a - [ missing, @yesterday ])
    %w[XAU XAG].each do |code|
      expect_prices(code, missing..@yesterday, [ price(missing, code, "20"), price(missing + 1, code, "20") ])
    end

    importer.import

    assert_equal BigDecimal("20"), rate("XAU", missing)
    assert_equal BigDecimal("1"), rate("XAU", missing + 1)
  end

  private
    def expect_prices(code, dates, prices)
      @provider.expects(:fetch_daily_prices).with(start_date: dates.begin, end_date: dates.end, metals: [ code ])
        .returns(success(prices))
    end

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
