# Zakat in Sure

Sure estimates zakat from the financial records you already keep. It tracks one aggregate **hawl** (lunar year) and applies a **2.5%** rate when the hawl completes at or above the **nisab** (minimum wealth threshold). The default threshold is the value of **85 g of pure gold**. You can choose **595 g of fine silver** instead.

This is an estimate under the method described here. For a religious ruling on your circumstances, consult a qualified scholar.

## What you need to provide

Turn on **Preview features** and **Zakat tracking** in **Settings → Preferences**. **Zakat Settings** lets you choose Gold or Silver and open **Manage prices**. The estimate uses your family's base currency and dated records in Sure.

| What you hold | What to enter | How Sure treats it |
|---|---|---|
| Cash and savings | Keep your bank and cash balances up to date. | Uses the latest dated balance on or before each calculation day. Overdrawn balances contribute zero. |
| Gold and silver | Use **Add gold or silver** or edit **Zakat details** on an Other Asset account. Provide weight, acquisition date, purpose, and either gold karat or silver purity per thousand. Supported gold karats are 24, 22, 21 (default), 18, 14 and 9. The quick-add form also asks for a name. | Savings and trading metals count from acquisition at their pure weight. Gold uses `weight × karat ÷ 24` and silver uses `weight × purity ÷ 1,000`. **Personal use** excludes jewellery. Choose it for permissible adornment within customary limits that is not held as savings. Sure relies on your classification and applies this rule automatically. |
| Property | Choose **Personal residence**, **Rental** or **Resale** and keep resale valuations dated. | Counts resale property at the latest dated valuation on or before each day. Personal residence and rental property values are excluded. Rent you retain counts through your cash balances. Confirm the resale value used on the completion date or enter an updated valuation before recording an assessment. |
| Debts | Choose **Full balance**, **A fixed amount** in the account currency, or **Do not deduct**. | Deducts the balance or caps your fixed amount at that day's outstanding balance. Credit cards default to full deduction. Loans and other liabilities require your choice. An available payment due date is for reference only. |

The quick-add metal form creates an Other Asset account and its Zakat details together. It uses the latest available price for the starting account value and requires a price to save. An older quote can appear there with a stale warning, while the daily Zakat calculation uses the stricter price rule below.

## How the estimate works

1. **Value each day.** Add eligible cash, metals and resale property, then subtract the selected debts before comparing against that day's nisab. Sure uses stored account exchange rates on or before the calculation day. For example, ₪48,000 in included assets less ₪8,000 in selected debts leaves ₪40,000. If the gold price is ₪400/g, the gold nisab is ₪34,000. An eligible completion at that net wealth yields a ₪1,000 estimate.
2. **Track continuity.** The hawl starts when known net wealth meets or exceeds nisab. A known drop below nisab ends it, and reaching nisab again starts a new hawl. Sure checks daily records. It uses the same aggregate hawl for eligible wealth acquired during the year. At a successful completion the next hawl starts on that date.
3. **Use one Hijri year.** The [Umm al-Qura calendar table](../app/models/zakat/hijri_calendar.rb) covers 1356–1500 AH. The anniversary falls on the same Hijri month and day, with day 30 moving to day 29 if the target month is shorter. Observed dates may differ and the app offers no manual override of the anniversary.
4. **Review missing data.** Missing valuations, balances, prices or required FX can create a gap. A gap cannot start a hawl or establish a drop below nisab. A running hawl carries on with continuity unverified. You must confirm continuity across gaps before recording, and a completion-day gap prevents recording an amount until the required data is available. Accounts with incomplete Zakat details are omitted and flagged for review.
5. **Confirm an earlier start if offered.** If the current hawl starts after missing history, Sure may let you enter an earlier date. The accepted date must be after the last known drop and less than one Hijri year before the first usable day. A confirmation cannot override a documented interruption or supply a missing completion-day value.

The scan starts two Hijri years back or one calendar year before the earliest stored nisab price, whichever is earlier, bounded by the supported calendar. **Overview** shows the current estimate, hawl and readiness warnings. **View full breakdown** shows included amounts, exclusions and the prices and dated valuations used. The UI rounds most summary amounts to whole units. Threshold checks use unrounded values, and amounts saved for assessments and payments use the assessment currency's precision.

## Metal prices and exchange rates

- **Manage prices** accepts the price per gram of pure metal, in the family currency, for a specific date. For that exact date the manual price takes priority. Otherwise the estimate uses the latest market quote dated no later than the calculation day and no more than three days old. A later quote never fills an earlier day. Market quotes are international midpoint prices. Use a dated local price if your assessment should reflect a local dealer's price.
- The daily importer runs at **00:30 UTC** with `METALPRICE_API_KEY`. It stores gold and silver quotes as XAU→USD and XAG→USD exchange-rate rows per troy ounce (31.1034768 g). Sure converts the quote using stored USD exchange rates on or before the quote date. A non-USD family may also need the regular FX provider to populate those rates. Without an API key, manually entered prices remain available.
- The importer checks for gaps within 29 days through yesterday. It requests at most five days for one metal at a time and makes at most three requests per scheduled run, including one optional older-gap request. That is at most 93 requests in a 31-day month for one daily schedule, against the provider's 100-request free allowance. Historical coverage builds over time. Provider failures can leave gaps. The free plan is for non-commercial use and requires attribution, shown in **Manage prices**. [API documentation](https://metalpriceapi.com/documentation) · [Pricing](https://metalpriceapi.com/pricing)

