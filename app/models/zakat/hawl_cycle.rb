# The running hawl split into its twelve Umm al-Qura months, for the Zakat
# page's lunar cycle. Dates come from Zakat::Calculation and
# Zakat::HijriCalendar; this adds no rule of its own.
class Zakat::HawlCycle
  MONTHS = 12

  Month = Data.define(:number, :start_date, :end_date, :state) do
    # The Hijri month the segment starts in, as on the calendar.
    def hijri
      Zakat::HijriCalendar.to_hijri(start_date)
    end
  end

  attr_reader :start_date, :end_date, :as_of

  # hawl: a Zakat::Calculation::Current, or nil when no hawl is running.
  def self.for(hawl)
    new(start_date: hawl.start_date, end_date: hawl.end_date, as_of: hawl.as_of) if hawl
  end

  def initialize(start_date:, end_date:, as_of:)
    @start_date = start_date
    @end_date = end_date
    @as_of = as_of
  end

  # state: :complete, :current (the month today falls in) or :upcoming.
  def months
    @months ||= boundaries.each_cons(2).with_index(1).map do |(from, to), number|
      state = if to <= as_of then :complete
      elsif from <= as_of then :current
      else :upcoming
      end
      Month.new(number: number, start_date: from, end_date: to, state: state)
    end
  end

  def completed_months
    months.count { |month| month.state == :complete }
  end

  def current_month
    months.find { |month| month.state == :current }
  end

  # How far today is through the current month, 0–100.
  def current_month_percent
    month = current_month
    return 0 unless month

    percent_between(month.start_date, month.end_date)
  end

  def percent
    percent_between(start_date, end_date)
  end

  def total_days
    (end_date - start_date).to_i
  end

  def remaining_days
    [ (end_date - as_of).to_i, 0 ].max
  end

  private
    # The month boundaries, ending on the hawl's own completion date so the
    # last month always meets the calculation.
    def boundaries
      starts = (0...MONTHS).map { |offset| Zakat::HijriCalendar.add_months(start_date, offset) }
      starts + [ end_date ]
    end

    def percent_between(from, to)
      span = (to - from).to_i
      return 100 if span <= 0

      ((as_of - from).to_i * 100 / span).clamp(0, 100)
    end
end
