# Estimates Zakat on a user's net zakatable wealth, calculated on read from the
# daily balances Sure already keeps, so any change to past transactions is
# reflected the next time it is read. This calculation does not write records.
#
# Net zakatable wealth on a day is:
#   zakatable cash balances and dated resale-property valuations converted
#   with the latest stored exchange rate on or before the calculation date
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
# A day Sure cannot value because a balance, valuation, price or rate is
# missing is a gap. A gap is not a drop below the nisab: a running hawl carries
# on, marked as unverified for those days, and nothing is counted as zero.
# A gap never starts a hawl, and a hawl whose completion day is a gap has no
# amount. Missing prices are never filled in.
class Zakat::Calculation
  LOOKBACK_YEARS = 2

  Hawl = Data.define(:start_date, :end_date, :total, :nisab, :price, :may_have_started_earlier,
                     :start_confirmed, :unverified_days, :first_unverified_on) do
    # Nil when the completion day itself could not be valued.
    def zakat
      (total * Zakat::Rules::RATE).for_display if total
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
      (total * Zakat::Rules::RATE).for_display if total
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

  # The default start of the scan when no earlier Nisab price is available.
  def start_date
    Zakat::HijriCalendar.add_years(as_of, -LOOKBACK_YEARS)
  end

  # Before the first Nisab price a Hawl cannot start, but known zero wealth
  # can invalidate a confirmed start within the preceding lunar year.
  def scan_start
    @scan_start ||= begin
      first_calendar_day = Zakat::HijriCalendar.to_gregorian(Zakat::HijriCalendar::FIRST_YEAR, 1, 1)
      first_price = earliest_nisab_price_on
      history_start = first_price - 1.year if first_price
      [ [ start_date, history_start ].compact.min, first_calendar_day ].max
    end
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

  def completed_hawl_on(date)
    completed_hawls.find { |hawl| hawl.end_date == date }
  end

  def interrupted_between?(start_date, end_date)
    interruption = result[:below_nisab_days].bsearch { |date| date >= start_date }
    interruption.present? && interruption <= end_date
  end

  def interrupted_on
    result[:interrupted_on]
  end

  def current_hawl
    result[:current]
  end

  # The most recent day that could not be valued.
  def gap
    result[:gap]
  end

  # The most recent gap that affects today's estimate: today itself, or a
  # day inside the running hawl whose continuity could not be verified.
  # Gaps before the running hawl do not affect it.
  def relevant_gap
    return gap if today_unknown?

    gap if current_hawl&.continuity_unverified?
  end

  # Today itself cannot be valued.
  def today_unknown?
    gap&.date == as_of
  end

  # The dates the user may confirm as the start of the running hawl, or nil
  # when it cannot be confirmed: only a hawl that starts on the first day with
  # data after days without data, and only after the last day the wealth was
  # known to be below the nisab. The date must be less than one Hijri year
  # before that first day, so the hawl completes on a day Sure can value.
  def confirmable_start_range
    data_start, below_on = result[:confirmable]
    return unless data_start

    from = [ Zakat::HijriCalendar.add_years(data_start, -1), below_on ].compact.max
    from += 1 until from >= data_start || self.class.confirmable?(from, data_start, below_on)
    from..(data_start - 1) if from < data_start
  end

  def confirmable_start?(date)
    data_start, below_on = result[:confirmable]
    data_start.present? && self.class.confirmable?(date, data_start, below_on)
  end

  def self.confirmable?(date, data_start, below_on)
    date < data_start && (below_on.nil? || date > below_on) && Zakat::HijriCalendar.add_years(date, 1) > data_start
  rescue Zakat::HijriCalendar::OutOfRangeError
    false
  end

  def latest_hawl
    completed_hawls.last
  end

  # The price series for a metal over the lookback window, shared with
  # Zakat::Breakdown so both value a day the same way.
  def prices(metal)
    @prices ||= {}
    @prices[metal] ||= PriceSeries.new(user.family, metal, currency, scan_start, as_of)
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
  # it, returning the counted amount, conversion rate, raw balance and date.
  # Accounts outside their tracked lifetime are absent. Missing values have
  # a row with a nil amount.
  def account_values_on(list, date, debt:)
    return {} if list.empty?

    sql = "SELECT t.id, t.amount, t.rate, t.balance, t.valued_on FROM (SELECT CAST(:date AS date) AS day) d JOIN LATERAL (#{self.class.account_values_sql(debt:)}) t ON true"
    rows = ActiveRecord::Base.connection.select_rows(ActiveRecord::Base.sanitize_sql_array(
      [ sql, { date:, currency:, time_zone: Time.zone.tzinfo.identifier, account_ids: list.map(&:id) } ]
    ))
    rows.to_h do |id, amount, rate, balance, valued_on|
      [ id, [ amount&.to_d, rate&.to_d, balance&.to_d, valued_on&.to_date ] ]
    end
  end

  # Use the latest balance or valuation and exchange rate on or before d.day.
  # A balance with no historical rate is reported as missing. Negative
  # balances count as zero, and a debt deducted up to a fixed amount counts
  # at most that amount. A disabled account no longer counts from the day it
  # was disabled.
  def self.account_values_sql(debt:)
    rate = <<~SQL.squish
      CASE WHEN b.end_balance <= 0 OR b.currency = :currency THEN 1 ELSE (
        SELECT fx.rate FROM exchange_rates fx
        WHERE fx.from_currency = b.currency AND fx.to_currency = :currency AND fx.date <= d.day AND fx.rate > 0
        ORDER BY fx.date DESC LIMIT 1
      ) END
    SQL
    amount = "GREATEST(b.end_balance, 0)"
    if debt
      amount = "CASE WHEN zp.debt_deduction = 'amount' THEN LEAST(#{amount}, zp.debt_deduction_amount) ELSE #{amount} END"
    end

    <<~SQL.squish
      SELECT a.id, CASE WHEN b.end_balance IS NOT NULL THEN #{amount} END AS amount,
             #{rate} AS rate, b.end_balance AS balance, b.date AS valued_on
      FROM accounts a
      LEFT JOIN zakat_asset_profiles zp ON zp.account_id = a.id
      LEFT JOIN LATERAL (
        (SELECT balances.end_balance, balances.currency, balances.date FROM balances
         WHERE a.accountable_type <> 'Property' AND balances.account_id = a.id AND balances.currency = a.currency
           AND balances.date <= d.day
         ORDER BY balances.date DESC LIMIT 1)
        UNION ALL
        (SELECT entries.amount, entries.currency, entries.date FROM entries
         WHERE a.accountable_type = 'Property' AND entries.account_id = a.id AND entries.entryable_type = 'Valuation'
           AND entries.date <= d.day
         ORDER BY entries.date DESC, entries.created_at DESC, entries.id DESC LIMIT 1)
      ) b ON true
      WHERE a.id IN (:account_ids)
        AND (b.end_balance IS NOT NULL
          OR CAST(a.created_at AT TIME ZONE 'UTC' AT TIME ZONE :time_zone AS date) <= d.day
          OR EXISTS (SELECT 1 FROM entries WHERE entries.account_id = a.id AND entries.date <= d.day)
          OR EXISTS (SELECT 1 FROM balances WHERE balances.account_id = a.id AND balances.date <= d.day))
        AND NOT (a.status = 'disabled' AND a.disabled_at IS NOT NULL AND d.day >= CAST(a.disabled_at AT TIME ZONE 'UTC' AT TIME ZONE :time_zone AS date))
    SQL
  end

  private
    def result
      @result ||= scan
    end

    def scan
      completed = []
      below_nisab_days = []
      interrupted_on = nil
      hawl = nil
      known_since = nil
      below_on = nil
      gap = nil
      net = nil

      days.each do |date, day_net, reason|
        net = day_net
        price = prices(nisab_basis).on(date)
        reason ||= :price if price.nil? && (day_net.positive? || date == as_of && hawl.nil?)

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
          interrupted_on = date if hawl && nisab
          hawl = nil
          below_on = date
          below_nisab_days << date
          next
        end

        hawl ||= start_hawl(date, known_since, below_on)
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

      { completed:, current:, gap:, below_nisab_days:, interrupted_on:, confirmable: hawl&.dig(:confirmable) }
    end

    def today_gap?(gap)
      gap&.date == as_of
    end

    # A hawl starting on the first day with data may have started earlier.
    # The user's confirmed start date replaces it when it is before that day,
    # after the last day known to be below the nisab (so an old date is never
    # reused after a drop), and less than a Hijri year before that day, so
    # the hawl still completes on a day Sure can value.
    def start_hawl(date, known_since, below_on)
      return new_hawl(date) unless date == known_since

      confirmable = [ date, below_on ]
      confirmed = user.zakat_hawl_start_confirmed_on
      if confirmed && self.class.confirmable?(confirmed, date, below_on)
        new_hawl(confirmed, start_confirmed: true, confirmable:)
      else
        new_hawl(date, may_have_started_earlier: true, confirmable:)
      end
    end

    def new_hawl(start, may_have_started_earlier: false, start_confirmed: false, confirmable: nil)
      { start_date: start, end_date: Zakat::HijriCalendar.add_years(start, 1), unverified: 0, first_unverified: nil,
        may_have_started_earlier:, start_confirmed:, confirmable: }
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

      (scan_start..as_of).map do |date|
        asset_total, missing_assets, missing_asset_balances, valued_assets = assets.fetch(date, [ BigDecimal(0), 0, 0, 0 ])
        debt_total, missing_debts, missing_debt_balances = liabilities.fetch(date, [ BigDecimal(0), 0, 0 ])
        metal_total, missing_price = metal_value(date)

        reason = if (missing_asset_balances + missing_debt_balances).positive?
          :balance
        elsif (missing_assets + missing_debts).positive?
          :exchange_rate
        elsif missing_price
          :price
        elsif valued_assets.zero? && metal_total.zero? && accounts.any? { |account| self.class.counted_on?(account, date) }
          :balance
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

    # Daily totals and counts of missing rates, missing balances and valued accounts.
    def daily_sums(list, debt:)
      return {} if list.empty?

      sql = <<~SQL.squish
        SELECT d.day, COALESCE(SUM(t.amount * t.rate), 0) AS total,
               COUNT(*) FILTER (WHERE t.amount > 0 AND t.rate IS NULL) AS missing_rates,
               COUNT(t.id) FILTER (WHERE t.amount IS NULL) AS missing_balances,
               COUNT(t.amount) AS valued_accounts
        FROM (SELECT CAST(g AS date) AS day FROM generate_series(CAST(:start_date AS date), CAST(:end_date AS date), interval '1 day') g) d
        LEFT JOIN LATERAL (#{self.class.account_values_sql(debt:)}) t ON true
        GROUP BY d.day
      SQL

      rows = ActiveRecord::Base.connection.select_rows(ActiveRecord::Base.sanitize_sql_array(
        [ sql, { start_date: scan_start, end_date: as_of, currency:, time_zone: Time.zone.tzinfo.identifier, account_ids: list.map(&:id) } ]
      ))
      rows.to_h { |day, total, missing_rates, missing_balances, valued| [ day.to_date, [ total.to_d, missing_rates.to_i, missing_balances.to_i, valued.to_i ] ] }
    end

    # The first day with a price for the nisab metal: a local price or a
    # stored market price.
    def earliest_nisab_price_on
      [
        user.family.zakat_metal_prices.where(metal: nisab_basis, currency:).minimum(:date),
        ExchangeRate.where(from_currency: Zakat::MetalPrice::CURRENCY_CODES.fetch(nisab_basis), to_currency: "USD")
          .where("rate > 0").minimum(:date)
      ].compact.min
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
