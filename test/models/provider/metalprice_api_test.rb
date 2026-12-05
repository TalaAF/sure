require "test_helper"

class Provider::MetalpriceApiTest < ActiveSupport::TestCase
  setup do
    @provider = Provider::MetalpriceApi.new("test-key")
    @start = Date.new(2026, 11, 1)
    @end = Date.new(2026, 11, 2)
  end

  test "fetches gold and silver in separate one-currency USD requests" do
    gold = stub_timeframe("XAU", {
      "2026-11-01" => { "XAU" => 0.00025, "USDXAU" => 4000 },
      "2026-11-02" => { "XAU" => 0.0002 } # only ounces per USD: inverted
    })
    silver = stub_timeframe("XAG", { "2026-11-01" => { "XAG" => 0.02, "USDXAG" => 50 }, "2026-11-02" => {} })

    response = @provider.fetch_daily_prices(start_date: @start, end_date: @end)

    assert response.success?
    assert_requested gold
    assert_requested silver
    prices = response.data.map { |p| [ p.date.day, p.metal, p.per_troy_ounce ] }
    assert_equal [ [ 1, "XAU", BigDecimal("4000") ], [ 2, "XAU", BigDecimal("5000") ], [ 1, "XAG", BigDecimal("50") ] ], prices
  end

  test "rejects a six-day timeframe before making any request" do
    response = @provider.fetch_daily_prices(start_date: @start, end_date: @start + 5)

    assert_not response.success?
    assert_match(/at most 5 days/, response.error.message)
    assert_not_requested :get, %r{api.metalpriceapi.com/v1/timeframe}
  end

  test "reads the API's statusCode and message, and never puts the key in the URL" do
    stub_request(:get, %r{api.metalpriceapi.com/v1/timeframe})
      .to_return(status: 200, body: { success: false, error: { statusCode: 209, message: "History older than 30 days requires a paid plan" } }.to_json)

    response = @provider.fetch_daily_prices(start_date: @start, end_date: @end)

    assert_not response.success?
    assert_match(/error 209\): History older than 30 days/, response.error.message)
    assert_not_requested :get, /test-key/
  end

  test "reads the other error shape, and names the body's fields without values or the key when there is no message" do
    stub_request(:get, %r{api.metalpriceapi.com/v1/timeframe})
      .to_return({ status: 200, body: { success: false, error: { code: 101, info: "Invalid key test-key" } }.to_json },
                 { status: 200, body: { success: false, detail: "test-key" }.to_json })

    first = @provider.fetch_daily_prices(start_date: @start, end_date: @end).error.message
    assert_match(/XAU request failed \(HTTP 200, error 101\): Invalid key \[FILTERED\]/, first)

    second = @provider.fetch_daily_prices(start_date: @start, end_date: @end).error.message
    assert_match(/error unknown\): response fields: success, detail/, second)
    assert_no_match(/test-key/, first + second)
  end

  test "reports an unreachable API" do
    stub_request(:get, %r{api.metalpriceapi.com/v1/timeframe}).to_timeout

    response = @provider.fetch_daily_prices(start_date: @start, end_date: @end)

    assert_not response.success?
    assert_kind_of Provider::MetalpriceApi::Error, response.error
  end

  private
    def stub_timeframe(metal, rates)
      stub_request(:get, "https://api.metalpriceapi.com/v1/timeframe")
        .with(query: { start_date: "2026-11-01", end_date: "2026-11-02", base: "USD", currencies: metal },
              headers: { "X-API-KEY" => "test-key" })
        .to_return(status: 200, body: { success: true, base: "USD", rates: rates }.to_json)
    end
end