## What Sure saves

| Record | What is stored |
|---|---|
| **User preferences** | Zakat opt-in, nisab basis, any confirmed hawl start, completed periods awaiting review, and reminder state. |
| **Account Zakat details** | Ownership, purpose, metal weight, karat or purity, acquisition date, and any debt deduction choice and amount. Existing accounts, entries and dated balances remain the calculation inputs. |
| **Prices** | Family-specific manual prices indexed by metal, currency and date, and imported metal prices in exchange-rate storage. |
| **Assessments and payments** | A recorded hawl's start, completion, net wealth, nisab, amount due and currency. Each payment stores the amount, currency, date, optional note and optional link to an expense. |

**History & Payments** separates completed estimates awaiting review from recorded assessments. Sure recomputes estimates from current records. A known below-nisab day can remove a pending period after a historical correction. Missing data alone cannot. Recording revalidates the period and amount, asks for any required confirmations, and rejects periods that overlap a recorded assessment. The recorded amount stays fixed after later edits.

Payments can be recorded separately or linked from an existing expense using **Apply to Zakat assessment**. The linked entry must be an eligible expense in an account you own. Pending, excluded and future entries, transfers and credit-card repayments are ineligible. A link copies the expense date and amount, uses historical FX if needed and can be made only once per expense. The original expense already affects the balance. Linking or creating a payment-only record updates the paid and remaining totals without moving money. Multiple records track actual payments. Categories and tags do not create links automatically.

**Overview** also shows one-time alerts from the daily check for opted-in users. The check looks for the dates 30 and 7 days before expected completion, first entry into the range above nisab and within 10% of it, a confirmed interruption, and a completed estimate available for review. The proximity warning can recur after recovery and a new approach. Gaps cannot trigger an interruption alert. Alerts appear in the app on the next Overview visit.

## Religious sources and product assumptions

The sources below explain the religious rules used as inputs. Sure applies its own product choices for daily balance checks, aggregation, incomplete history, and account-level defaults.

| Rule | Reference |
|---|---|
| **Gold nisab** | Palestinian Supreme Fatwa Council, [published decision on the nisab for money](https://www.darifta.ps/majles/show.php?id=138#page=2). |
| **Silver nisab** | Palestinian Dar Al-Ifta, [*Israa*, issue 116, printed p. 55](https://www.darifta.ps/israamagazine/116/116/files/israa-116.pdf#page=56). |
| **2.5% rate** | Palestinian Dar Al-Ifta, [ruling on money discovered later, *Israa*, issue 182](https://www.darifta.ps/israamagazine/182/israa182.pdf#page=64). |
| **Continuity of nisab through the hawl** | Al-Nawawi, [*al-Majmuʿ Sharh al-Muhadhdhab*, vol. 6, pp. 19–20](https://ablibrary.net/book_content/b/3952/19?lang=ar). |
| **Residential, rental and resale property** | Palestinian Dar Al-Ifta, [*Fatawa*, vol. 6, pp. 66–67](https://darifta.ps/press/fatawa6/fatawa6.pdf#page=66). |
| **Metals held for savings or trade** | Palestinian Dar Al-Ifta, [*Fatawa*, vol. 6, p. 65](https://darifta.ps/press/fatawa6/fatawa6.pdf#page=65), and [*Israa*, issue 159, discussion of jewellery and savings](https://www.darifta.ps/israamagazine/159/159.pdf#page=67). |
| **Qualifying personal jewellery** | Palestinian Dar Al-Ifta, [Zakat booklet, jewellery ruling](https://darifta.ps/press/zakah/zaka.pdf#page=40). |
| **Eligible debts and annual installments** | Palestinian Supreme Fatwa Council, [decision on deferred debts and zakat](https://www.darifta.ps/majles/show.php?id=189#page=1). Sure leaves the eligible amount to the user, including which installments and interest, if any, they consider eligible. |

## Known limits

- Sure assumes accounts you own in the app are wholly yours unless marked shared. Shared accounts and accounts owned by other household members are excluded. Sure does not allocate fractional ownership.
- Aggregating assets and newly acquired wealth under one hawl is an MVP choice. Sure does not track an individual holding period for each deposit or capture intraday fluctuations between dated balances. There is one calculation method, with no school or country selector, no separate trade-goods rules, no early-payment eligibility advice, and no revaluation of overdue zakat.
- Investments, brokerage and retirement accounts, crypto, vehicles, trade inventory, merchandise and other business assets are outside the estimate. Exclusion from the feature's scope does not establish religious exemption.
- History is limited by the balances, valuations, prices and exchange rates Sure has. Disabling a sold or closed account preserves its earlier contribution and stops counting it from the disable date. Deleting it removes its contribution from recalculated history.
- Sure records payments made elsewhere. It has no payment gateway, recipient eligibility check, installment plan, or Zakat email or push notifications.
