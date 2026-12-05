require "test_helper"

class Zakat::HijriCalendarTest < ActiveSupport::TestCase
  # Published Umm al-Qura month starts.
  KNOWN_DATES = {
    Date.new(2023, 7, 19) => [ 1445, 1, 1 ],
    Date.new(2024, 3, 11) => [ 1445, 9, 1 ],
    Date.new(2024, 4, 10) => [ 1445, 10, 1 ],
    Date.new(2024, 7, 7) => [ 1446, 1, 1 ],
    Date.new(2025, 3, 1) => [ 1446, 9, 1 ]
  }.freeze

  test "converts known Umm al-Qura dates in both directions" do
    KNOWN_DATES.each do |gregorian, (year, month, day)|
      hijri = Zakat::HijriCalendar.to_hijri(gregorian)
      assert_equal [ year, month, day ], [ hijri.year, hijri.month, hijri.day ], gregorian.to_s
      assert_equal gregorian, Zakat::HijriCalendar.to_gregorian(year, month, day)
    end
  end

  test "a lunar year later is the same Hijri date, across a Gregorian year boundary" do
    start = Date.new(2024, 12, 15) # 13 Jumada al-Akhirah 1446

    anniversary = Zakat::HijriCalendar.add_years(start, 1)

    assert_equal Date.new(2025, 12, 4), anniversary
    assert_equal start, Zakat::HijriCalendar.add_years(anniversary, -1)
  end

  test "day 30 falls back to day 29 when the month is shorter the next year" do
    start = Zakat::HijriCalendar.to_gregorian(1445, 6, 30)

    anniversary = Zakat::HijriCalendar.add_years(start, 1)

    assert_equal Date.new(2024, 12, 31), anniversary
    hijri = Zakat::HijriCalendar.to_hijri(anniversary)
    assert_equal [ 1446, 6, 29 ], [ hijri.year, hijri.month, hijri.day ]
  end

  test "months later is the same Hijri day, across a Hijri year boundary" do
    start = Date.new(2024, 12, 15) # 13 Jumada al-Akhirah 1446

    assert_equal [ 1446, 7, 13 ], Zakat::HijriCalendar.to_hijri(Zakat::HijriCalendar.add_months(start, 1)).deconstruct
    assert_equal [ 1447, 1, 13 ], Zakat::HijriCalendar.to_hijri(Zakat::HijriCalendar.add_months(start, 7)).deconstruct
    assert_equal Zakat::HijriCalendar.add_years(start, 1), Zakat::HijriCalendar.add_months(start, 12)
    assert_equal start, Zakat::HijriCalendar.add_months(Zakat::HijriCalendar.add_months(start, 5), -5)
  end

  test "day 30 falls back to the last day of a 29-day month" do
    start = Zakat::HijriCalendar.to_gregorian(1445, 6, 30)
    target = Zakat::HijriCalendar.add_months(start, 1)
    hijri = Zakat::HijriCalendar.to_hijri(target)

    assert_equal [ 1445, 7 ], [ hijri.year, hijri.month ]
    assert_equal [ 30, Zakat::HijriCalendar.month_length(1445, 7) ].min, hijri.day
  end

  test "rejects dates outside the table and invalid Hijri days" do
    assert_raises(Zakat::HijriCalendar::OutOfRangeError) { Zakat::HijriCalendar.to_hijri(Date.new(1900, 1, 1)) }
    assert_raises(Zakat::HijriCalendar::OutOfRangeError) { Zakat::HijriCalendar.to_hijri(Date.new(2100, 1, 1)) }
    assert_raises(Zakat::HijriCalendar::OutOfRangeError) { Zakat::HijriCalendar.to_gregorian(1501, 1, 1) }
    assert_raises(ArgumentError) { Zakat::HijriCalendar.to_gregorian(1446, 6, 30) }
  end
end
