# What the estimate on one date is made of, line by line: the completion date
# of a hawl, or today for a hawl in progress. Every amount is valued exactly
# as Zakat::Calculation values that day, so the totals match the hawl scan.
# A value that cannot be determined (no exchange rate, no metal price) is nil
# and makes the breakdown incomplete; it is never counted as zero.
class Zakat::Breakdown
  # value: in the family currency. valued_on: a property's latest valuation.
  AssetLine = Data.define(:account, :value, :valued_on, :balance_missing)
  MetalLine = Data.define(:account, :pure_grams, :price) do
    def value
      price&.value_of(pure_grams)
    end
  end
  # balance: in the account currency. deducted: in the family currency.
  DebtLine = Data.define(:account, :balance, :choice, :deducted)

  attr_reader :overview, :date

  def initialize(overview:, date:)
    @overview = overview
    @date = date
  end

  def calculation
    overview.calculation
  end

  def currency
    calculation.currency
  end

  def cash
    asset_lines.reject { |line| line.account.accountable_type == "Property" }
  end

  def property
    asset_lines.select { |line| line.account.accountable_type == "Property" }
  end

  def metals
    @metals ||= calculation.metals.filter_map do |account|
      next unless Zakat::Calculation.held_on?(account, date)

      profile = account.zakat_asset_profile
      MetalLine.new(account: account, pure_grams: profile.pure_grams, price: calculation.prices(profile.metal).on(date))
    end
  end

  def debts
    @debts ||= begin
      values = calculation.account_values_on(calculation.debts, date, debt: true)
      calculation.debts.filter_map do |account|
        next unless values.key?(account.id)

        amount, rate, balance = values.fetch(account.id)

        DebtLine.new(account: account, balance: balance && Money.new([ balance, 0 ].max, account.currency),
                     choice: account.zakat_asset_profile&.effective_debt_deduction ||
                             ZakatAssetProfile.default_debt_deduction(account),
                     deducted: amount && rate && money(amount * rate))
      end
    end
  end

  # The user's accounts left out of the estimate, with their classification.
  def excluded
    overview.account_groups.values.flatten.reject { |row| row.classification.status.in?(%i[zakatable deductible]) }
  end

  def complete?
    (asset_lines + metals).all? { |line| line.value } && debts.all?(&:deducted)
  end

  def assets_total
    money((asset_lines + metals).sum { |line| line.value&.amount || 0 })
  end

  def debts_total
    money(debts.sum { |line| line.deducted&.amount || 0 })
  end

  def net
    assets_total - debts_total if complete?
  end

  # The sum of some asset lines, or nil when any of them cannot be valued.
  def subtotal(lines)
    money(lines.sum { |line| line.value.amount }) if lines.all?(&:value)
  end

  # The line for one account, if it counts in the estimate on this date.
  def line_for(account)
    (asset_lines + metals + debts).find { |line| line.account.id == account.id }
  end

  def nisab_price
    calculation.prices(calculation.nisab_basis).on(date)
  end

  def nisab
    nisab_price&.value_of(calculation.nisab_grams)
  end

  def above_nisab?
    complete? && nisab.present? && net >= nisab
  end

  # Nil unless the net is known and at or above the nisab on this date.
  def zakat
    (net * Zakat::Rules::RATE).for_display if above_nisab?
  end

  private
    def asset_lines
      @asset_lines ||= begin
        values = calculation.account_values_on(calculation.accounts, date, debt: false)
        calculation.accounts.filter_map do |account|
          next unless values.key?(account.id)

          amount, rate, _, valued_on = values.fetch(account.id)

          AssetLine.new(account: account, value: amount && rate && money(amount * rate), valued_on: (valued_on if account.accountable_type == "Property"),
                        balance_missing: amount.nil?)
        end
      end
    end

    def money(amount)
      Money.new(amount, currency)
    end
end
