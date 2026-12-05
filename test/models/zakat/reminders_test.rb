require "test_helper"

class Zakat::RemindersTest < ActiveSupport::TestCase
  setup do
    @user = users(:family_admin)
    @user.update!(preferences: @user.preferences.merge("preview_features_enabled" => true, "zakat_enabled" => true))
    @user.family.update!(currency: "USD")
    @day = Date.new(2026, 11, 15)
    @start = Zakat::HijriCalendar.add_years(@day, -1)
    @finish = Zakat::HijriCalendar.add_years(@start, 1)
    accounts(:depository).create_zakat_asset_profile!(ownership: "shared")
    accounts(:connected).create_zakat_asset_profile!(ownership: "shared")
    accounts(:credit_card).create_zakat_asset_profile!(debt_deduction: "none")
    @cash = @user.family.accounts.create!(name: "Savings", owner: @user, balance: 0, currency: "USD", accountable: Depository.new)
    balance(@start, 10_000)
    ExchangeRate.upsert_all((@start..(@finish + 5)).map { |date|
      { from_currency: "XAU", to_currency: "USD", date: date, rate: Zakat::MetalPrice::TROY_OUNCE_GRAMS * 100 }
    }, unique_by: %i[from_currency to_currency date])
  end

  test "sends the two upcoming milestones once each" do
    assert_equal({ "upcoming" => @finish.iso8601 }, alerts_on(@finish - 30))
    assert_empty alerts_on(@finish - 30)
    assert_empty alerts_on(@finish - 29)
    assert_equal({ "upcoming" => @finish.iso8601 }, alerts_on(@finish - 7))
    assert_empty alerts_on(@finish - 6)
  end

  test "warns once on approach and rearms after wealth recovers" do
    near = @finish - 20
    balance(near, 9_350) # Exactly 10% above the threshold of 8,500.
    balance(near + 2, 9_351)
    balance(near + 3, 8_501)

    assert_equal({ "near_nisab" => near.iso8601 }, alerts_on(near))
    assert_empty alerts_on(near + 1)
    assert_empty alerts_on(near + 2)
    assert_equal({ "near_nisab" => (near + 3).iso8601 }, alerts_on(near + 3))
  end

  test "announces a confirmed interruption once and never announces an initial below-Nisab balance" do
    below = @finish - 20
    balance(below, 8_000)

    assert_empty alerts_on(@start - 1)
    assert_equal({ "interrupted" => below.iso8601 }, alerts_on(below))
    assert_empty alerts_on(below + 1)
  end

  test "a price gap does not interrupt or rearm a proximity warning" do
    near = @finish - 20
    balance(near, 9_000)
    ExchangeRate.where(from_currency: "XAU", date: (near + 1)..(near + 5)).delete_all

    assert_includes alerts_on(near), "near_nisab"
    assert_empty alerts_on(near + 4)
    assert_empty alerts_on(near + 6)
  end

  test "announces a reviewable completion once and waits for its completion-day price" do
    ExchangeRate.where(from_currency: "XAU", date: (@finish - 3)..@finish).delete_all
    assert_empty alerts_on(@finish)
    @user.family.zakat_metal_prices.create!(metal: "gold", date: @finish, price_per_gram: 100, currency: "USD")

    assert_equal({ "completed" => @finish.iso8601 }, alerts_on(@finish + 1))
    assert_empty alerts_on(@finish + 2)
  end

  test "the scheduled check skips users without Zakat tracking or preview access" do
    disabled = users(:family_member)
    disabled.update!(preferences: disabled.preferences.merge("zakat_enabled" => true, "preview_features_enabled" => false))
    travel_to(@finish - 30) { CheckZakatRemindersJob.perform_now }

    assert_equal @finish.iso8601, @user.reload.preferences.dig("zakat_reminders", "pending", "upcoming")
    assert_nil disabled.reload.preferences["zakat_reminders"]
  end

  private
    def balance(date, amount)
      @cash.balances.create!(date: date, currency: "USD", balance: amount, start_cash_balance: amount)
    end

    def alerts_on(date)
      reminders = Zakat::Reminders.new(@user, as_of: date)
      reminders.check
      reminders.take_pending
    end
end
