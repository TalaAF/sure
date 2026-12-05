require "test_helper"

class Zakat::HawlCycleTest < ActiveSupport::TestCase
  setup do
    @start = Date.new(2024, 12, 15) # 13 Jumada al-Akhirah 1446
    @end = Zakat::HijriCalendar.add_years(@start, 1)
  end

  test "splits the hawl into twelve Hijri months ending on its completion date" do
    cycle = Zakat::HawlCycle.new(start_date: @start, end_date: @end, as_of: @start)

    assert_equal 12, cycle.months.size
    assert_equal @start, cycle.months.first.start_date
    assert_equal @end, cycle.months.last.end_date
    cycle.months.each_cons(2) { |a, b| assert_equal a.end_date, b.start_date }
    assert cycle.months.all? { |month| Zakat::HijriCalendar.to_hijri(month.start_date).day == 13 }
  end

  test "marks months complete, current and upcoming as of a date" do
    as_of = Zakat::HijriCalendar.add_months(@start, 8) + 3
    cycle = Zakat::HawlCycle.new(start_date: @start, end_date: @end, as_of: as_of)

    assert_equal 8, cycle.completed_months
    assert_equal 9, cycle.current_month.number
    assert_equal [ :complete ] * 8 + [ :current ] + [ :upcoming ] * 3, cycle.months.map(&:state)
    assert_equal (@end - as_of).to_i, cycle.remaining_days
    assert cycle.current_month_percent.between?(1, 99)
    assert_equal ((as_of - @start).to_i * 100 / (@end - @start).to_i), cycle.percent
  end

  test "is complete on the completion date" do
    cycle = Zakat::HawlCycle.new(start_date: @start, end_date: @end, as_of: @end)

    assert_equal 12, cycle.completed_months
    assert_nil cycle.current_month
    assert_equal 100, cycle.percent
    assert_equal 0, cycle.remaining_days
  end

  test "is nil without a running hawl" do
    assert_nil Zakat::HawlCycle.for(nil)
  end
end
