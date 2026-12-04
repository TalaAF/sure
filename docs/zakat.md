# Zakat in Sure

Sure estimates Zakat from your own financial records. It follows one methodology: the **Shafi'i school, with the rulings of Dar Al-Ifta Palestine** wherever those rulings are documented below.

Every figure Sure shows is an **estimate**. It is not a fatwa and not a confirmed religious obligation. When data Sure needs is missing, it says the amount cannot be determined rather than showing a definitive figure.

The feature is in preview. Turn on preview features, then switch on **Zakat tracking** in Settings → Preferences.

## Sources

| Key | Source | Used for |
|---|---|---|
| `cash_nisab` | Supreme Fatwa Council of Palestine, decision 1/94/4, 2 Rajab 1415 AH / 22 December 1994, item 6, "نصاب زكاة المال". [darifta.ps #310](https://www.darifta.ps/majles/show.php?id=310) | Nisab for cash |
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

**Silver benchmark (alternative).** On the Zakat page you can switch the nisab to 595 g of fine silver. This is an alternative estimation benchmark only. The official Palestinian cash nisab is the gold one, and gold is the default. Decision 1/94/4 gives the silver nisab as 200 dirham. The 595 g figure is the common gram conversion of 200 dirham; it has no documented source here yet. The choice is saved per user as `zakat_nisab_basis`.

### Nisab must be held for the whole hawl

In the Shafi'i school (with the Maliki and Hanbali schools and the majority), the nisab must exist **throughout** the lunar year:

> يشترط في المال الذي تجب الزكاة في عينه ويعتبر فيه الحول وجود النصاب في جميع الحول

> فإن نقص النصاب في لحظة من الحول انقطع الحول، فإن كمل بعد ذلك استؤنف الحول من حين يكمل النصاب

If wealth drops below the nisab at any moment, the hawl breaks. A new hawl starts when the nisab is complete again.

**How Sure applies it:** Sure checks the lowest daily total of your eligible cash across the lunar year, using the daily balances it already records. It does not track how long each individual deposit has been held. So the result is an **estimate of continuous-nisab eligibility**. It does not confirm that every part of the balance has completed a full hawl.

### Debts are deducted before the nisab is assessed

> يحسم مجموع القسط السنوي من ماله الزكوي

The total of the annual installment is deducted from zakatable wealth. Debts that are currently payable and eligible annual installments are deducted **before** the nisab is assessed. Installments deferred beyond the current hawl are not deducted.

The ruling does not define the exact boundaries of the installment period or how interest is treated. Those stay pending (see below), and Sure applies no debt deduction until they are settled.

### Property

From *Fatawa* vol. 6, pp. 66–67:

- **Personal residence:** exempt.
- **Rental property:** the property's value is exempt. Rental income you keep is assessed through the cash balances it is held in, so it is never counted twice.
- **Property held for resale (trade goods):** zakatable, at its market value at the end of the hawl.

### Gold and silver

- Gold held for savings or trading is zakatable, subject to nisab and hawl (*Fatawa* vol. 6, p. 65).
- Gold and silver held for savings or trading are zakatable, unlike qualifying personal jewellery (*Israa* 159, p. 65).
- **Personal jewellery is exempt** when all three conditions hold (Zakah booklet, p. 40):
  1. It is worn for permissible personal adornment.
  2. It is within customary limits.
  3. It is not kept as savings.

  In Zakat details, choose "Personal use (jewellery worn for adornment)" only when all three hold. Otherwise choose "Savings".

### Gold and silver prices

Sure values gold and silver by their **pure** weight:

- Gold: weight × karat ÷ 24, which gives the 24K equivalent.
- Silver: weight × purity ÷ 1000.

The 24K gold price also gives the cash nisab: 85 g × the price of one gram.

Prices are per gram of pure metal, in the family currency. For each date Sure uses the most recent price on or before it, from either source:

- **Market rate:** a stored XAU or XAG exchange rate, quoted per troy ounce (31.1034768 g).
- **Entered manually:** a dated price added on the Zakat page.

If both sources have a price on the same day, the market rate is used. Sure never uses a price dated after the day it is valuing. Every price is shown with its source, its date and how many days old it is. With no price at all, anything that depends on one is reported as missing data, not estimated.

Amounts are calculated with `BigDecimal` and Sure's `Money` type, never floating point.

### Lunar year: Umm al-Qura calendar

A hawl is one Hijri year. For example, the hawl starting 13 Jumada al-Akhirah 1446 ends on 13 Jumada al-Akhirah 1447. Sure converts dates with the published **Umm al-Qura** month table for 1356–1500 AH (1937–2077), in `Zakat::HijriCalendar`. If the next year's month has only 29 days, an anniversary on day 30 moves to day 29.

**Calculated dates may differ from officially observed Hijri dates.** The council follows unity of moon sightings (وحدة المطالع), as decision 1/94/4, item 1 states. A month announced by sighting can start a day before or after the Umm al-Qura table, so the dates Sure shows for the start and end of a hawl are estimates. Sure does not let you correct them by hand. If your hawl ends close to the end of a month, check the officially announced date.

## How accounts are classified

Each account gets one status in `Zakat::AssetClassifier`, and the estimate only adds up accounts marked zakatable:

- **Zakatable:** counted toward the estimate under a documented rule.
- **Exempt:** documented as not subject to Zakat.
- **Needs review:** your Zakat details are incomplete, or the ruling that would decide the account is not documented yet.
- **Unsupported:** outside the MVP. Sure makes no judgement either way.

Unsupported is not the same as exempt.

| Account | Status | Reason |
|---|---|---|
| Investment, crypto | Unsupported | Outside the MVP |
| Owned by another member | Unsupported | Not your account |
| Ownership marked shared | Unsupported | Shared ownership |
| Ownership not confirmed | Needs review | Confirm sole ownership in Zakat details |
| Cash account, sole owner | Zakatable | Money (`cash_nisab`) |
| Loan, credit card, other liability | Needs review | Installment period and interest treatment pending (`debt_deduction`) |
| Property without a purpose | Needs review | Purpose missing |
| Property: personal residence | Exempt | Personal residence (`property`) |
| Property: rental | Exempt | Property value; income counted as cash (`property`) |
| Property: resale | Zakatable | Trade goods (`property`) |
| Other asset that is not gold or silver | Needs review | No supported treatment |
| Gold or silver without a purpose | Needs review | Purpose missing |
| Gold held for savings or trading | Zakatable | `gold` |
| Silver held for savings or trading | Zakatable | `precious_metals` |
| Gold or silver as personal jewellery | Exempt | `jewellery_exemption` |
| Vehicle | Unsupported | Its purpose is not tracked |

Classification only decides the status. Valuation, nisab, hawl and the calculation are separate steps. For example, a zakatable resale property is only counted once its market value at the end of the hawl is known, and the rules for combining assets to reach the nisab are still pending.

Acquisition dates are optional. Where a hawl assessment needs one, a missing date is reported as incomplete information.

## Differences between the Shafi'i school and the Palestinian rulings

| Topic | Classical Shafi'i | Dar Al-Ifta Palestine | Sure |
|---|---|---|---|
| Nisab for money | Separate nisabs for gold (20 mithqal) and silver (200 dirham). Paper money is not addressed in classical texts. | Gold nisab for paper currency, 85 g of 24K (#310) | Palestinian ruling |
| Continuity of nisab | Throughout the hawl (al-Majmu'). Abu Hanifa: start and end of the hawl only. | Not stated in the sources above | Shafi'i rule |
| Debts | Pending | Payable debts and the annual installment are deducted before the nisab; deferred installments are not (decision 2/95) | Palestinian ruling, applied once the details below are settled |

## Pending verification

Sure does not implement these until a source is documented here:

- **Debt deduction details:** the exact boundaries of the installment period, and whether interest within an installment is deducted. Decision 2/95 does not define either.
- **Silver nisab in grams:** a source for converting 200 dirham to 595 g. Until then, silver is offered only as an alternative benchmark.
- **Aggregation:** whether gold, silver, cash and trade goods are combined to reach the nisab.
- **Trade goods,** including property bought for resale: their hawl and valuation conditions.
- **Advance Zakat (ta'jil):** the conditions for paying early.

## Outside the MVP

- Investments and brokerage accounts.
- Cryptocurrency.
- Retirement accounts.
- Shared ownership. An account counts only after you confirm you are its sole owner.
- Changing the hawl end date by hand to match an announced moon sighting.
- Any methodology other than the one above.
