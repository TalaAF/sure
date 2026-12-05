namespace :demo_data do
  desc "Create an isolated ILS family for the Zakat demo"
  task zakat: :environment do
    abort "The Zakat demo dataset is for development only." unless Rails.env.development?

    email = ENV.fetch("ZAKAT_DEMO_EMAIL", "zakat-demo@example.test")
    abort "A user with that email already exists. Use a new demo email to preserve their records." if User.find_by_email_with_legacy_fallback(email)
    password = ENV.fetch("ZAKAT_DEMO_PASSWORD")

    Time.use_zone("Asia/Hebron") do
      today = Date.current
      start = Zakat::HijriCalendar.add_years(today - 2, -1)
      completion = Zakat::HijriCalendar.add_years(start, 1)
      loan_terms = { start_date: start, term_months: 36, interest_rate: 0, rate_type: "fixed" }
      accounts = [
        [ "Bank of Palestine", "Depository", 22_000, {}, {} ],
        [ "Arab Bank – Savings", "Depository", 8_000, { subtype: "savings" }, {} ],
        [ "Cash Wallet", "Depository", 1_000, {}, {} ],
        [ "Gold Savings – 21K", "OtherAsset", 3_500, {}, { purpose: "savings", metal: "gold", weight_grams: 10, karat: 21, acquired_on: start } ],
        [ "Gold Jewellery", "OtherAsset", 7_000, {}, { purpose: "personal_use", metal: "gold", weight_grams: 20, karat: 21, acquired_on: start } ],
        [ "Family Home", "Property", 480_000, {}, { purpose: "personal_residence" } ],
        [ "Land for Sale", "Property", 13_500, {}, { purpose: "resale" } ],
        [ "Car Loan", "Loan", 18_000, loan_terms.merge(subtype: "auto"), { debt_deduction: "amount", debt_deduction_amount: 6_000 } ],
        [ "Personal Loan", "Loan", 2_000, { subtype: "other" }, { debt_deduction: "full" } ]
      ]

      Family.transaction do
        family = Family.create!(name: "Palestine Zakat Demo", country: "PS", currency: "ILS", locale: "en",
                                timezone: "Asia/Hebron", date_format: "%d/%m/%Y")
        family.start_subscription!(Subscription::DEMO_STRIPE_ID)
        user = family.users.create!(email: email, first_name: "Layan", last_name: "Demo", role: "admin",
                                   password: password, onboarded_at: Time.current, preferences: {
                                     "preview_features_enabled" => true, "zakat_enabled" => false
                                   })

        # Local, family-scoped demo prices leave global market data untouched.
        family.zakat_metal_prices.insert_all!((start..today).flat_map do |date|
          [ { metal: "gold", date: date, currency: "ILS", price_per_gram: 400 },
            { metal: "silver", date: date, currency: "ILS", price_per_gram: 5 } ]
        end)

        accounts.each do |name, type, amount, terms, profile|
          account = family.accounts.create_and_sync(
            { name: name, owner: user, accountable_type: type, accountable_attributes: terms.dup,
              balance: amount, currency: "ILS" },
            skip_initial_sync: true, opening_balance_date: start
          )
          account.create_zakat_asset_profile!(ownership: "sole", **profile)
          if name == "Bank of Palestine"
            account.entries.create!(name: "Zakat donation", date: completion + 1, amount: 400,
                                    currency: "ILS", entryable: Transaction.new)
          end
          Balance::Materializer.new(account, strategy: :forward).materialize_balances
        end

        overview = Zakat::Overview.new(user: user, as_of: today)
        hawl = overview.calculation.completed_hawl_on(completion)
        unless !user.zakat_enabled? && hawl&.zakat&.amount == 1_000 && !hawl.continuity_unverified? &&
            overview.calculation.current_hawl&.total&.amount == 39_600 && overview.linkable_expenses.any?
          raise "Demo data did not produce the expected Hawl and linkable expense"
        end
      end

      puts "Zakat demo ready for #{email}. Tracking starts off. Completed Hawl: #{completion.iso8601}."
    end
  end
end
