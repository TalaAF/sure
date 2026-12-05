# Estimates Zakat on a user's net zakatable wealth, calculated on read from the
# daily balances Sure already keeps, so any change to past transactions is
# reflected the next time it is read. Nothing is stored.
#
# Net zakatable wealth on a day is:
#   zakatable cash and resale property (their balances, converted at that
#   day's stored rate; a property's balance is its latest valuation)
# + zakatable gold and silver (pure weight × that day's price, from the
#   item's acquisition date)
# - debts the user chose to deduct (the balance, or a fixed amount capped at
#   the balance)
# An account stops counting on the day it was disabled (closed or sold).
#
# Rules (docs/zakat.md):
# - The nisab on each day is 85 g of 24K gold (or the 595 g silver benchmark,
#   if chosen) at that day's assessment price (Zakat::MetalPrice).
# - The nisab must be held on every day of the hawl. A day with complete data
#   below it resets the hawl; a new hawl starts on the next day it is back.
# - A hawl lasts one Umm al-Qura year. On its completion date the estimate is
#   2.5% of the net held that day, and the next hawl starts that day.
#
# A day Sure cannot value (no metal price, or a balance with no exchange
# rate) is a gap. A gap is not a drop below the nisab: a running hawl carries
# on, marked as unverified for those days, and nothing is counted as zero.
# A gap never starts a hawl, and a hawl whose completion day is a gap has no
# amount. Missing prices are never filled in.
class Zakat::Calculation
  LOOKBACK_YEARS = 2

  Hawl = Data.define(:start_date, :end_date, :total, :nisab, :price, :may_have_started_earlier,
                     :start_confirmed, :unverified_days, :first_unverified_on) do
    # Nil when the completion day itself could not be valued.
    def zakat
      total && total * Zakat::Rules::RATE
    end

    def assessable?
      !total.nil?
    end

    def continuity_unverified?
      unverified_days.positive?
    end
  end

  # An unfinished hawl: `end_date` is when it is expected to complete, and
  # `total` is today's net (nil when today could not be valued).
  Current = Data.define(:start_date, :end_date, :total, :nisab, :price, :may_have_started_earlier,
                        :start_confirmed, :unverified_days, :first_unverified_on, :as_of) do
    def zakat
      total && total * Zakat::Rules::RATE
    end

    def elapsed_days
      (as_of - start_date).to_i
    end

    def remaining_days
      [ (end_date - as_of).to_i, 0 ].max
    end

    def continuity_unverified?
      unverified_days.positive?
    end
  end

  # A day that could not be valued, and why.
  Gap = Data.define(:date, :reason)

  attr_reader :user, :accounts, :debts, :metals, :as_of

  # accounts: zakatable cash and resale property accounts
  # debts:    liability accounts the user chose to deduct
  # metals:   zakatable gold and silver (OtherAsset accounts with a profile)
  def initialize(user:, accounts:, debts: [], metals: [], as_of: Date.current)
    @user = user
    @accounts = accounts
    @debts = debts
    @metals = metals
    @as_of = as_of
  end

  def currency
    user.family.currency
  end

  def start_date
    Zakat::HijriCalendar.add_years(as_of, -LOOKBACK_YEARS)
  end

  def nisab_basis
    user.zakat_nisab_basis
  end

  def nisab_grams
    nisab_basis == "gold" ? Zakat::Rules::CASH_NISAB_GOLD_GRAMS : Zakat::Rules::SILVER_NISAB_GRAMS
  end

  def completed_hawls
    result[:completed]
  end

  def current_hawl
    result[:current]
  end

  # The most recent day that could not be valued.
  def gap
    result[:gap]
  end

  # Today itself cannot be valued.
  def today_unknown?
    gap&.date == as_of
  end

  def latest_hawl
    completed_hawls.last
  end

  # The price series for a metal over the lookback window, shared with
  # Zakat::Breakdown so both value a day the same way.
  def prices(metal)
    @prices ||= {}
    @prices[metal] ||= PriceSeries.new(user.family, metal, currency, start_date, as_of)
  end

  # Whether a metal item is held on a date: from its acquisition date until
  # the day its account was disabled.
  def self.held_on?(account, date)
    acquired_on = account.zakat_asset_profile&.acquired_on
    acquired_on.present? && date >= acquired_on && counted_on?(account, date)
  end

  # Whether an account still counts on a date: a disabled (closed or sold)
  # account counts only before the day it was disabled.
  def self.counted_on?(account, date)
    !(account.disabled? && account.disabled_at && date >= account.disabled_at.to_date)
  end

  # Each account's value on one day, valued exactly as the daily scan values
  # it: { account_id => [counted amount in the account currency, rate into
  # the family currency or nil] }. Accounts that no longer count that day
  # (disabled) or have no balance yet are absent.
  def account_values_on(list, date, debt:)
    return {} if list.empty?

    sql = "SELECT t.id, t.amount, t.rate FROM (SELECT CAST(:date AS date) AS day) d JOIN LATERAL (#{self.class.account_values_sql(debt:)}) t ON true"
    rows = ActiveRecord::Base.connection.select_rows(ActiveRecord::Base.sanitize_sql_array(
      [ sql, { date:, currency:, account_ids: list.map(&:id) } ]
    ))
    rows.to_h { |id, amount, rate| [ id, [ BigDecimal(amount.to_s), rate && BigDecimal(rate.to_s) ] ] }
  end

  # Per account on day d.day: the latest balance on or before it, converted
  # at that day's stored rate (as Sure's own totals are); a balance with no
  # rate has a null rate and is reported, never counted at 1. Negative
  # balances count as zero, and a debt deducted up to a fixed amount counts
  # at most that amount. A disabled account no longer counts from the day it
  # was disabled.
  def self.account_values_sql(debt:)
    rate = ExchangeRate.rate_sql(from: "b.currency", to: ":currency", on: "d.day")
    amount = "GREATEST(b.end_balance, 0)"
    if debt
      amount = "CASE WHEN zp.debt_deduction = 'amount' THEN LEAST(#{amount}, zp.debt_deduction_amount) ELSE #{amount} END"
    end

    <<~SQL.squish
      SELECT a.id, #{amount} AS amount, #{rate} AS rate
      FROM accounts a
      LEFT JOIN zakat_asset_profiles zp ON zp.account_id = a.id
      JOIN LATERAL (
        SELECT balances.end_balance, balances.currency FROM balances
        WHERE balances.account_id = a.id AND balances.currency = a.currency AND balances.date <= d.day
        ORDER BY balances.date DESC LIMIT 1
      ) b ON true
      WHERE a.id IN (:account_ids)
        AND NOT (a.status = 'disabled' AND a.disabled_at IS NOT NULL AND d.day >= CAST(a.disabled_at AS date))
    SQL
  end

  private
    def result
      @result ||= scan
    end

    def scan
      completed = []
      hawl = nil
      known_since = nil
      gap = nil
      net = nil

      days.each do |date, day_net, reason|
        net = day_net
        price = prices(nisab_basis).on(date)
        reason ||= :price if price.nil? && day_net.positive?

        if reason
          gap = Gap.new(date, reason)
          known_since = nil
          next unless hawl

          hawl[:unverified] += 1
          hawl[:first_unverified] ||= date
          if date == hawl[:end_date]
            completed << build_hawl(hawl, nil, nil, nil)
            hawl = new_hawl(date)
            hawl[:unverified] = 1
            hawl[:first_unverified] = date
          end
          next
        end

        known_since ||= date
        nisab = price&.value_of(nisab_grams)
        if nisab.nil? || day_net < nisab.amount
          hawl = nil
          next
        end

        hawl ||= start_hawl(date, known_since)
        next unless date == hawl[:end_date]

        completed << build_hawl(hawl, money(day_net), nisab, price)
        hawl = new_hawl(date)
      end

      current = if hawl
        price = prices(nisab_basis).on(as_of)
        Current.new(start_date: hawl[:start_date], end_date: hawl[:end_date],
                    total: (money(net) unless today_gap?(gap)), nisab: price&.value_of(nisab_grams), price: price,
                    may_have_started_earlier: hawl[:may_have_started_earlier], start_confirmed: hawl[:start_confirmed],
                    unverified_days: hawl[:unverified], first_unverified_on: hawl[:first_unverified], as_of: as_of)
      end

      { completed:, current:, gap: }
    end

    def today_gap?(gap)
      gap&.date == as_of
    end

    # A hawl starting on the first day with data may have started earlier.
    # The user's confirmed start date replaces it when it is before that day
    # and less than a Hijri year before it, so the hawl still completes on a
    # day Sure can value.
    def start_hawl(date, known_since)
      return new_hawl(date) unless date == known_since

      confirmed = user.zakat_hawl_start_confirmed_on
      if confirmed && confirmed < date && Zakat::HijriCalendar.add_years(confirmed, 1) > date
        new_hawl(confirmed, start_confirmed: true)
      else
        new_hawl(date, may_have_started_earlier: true)
      end
    end

    def new_hawl(start, may_have_started_earlier: false, start_confirmed: false)
      { start_date: start, end_date: Zakat::HijriCalendar.add_years(start, 1), unverified: 0, first_unverified: nil,
        may_have_started_earlier:, start_confirmed: }
    end

    def build_hawl(hawl, total, nisab, price)
      Hawl.new(start_date: hawl[:start_date], end_date: hawl[:end_date], total:, nisab:, price:,
               may_have_started_earlier: hawl[:may_have_started_earlier], start_confirmed: hawl[:start_confirmed],
               unverified_days: hawl[:unverified], first_unverified_on: hawl[:first_unverified])
    end

    def money(amount)
      Money.new(amount, currency)
    end

    # [date, net zakatable wealth, gap reason or nil] for each day.
    def days
      assets = daily_sums(accounts, debt: false)
      liabilities = daily_sums(debts, debt: true)

      (start_date..as_of).map do |date|
        asset_total, missing_assets = assets.fetch(date, [ BigDecimal(0), 0 ])
        debt_total, missing_debts = liabilities.fetch(date, [ BigDecimal(0), 0 ])
        metal_total, missing_price = metal_value(date)

        reason = if (missing_assets + missing_debts).positive? then :exchange_rate
        elsif missing_price then :price
        end

        [ date, asset_total + metal_total - debt_total, reason ]
      end
    end

    # The value of the metals held on a date, and whether a held metal had no
    # price that day.
    def metal_value(date)
      metals.reduce([ BigDecimal(0), false ]) do |(total, missing), account|
        next [ total, missing ] unless self.class.held_on?(account, date)

        price = prices(account.zakat_asset_profile.metal).on(date)
        next [ total, true ] if price.nil?

        [ total + price.value_of(account.zakat_asset_profile.pure_grams).amount, missing ]
      end
    end

    # { date => [total in the family currency, accounts with no exchange rate] }.
    def daily_sums(list, debt:)
      return {} if list.empty?

      sql = <<~SQL.squish
        SELECT d.day, COALESCE(SUM(t.amount * t.rate), 0) AS total,
               COUNT(*) FILTER (WHERE t.amount > 0 AND t.rate IS NULL) AS missing_rates
        FROM (SELECT CAST(g AS date) AS day FROM generate_series(CAST(:start_date AS date), CAST(:end_date AS date), interval '1 day') g) d
        LEFT JOIN LATERAL (#{self.class.account_values_sql(debt:)}) t ON true
        GROUP BY d.day
      SQL

      rows = ActiveRecord::Base.connection.select_rows(ActiveRecord::Base.sanitize_sql_array(
        [ sql, { start_date:, end_date: as_of, currency:, account_ids: list.map(&:id) } ]
      ))
      rows.to_h { |day, total, missing| [ day.to_date, [ BigDecimal(total.to_s), missing.to_i ] ] }
    end

    # Each day's assessment price for one metal, as
    # Zakat::MetalPrice.for_assessment gives it, from three queries: local
    # prices by exact date, USD market prices, and USD exchange rates.
    class PriceSeries
      def initialize(family, metal, currency, start_date, end_date)
        @metal, @currency = metal, currency
        @manual = family.zakat_metal_prices.where(metal:, currency:, date: start_date..end_date).index_by(&:date)
        @market = rows(Zakat::MetalPrice::CURRENCY_CODES.fetch(metal), "USD", start_date, end_date)
        @usd_rates = currency == "USD" ? [] : rows("USD", currency, start_date, end_date)
      end

      def on(date)
        if (manual = @manual[date])
          return Zakat::MetalPrice.new(metal: @metal, per_gram: Money.new(manual.price_per_gram, @currency), date:, source: :manual)
        end

        row = latest(@market, date)
        return if row.nil? || (date - row.date) > Zakat::MetalPrice::STALE_AFTER_DAYS

        usd_rate = @currency == "USD" ? BigDecimal(1) : latest(@usd_rates, row.date)&.rate
        Zakat::MetalPrice.market(@metal, @currency, row, usd_rate)
      end

      private
        # Rows in the window, plus the last one before it.
        def rows(from, to, start_date, end_date)
          scope = ExchangeRate.where(from_currency: from, to_currency: to).where("rate > 0")
          (scope.where(date: start_date..end_date).to_a + [ scope.where(date: ...start_date).order(date: :desc).first ])
            .compact.sort_by(&:date)
        end

        def latest(rows, date)
          rows.reverse_each.find { |row| row.date <= date }
        end
    end
end
