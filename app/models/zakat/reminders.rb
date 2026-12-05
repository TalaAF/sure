# Daily Zakat events shown once on the Overview. Preferences keep delivery
# state without changing financial records or the underlying calculation.
class Zakat::Reminders
  KEY = "zakat_reminders"
  UPCOMING_DAYS = [ 30, 7 ].freeze
  NEAR_NISAB_FACTOR = BigDecimal("1.1")

  def initialize(user, as_of: Date.current)
    @user = user
    @as_of = as_of
  end

  def check
    return unless user.zakat_enabled?
    return if checked?(user.preferences[KEY])

    user.with_locked_preferences do |preferences|
      state = preferences[KEY] ||= {}
      next unless user.zakat_enabled? && !checked?(state)

      pending = state["pending"] ||= {}
      overview = Zakat::Overview.new(user: user, as_of: as_of)
      calculation = overview.calculation
      current = calculation.current_hawl
      check_upcoming(state, pending, current)
      check_proximity(state, pending, current, calculation.today_unknown?)
      pending["interrupted"] = as_of.iso8601 if calculation.interrupted_on == as_of
      check_completions(state, pending, overview.unrecorded_hawls)
      state["checked_on"] = as_of.iso8601
    end
  end

  def take_pending
    return {} unless user.zakat_enabled? && user.preferences.dig(KEY, "pending").present?

    pending = {}
    user.with_locked_preferences do |preferences|
      pending = preferences[KEY].delete("pending") || {} if user.zakat_enabled? && preferences[KEY]
    end
    pending
  end

  private
    attr_reader :user, :as_of

    def checked?(state)
      state&.fetch("checked_on", "").to_s >= as_of.iso8601
    end

    def check_upcoming(state, pending, current)
      finish = current&.end_date&.iso8601
      pending.delete("upcoming") if pending["upcoming"] != finish
      return unless current && UPCOMING_DAYS.include?(current.remaining_days)

      sent = state["upcoming"] ||= []
      key = [ finish, current.remaining_days ]
      return if sent.include?(key)

      pending["upcoming"] = finish
      sent << key
    end

    def check_proximity(state, pending, current, today_unknown)
      return if today_unknown

      if current.nil? || (current.total && current.nisab && current.total > current.nisab * NEAR_NISAB_FACTOR)
        state.delete("near_nisab")
        pending.delete("near_nisab")
      elsif current.total && current.nisab && current.total > current.nisab && !state["near_nisab"]
        pending["near_nisab"] = as_of.iso8601
        state["near_nisab"] = true
      end
    end

    def check_completions(state, pending, hawls)
      reviewable = hawls.select(&:assessable?).map { |hawl| hawl.end_date.iso8601 }
      pending.delete("completed") unless reviewable.include?(pending["completed"])
      seen = state["completed"] ||= []
      new_dates = reviewable - seen
      return if new_dates.empty?

      pending["completed"] = new_dates.max
      seen.concat(new_dates)
    end
end
