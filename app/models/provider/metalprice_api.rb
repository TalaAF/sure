# MetalpriceAPI (https://metalpriceapi.com/documentation): daily gold and
# silver prices in USD. Each date's price is the market midpoint stamped
# 23:59:59 GMT, available from 00:05 GMT the next day.
#
# The free plan serves history for the last 30 days only (error 209) and one
# currency per timeframe request (error 412), so gold and silver are fetched
# separately, in USD; conversion to other currencies uses Sure's own exchange
# rates.
class Provider::MetalpriceApi < Provider
  extend SslConfigurable

  Error = Class.new(Provider::Error)

  BASE_URL = "https://api.metalpriceapi.com/v1"
  METALS = %w[XAU XAG].freeze
  FREE_TIMEFRAME_DAYS = 5

  # One metal's USD price per troy ounce on `date`.
  Price = Data.define(:date, :metal, :per_troy_ounce)

  def initialize(api_key, timeout: 20)
    @api_key = api_key
    @timeout = timeout
  end

  # Price[] for every day in the range the API has, one request per metal.
  def fetch_daily_prices(start_date:, end_date:, metals: METALS)
    with_provider_response do
      unless (end_date - start_date).between?(0, FREE_TIMEFRAME_DAYS - 1)
        raise Error, "MetalpriceAPI timeframe must span at most #{FREE_TIMEFRAME_DAYS} days"
      end

      metals.flat_map do |metal|
        body = get_json("/timeframe", start_date: start_date, end_date: end_date, base: "USD", currencies: metal)
        raise Error, "Unexpected MetalpriceAPI response" unless body["rates"].is_a?(Hash)

        body["rates"].filter_map do |date, rates|
          usd = usd_per_ounce(rates, metal)
          Price.new(date: Date.parse(date), metal: metal, per_troy_ounce: usd) if usd
        end
      end
    rescue Date::Error => e
      raise Error, "Invalid date in MetalpriceAPI response: #{e.message}"
    end
  end

  private
    attr_reader :api_key

    # "USDXAU" is USD per ounce; "XAU" is ounces per USD.
    def usd_per_ounce(rates, metal)
      direct = decimal(rates["USD#{metal}"])
      return direct if direct

      per_usd = decimal(rates[metal])
      (BigDecimal(1) / per_usd).round(10) if per_usd
    end

    def decimal(value)
      number = BigDecimal(value.to_s) if value.is_a?(Numeric)
      number if number&.positive?
    end

    def get_json(path, params)
      response = client.get("#{BASE_URL}#{path}") do |req|
        params.each { |key, value| req.params[key.to_s] = value.to_s }
      end
      body = JSON.parse(response.body.to_s)
      return body if response.success? && body.is_a?(Hash) && body["success"] == true

      code, message = error_details(body)
      raise Error, "MetalpriceAPI #{params[:currencies]} request failed (HTTP #{response.status}, error #{code || "unknown"}): #{message}"
    rescue JSON::ParserError
      raise Error, "Invalid MetalpriceAPI response (HTTP #{response&.status})"
    rescue Faraday::Error => e
      raise Error.new("MetalpriceAPI could not be reached: #{e.class.name.demodulize}", failure_code: :unreachable)
    end

    # The API's error code and message, from either error shape it uses
    # ({statusCode, message} or {code, info}). When neither is there, the
    # names of the body's top-level fields, never their values. The message
    # is shortened, and the key is removed should the API echo it.
    def error_details(body)
      return [ nil, "unexpected response body" ] unless body.is_a?(Hash)

      error = body["error"]
      code, message = case error
      when Hash then [ error["statusCode"] || error["code"], error["message"] || error["info"] || error["type"] ]
      when String then [ nil, error ]
      else [ nil, body["message"] ]
      end
      message = "response fields: #{body.keys.join(", ")}" if message.blank?

      [ code, redact(message.to_s).truncate(300) ]
    end

    def redact(text)
      api_key.present? ? text.gsub(api_key, "[FILTERED]") : text
    end

    # The key goes in a header, so it never appears in a logged URL.
    def client
      @client ||= Faraday.new(url: BASE_URL, ssl: self.class.faraday_ssl_options) do |faraday|
        faraday.options.open_timeout = 5
        faraday.options.timeout = @timeout
        faraday.headers["Accept"] = "application/json"
        faraday.headers["X-API-KEY"] = api_key
      end
    end
end
