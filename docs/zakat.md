# Zakat in Sure

Sure estimates Zakat from your own financial records with one fixed method: one aggregate hawl across your eligible wealth, one Hijri (Umm al-Qura) year, a gold nisab of 85 g of pure gold by default (or 595 g of fine silver if you choose it), and a rate of 2.5%. Each rule's source is listed below. Sure offers no country or school selection.

Every figure Sure shows is an **estimate**. It is not a fatwa and not a confirmed religious obligation. When data Sure needs is missing, it says the amount cannot be determined rather than showing a definitive figure.

Estimates are **calculated each time you open the Zakat page**, from your current records, so when you add, edit or delete past transactions, every estimate, including those for past hawls, is recalculated from the corrected data. The only thing Sure saves is a completed hawl you **review and record** (see "Recording Zakat due and payments"): its amount is then frozen and is not changed by later recalculation.

The feature is in preview. Turn on preview features, then switch on **Zakat tracking** in Settings → Preferences.

## Sources

| Key | Source | Used for |
|---|---|---|
| `cash_nisab` | Supreme Fatwa Council of Palestine, decision 1/94/4, 2 Rajab 1415 AH / 22 December 1994, item 6, "نصاب زكاة المال". [darifta.ps #310](https://www.darifta.ps/majles/show.php?id=310) | Nisab for cash |
| `silver_nisab` | Dar Al-Ifta Palestine, *Israa* magazine, issue 116, printed page 55. [israa-116.pdf](https://www.darifta.ps/israamagazine/116/116/files/israa-116.pdf#page=56) | Silver nisab in grams |
| `continuous_nisab` | al-Nawawi, *al-Majmu' Sharh al-Muhadhdhab*, vol. 6, pp. 19–20 (Dar al-Fikr). [ablibrary.net](https://ablibrary.net/book_content/b/3952/19?lang=ar) | Nisab must hold for the whole hawl |
| `rate` | Dar Al-Ifta Palestine, fatwa #889, "حكم زكاة مال تم العثور عليه لاحقًا". [darifta.ps](https://www.darifta.ps/fatawa/showfatwa.php?subfatwa=حكم+زكاة+مال+تم+العثور+عليه+لاحقًا) | The 2.5% rate |
| `property` | Dar Al-Ifta Palestine, *Fatawa* vol. 6, pp. 66–67. [fatawa6.pdf](https://darifta.ps/press/fatawa6/fatawa6.pdf#page=66) | Residence, rental and resale property |
| `gold` | Dar Al-Ifta Palestine, *Fatawa* vol. 6, p. 65. [fatawa6.pdf](https://darifta.ps/press/fatawa6/fatawa6.pdf#page=65) | Gold held for savings or trading |
| `precious_metals` | *Israa* magazine, issue 159, p. 65. [159.pdf](https://www.darifta.ps/israamagazine/159/159.pdf#page=65) | Gold and silver held for savings or trading, as distinct from jewellery |
| `jewellery_exemption` | Dar Al-Ifta Palestine, Zakah booklet, p. 40. [zaka.pdf](https://darifta.ps/press/zakah/zaka.pdf#page=40) | Personal jewellery exemption |
| `debt_deduction` | Council of Fatwa, decision 2/95, 23 February 2012. [darifta.ps #189](https://www.darifta.ps/majles/show.php?id=189#page=1) | Deducting debts and annual installments |

The source keys match `Zakat::Rules::SOURCES` in `app/models/zakat/rules.rb`.

## Rules Sure applies

### Rate: 2.5%

> وذلك بإخراج ربع العشر، أي 2.5% منه عن كل سنة توافرت بالمال فيها شروط وجوب الزكاة.

Zakat is a quarter of a tenth (2.5%) for each year in which the conditions for Zakat were met. In code this is `RATE = 0.025`.

### Nisab for cash: 85 g of 24-karat gold

The council measures the nisab in gold and silver: 20 mithqal of gold, 200 dirham of silver. Because today's currencies are paper backed by gold, it adopts the **gold nisab** for money:

> فإن مجلس الفتوى الأعلى يرى أن يعتمد نصاب الذهب … فيكون نصاب زكاة الذهب خمسة وثمانين غراماً (85 = 4.25 × 20 غم)

The nisab in money is the local price of one gram of 24-karat bullion multiplied by 85:

> النصاب = سعر الغرام بالدينار × 85 غم ذهب

In code these are `CASH_NISAB_GOLD_GRAMS = 85` and `NISAB_GOLD_KARAT = 24`.

**Silver nisab.** In Zakat settings you can switch the nisab to 595 g of fine silver. Gold is the default. Decision 1/94/4 gives the silver nisab as 200 dirham, and *Israa* 116 (printed page 55) converts it to grams:

> ونصاب الفضة مائتا درهم، ووزن الدرهم 2.975، فيكون نصاب الفضة 595غم.

The silver nisab is 200 dirham at 2.975 g each, which is 595 g. In code this is `SILVER_NISAB_GRAMS = 595`. The choice is saved per user as `zakat_nisab_basis`.

### Nisab must be held for the whole hawl

Sure requires the nisab to be held **throughout** the lunar year, as al-Nawawi states in al-Majmu':

> يشترط في المال الذي تجب الزكاة في عينه ويعتبر فيه الحول وجود النصاب في جميع الحول

> فإن نقص النصاب في لحظة من الحول انقطع الحول، فإن كمل بعد ذلك استؤنف الحول من حين يكمل النصاب

If wealth drops below the nisab at any moment, the hawl breaks. A new hawl starts when the nisab is complete again.

**How Sure applies it:** Sure checks your net zakatable wealth (see "How the estimate is calculated") on every day of the lunar year, using the daily balances it already records. A single aggregate hawl is tracked for the total; newly acquired wealth simply raises the daily total and does not start a hawl of its own. Sure does not track how long each individual deposit has been held. So the result is an **estimate of continuous-nisab eligibility**. It does not confirm that every part of the balance has completed a full hawl.

### Debts are deducted before the nisab is assessed

> يحسم مجموع القسط السنوي من ماله الزكوي

The total of the annual installment is deducted from zakatable wealth. Debts that are currently payable and eligible annual installments are deducted **before** the nisab is assessed. Installments deferred beyond the current hawl are not deducted.

The ruling does not define the exact boundaries of the installment period or how interest is treated, so Sure does not decide them. **You choose, per liability,** in its Zakat details:

| Choice | What is deducted each day |
|---|---|
| Full outstanding balance | The liability's balance that day |
| A fixed amount | That amount, never more than the balance that day (for example, the installments due this year) |
| Do not deduct | Nothing (for example, long-term debt deferred beyond the hawl) |

Credit cards are treated as currently payable and default to the full balance. Loans and other liabilities need your choice; until you make it they are not deducted and the estimate is marked incomplete. A fixed amount is entered in the liability's own currency. The debt list shows the next payment date from a configured loan or credit card when Sure has one. This date is informational. It does not affect the deduction or the Hawl calculation. Other liabilities do not have a due date in Sure.

### Property

From *Fatawa* vol. 6, pp. 66–67:

- **Personal residence:** exempt.
- **Rental property:** the property's value is exempt. Rental income you keep is assessed through the cash balances it is held in, so it is never counted twice.
- **Property held for resale (trade goods):** zakatable, at its market value at the end of the hawl.

Sure values property with its existing balance history: on any day, a property counts at its latest valuation on or before that day. Because a valuation may be out of date, **every completed hawl that includes property held for resale asks you to confirm its market value on the completion date, or record an updated valuation, before you can record the Zakat due.** The breakdown shows the date of the valuation it used.

### Gold and silver

- Gold held for savings or trading is zakatable, subject to nisab and hawl (*Fatawa* vol. 6, p. 65).
- Gold and silver held for savings or trading are zakatable, unlike qualifying personal jewellery (*Israa* 159, p. 65).
- **Personal jewellery is exempt** when all three conditions hold (Zakah booklet, p. 40):
  1. It is worn for permissible personal adornment.
  2. It is within customary limits.
  3. It is not kept as savings.

  In Zakat details, choose "Personal use (jewellery worn for adornment)" only when all three hold. Otherwise choose "Savings".

- **Fixed rule.** Personal-use jewellery is always left out of the estimate; there is no setting to include it. Gold and silver held for savings or trading are always included. A `zakat_include_personal_jewellery` value left in older user preferences is ignored.

**Registering an item.** Track each gold or silver item as an Other asset account, named after the item, and add in its Zakat details: weight, karat (24, 22, 21 (default), 18, 14 or 9) or silver purity in per mille, what it is held for, and its acquisition date. An item is counted only once its acquisition date, weight and purity are all known; otherwise it needs review.

**Ownership period.** An item counts from its acquisition date until the day its account is **disabled** (Sure's existing way of closing an account). When you sell an item, disable its account: its history before that day still counts, and it stops counting from that day. Deleting the account removes it from the history entirely.

### Gold and silver prices

Sure values gold and silver by their **pure** weight:

- Gold: weight × karat ÷ 24, which gives the 24K equivalent.
- Silver: weight × purity ÷ 1000.

The 24K gold price also gives the cash nisab: 85 g × the price of one gram.

Prices are per gram of pure metal, in the family currency. There are two sources:

| Source | Where it comes from |
|---|---|
| **Daily market price** | [MetalpriceAPI](https://metalpriceapi.com/documentation) (free plan): the day's gold (XAU) and silver (XAG) midpoint price in USD per troy ounce (31.1034768 g), stamped 23:59:59 GMT. Stored as XAU→USD and XAG→USD exchange rates and converted to the family currency with Sure's own stored USD exchange rate on or before the price's date. Sure applies no adjustment to it. |
| **Your local market price** | A dated price per gram you add on the Zakat page. It replaces the market price **for its exact date only**. |

**Assessments use the price of their own date.** An assessment dated D, such as a hawl completion date or a day inside a hawl, uses your local price dated exactly D if you entered one, and otherwise the latest market price published in the three days up to D. It never uses a later price, and it never uses a price more than three days old: such a day has no price. The breakdown shows the source and date of the price it used.

The price card on the Zakat page shows the most recent price, marked stale when it is more than three days old; on the same date, your local price comes first.

**Import.** A daily job (`ImportZakatMetalPricesJob`, 00:30 UTC) imports prices; pages never call the provider. A date's price is published at 00:05 GMT the next day, so the job imports up to yesterday. The free plan has two limits, confirmed by live tests:

- The importer checks the last 29 days through yesterday, within the free plan's 30-day historical window.
- A timeframe request covers at most five calendar days and one metal. Gold and silver are fetched separately in USD.

The daily job skips metals with no missing dates and prioritizes the newest gaps. It can use one extra request for older gaps, alternating which metal gets priority when both need it. This caps the scheduled importer at three requests per day, or 93 in a 31-day month, within the free plan's 100-request allowance. On a normal day, only the latest missing date is requested for each metal. Existing stored prices are kept. Sure also imports USD exchange rates from its configured exchange-rate provider. Failed metal requests are logged with the API error and retried on a later daily run when the dates are still available.

**Setup.** Set `METALPRICE_API_KEY` (a free key from metalpriceapi.com). Without it, no market prices are imported and only local prices you enter are used. For a family currency other than USD, Sure's exchange-rate provider must also be configured. **The free plan is for non-commercial use only and requires attribution**, which the Zakat page shows. A commercial deployment needs a paid plan.

**Dates are publication dates.** With no usable price for a date, anything that depends on it is reported as missing data, not estimated.

**Limitations.** Market prices are international midpoint prices, not local market prices, and differ from what local dealers charge. Enter your local price for a hawl completion date if you want the assessment to reflect your local market.

### How the estimate is calculated

`Zakat::Calculation` runs each time the page opens, from your current records:

1. **Net zakatable wealth each day** is:
   - zakatable cash and savings accounts, and property held for resale, at their latest dated balance or property valuation on or before that day, converted using the latest stored exchange rate on or before the calculation date (overdrawn accounts count as zero), **plus**
   - zakatable gold and silver at pure weight × that day's price, from each item's acquisition date, **minus**
   - the debts you chose to deduct.

   Cash, metals and resale property are **added together** to reach the nisab. This is the method Sure uses; it is a product choice for this version, not a sourced ruling (see "Pending verification").
2. **Scan history.** The scan starts two Hijri years back or one year before the first stored Nisab price, whichever is earlier. The extra history lets Sure check confirmed starts against known below-Nisab days. It lists all completed Hawls it can reconstruct. Advancing the date with the same history leaves their dates stable.
3. **Account lifetime.** A dated balance, valuation or entry can establish that an account was being tracked before it was added to Sure. A tracked account lacking a usable value creates a gap. From the day an account is disabled it stops counting, and its prior contributions remain in the history.
4. **Nisab each day.** Each day's net is compared with that day's nisab (85 g of gold, or 595 g of silver if chosen), priced as described above.
5. **Hawl.** A hawl starts on the first day the net is at or above the nisab. If the net is **known** to be below the nisab on any day, the hawl resets and restarts when the nisab is reached again. A hawl completes one Hijri year after it started.
6. **Zakat.** For each completed hawl, the estimate is 2.5% of the net on the completion day. A new hawl starts on that day. For a hawl in progress, the page shows an **ongoing estimate**: 2.5% of today's net, which is not due until the hawl completes.

**Missing data.** A day Sure cannot value is a **gap**: a missing account balance or property valuation, a held metal with no price, a balance with no historical exchange rate, or wealth with no Nisab price for that day. Sure does not guess a value and never counts missing data as zero. A gap is **not** a drop below the nisab: it means continuity cannot be verified that day.

- A hawl that is running carries on through a gap, and is marked **continuity unverified** with the number of days and the first one. To record such a hawl you must confirm that your wealth stayed at or above the nisab on those days.
- A gap never starts a hawl. A hawl that starts on the first day with data is marked as possibly having started earlier.
- If the completion day itself is a gap, the hawl has no amount. Restore the missing balance, valuation, exchange rate or price for that date before recording.
- When today, or a day inside the running hawl, could not be valued, the page names the most recent such gap and why, and marks the estimate as **incomplete**. Gaps before the running hawl started do not. It also marks the estimate incomplete when accounts need review.

So with the free plan, the first completed hawl can be confirmed about one Hijri year after prices start being imported, unless you confirm the hawl start date (below) or enter local prices for earlier days. A local price applies to its exact date only.

**Confirming the hawl start date.** When the current hawl starts on the first day Sure has data after days without data, you can enter the date your wealth actually reached the nisab. The date must be before that first day, after the last day Sure knows your wealth was below the nisab, and less than one Hijri year before that first day, so the hawl still completes on a day Sure can value; any other date is refused with the range you can use. A hawl that started years earlier gives the same current hawl as its most recent anniversary, which is in that range; hawls that completed before Sure had data cannot be assessed here. Your date covers only the days without data; every day with data must still be at or above the nisab, and any later drop resets the hawl as usual. A confirmed date is never reused for a hawl that starts after such a drop. The page shows the start as confirmed by you. The choice is saved per user as `zakat_hawl_start_confirmed_on`.

**Breakdown.** For today, and for each completed hawl on its completion date, the page lists every included account with its value, each metal with its pure weight and the price used, each deducted debt with your choice, the totals, the nisab and the price it used, and every account left out with its reason. The breakdown values each day exactly as the hawl scan does.

Amounts are calculated with `BigDecimal` and Sure's `Money` type. The estimate due and payments use the display precision of the assessment currency. Threshold checks use the unrounded wealth and Nisab.

### Lunar year: Umm al-Qura calendar

A hawl is one Hijri year. For example, the hawl starting 13 Jumada al-Akhirah 1446 ends on 13 Jumada al-Akhirah 1447. Sure converts dates with the published **Umm al-Qura** month table for 1356–1500 AH (1937–2077), in `Zakat::HijriCalendar`. If the next year's month has only 29 days, an anniversary on day 30 moves to day 29.

**Calculated dates may differ from officially observed Hijri dates.** The council follows unity of moon sightings (وحدة المطالع), as decision 1/94/4, item 1 states. A month announced by sighting can start a day before or after the Umm al-Qura table, so the dates Sure shows for the start and end of a hawl are estimates. Sure does not let you correct them by hand. If your hawl ends close to the end of a month, check the officially announced date.

## How accounts are classified

Each account gets one status in `Zakat::AssetClassifier`:

- **Zakatable:** counted toward net wealth.
- **Deducted:** a liability you chose to deduct.
- **Exempt:** documented as not subject to Zakat.
- **Not deducted:** a liability you chose not to deduct.
- **Needs review:** your Zakat details are incomplete. Left out, and the estimate is marked incomplete.
- **Outside scope:** outside the calculation scope of this version. Sure makes no judgement either way.

Outside scope is **not** the same as exempt.

**Ownership is assumed.** Sure assumes you are the sole financial owner of every account you own in Sure, unless you mark it as shared in its Zakat details. An account with no Zakat details, or with ownership left blank, is treated as solely yours. The Zakat page states this assumption. Accounts owned by other family members are never included.

| Account | Status | Reason |
|---|---|---|
| Investment, crypto, vehicle | Outside scope | Not part of this version |
| Owned by another member | Outside scope | Not your account |
| Ownership marked shared | Outside scope | Shared ownership |
| Cash account | Zakatable | Money (`cash_nisab`) |
| Credit card | Deducted (full balance) by default | Your choice (`debt_deduction`) |
| Loan, other liability | Needs review until you choose; then Deducted or Not deducted | Your choice (`debt_deduction`) |
| Property without a purpose | Needs review | Purpose missing |
| Property: personal residence | Exempt | Personal residence (`property`) |
| Property: rental | Exempt | Property value; income counted as cash (`property`) |
| Property: resale | Zakatable | Trade goods (`property`) |
| Other asset that is not gold or silver | Needs review | Only gold and silver are included |
| Gold or silver without a purpose | Needs review | Purpose missing |
| Gold or silver missing acquisition date, weight or purity | Needs review | Cannot be valued day by day |
| Gold held for savings or trading | Zakatable | `gold` |
| Silver held for savings or trading | Zakatable | `precious_metals` |
| Gold or silver as personal jewellery | Exempt | `jewellery_exemption` |

Trade inventory, merchandise and other business assets are outside the calculation scope; there is no account type for them. Only property held for resale is included as a commercial asset.

## Zakat reminders

Sure checks once a day for opted-in users. The Overview shows an alert when a Hawl is expected to end in 30 or 7 days, wealth first comes within 10% above Nisab, a known drop below Nisab interrupts a Hawl, or a completed estimate is ready to review. Alerts appear once, and another Nisab warning can appear after wealth rises above that range and later returns to it. Missing data cannot trigger an interruption alert.

## Recording Zakat due and payments

Payment tracking is kept separate from hawl tracking. From an eligible transaction’s details, use **Apply to Zakat assessment** and choose the recorded Hawl. Sure uses the existing amount and date. Categories and tags remain optional and never credit an assessment automatically. You can still link an expense from the assessment or record a payment made outside Sure. Recording multiple payments keeps an accurate history. It does not create an installment plan or change when Zakat is due.

- **Completed hawls awaiting review.** Completed periods shown on the History & Payments tab are saved with your Zakat settings and stay visible until recorded. If corrected history shows that wealth fell below Nisab during a pending period, Sure removes that period from the review list. Missing data alone leaves the period available for review. Recording uses the current calculation for that exact period and asks you to review a changed estimate again. Recording it saves its completion date, net wealth, nisab and Zakat due (`ZakatAssessment`). A recorded amount never changes, even if later edits to your records change the recalculated estimate (the page shows the recalculated figure next to it when they differ) or a new hawl starts. A hawl with no amount (missing data on its completion day) cannot be recorded. Nor can a hawl whose period overlaps one you already recorded (possible only after past records are edited), so no months are counted twice.
- **Payments** (`ZakatPayment`) are recorded against a recorded hawl, in full or in part. The page shows the amount due, paid and remaining, and the payment history. There are two kinds:
  - **Linked expense:** an existing expense transaction in an account you own. Transfers, credit-card repayments, excluded entries and pending transactions are ineligible. Its amount and date are copied, converted to the Zakat currency with Sure's stored exchange rate. The money already left that account, so its balance already reflects the payment. An expense can be linked only once. When you no longer own the account, the linked entry details are hidden and the payment amount stays in your history. If the transaction is later deleted, the payment stays as a payment record.
  - **Payment record only:** an amount and date you enter. It changes no account balance. If the money left an account you track in Sure, add an expense transaction there and link it instead.
- **No double deduction.** Payments only reduce what remains due on their recorded hawl. They are never subtracted from zakatable wealth.

## The Zakat page

The page has three tabs, and a **Settings** dialog for the nisab basis. Settings also lists the fixed rules (rate, hawl length, personal-use jewellery not included, currency) and links to **Manage prices**, which shows the gold and silver prices in use today with their source and date, and lets you enter or delete local prices.

All amounts are shown in the family's base currency (Preferences). An account in another currency is converted with Sure's stored exchange rates, and its own balance is shown beside the converted value.

- **Overview:** the estimated Zakat and its status, the lunar hawl cycle (twelve Umm al-Qura months from the hawl's start, from the same calculation), the calculation (eligible assets − deducted debts = net × 2.5%), the nisab tracker, and a list of what needs your attention, each with a link to the form that resolves it. **View full breakdown** opens the line-by-line estimate, including the price per gram, its source and date for the nisab and each metal item.
- **Assets & Debts:** your accounts by category, with their totals and whether each is included, deducted or left out. **Add gold or silver** opens a short form (metal, name, weight, karat or purity, acquisition date, savings or personal-use jewellery). It shows the estimated market value from the latest dated price and creates the Other asset account and its Zakat details together, with that value as the balance. Without a price nothing is created. Other non-metal assets still use the generic Other asset form.
- **History & Payments:** completed hawls to review and record, and recorded Zakat with its payments.

## Pending verification

Sure does not implement these until a source is documented here:

- **Debt deduction details:** the exact boundaries of the installment period, and whether interest within an installment is deducted. Decision 2/95 does not define either, so Sure leaves the choice to you per liability.
- **Aggregation:** whether gold, silver, cash and trade goods are combined to reach the nisab. Sure combines them as a product choice until this is sourced.
- **Trade goods,** including property bought for resale: their hawl and valuation conditions.
- **Advance Zakat (ta'jil):** the conditions for paying early.

## Outside the MVP

- Investments and brokerage accounts.
- Cryptocurrency.
- Retirement accounts.
- Trade inventory, merchandise and other business assets.
- Shared ownership. An account marked shared is left out of the estimate.
- Separate hawls per asset or per deposit, and lot tracking.
- Changing the hawl end date by hand to match an announced moon sighting.
- Valuing overdue Zakat at the time it is paid. Sure records what each hawl's estimate was at its completion date, not what an unpaid amount is worth today.
- Any methodology other than the one above.

## Limitations

- An account counts from its first recorded balance in Sure. If you started tracking an account in Sure after you already held the money, the days before have no balance; confirm your hawl start date if that applies.
- A deleted account disappears from the history. Disable an account instead of deleting it to keep its history.
- Hijri dates follow the Umm al-Qura table and may differ by a day from announced dates.
- Market prices are international midpoint prices, not local dealer prices.
