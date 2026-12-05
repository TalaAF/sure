class CheckZakatRemindersJob < ApplicationJob
  queue_as :scheduled

  def perform
    User.where("preferences->>'zakat_enabled' = 'true'").find_each do |user|
      Zakat::Reminders.new(user).check
    end
  end
end
