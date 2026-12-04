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

### Lunar year: Umm al-Qura calendar

A hawl is one Hijri year. For example, the hawl starting 13 Jumada al-Akhirah 1446 ends on 13 Jumada al-Akhirah 1447. Sure converts dates with the published **Umm al-Qura** month table for 1356–1500 AH (1937–2077), in `Zakat::HijriCalendar`. If the next year's month has only 29 days, an anniversary on day 30 moves to day 29.

**Calculated dates may differ from officially observed Hijri dates.** The council follows unity of moon sightings (وحدة المطالع), as decision 1/94/4, item 1 states. A month announced by sighting can start a day before or after the Umm al-Qura table, so the dates Sure shows for the start and end of a hawl are estimates. Sure does not let you correct them by hand. If your hawl ends close to the end of a month, check the officially announced date.

## Differences between the Shafi'i school and the Palestinian rulings

| Topic | Classical Shafi'i | Dar Al-Ifta Palestine | Sure |
|---|---|---|---|
| Nisab for money | Separate nisabs for gold (20 mithqal) and silver (200 dirham). Paper money is not addressed in classical texts. | Gold nisab for paper currency, 85 g of 24K (#310) | Palestinian ruling |
| Continuity of nisab | Throughout the hawl (al-Majmu'). Abu Hanifa: start and end of the hawl only. | Not stated in the sources above | Shafi'i rule |
| Debts | Pending | Payable debts and the annual installment are deducted before the nisab; deferred installments are not (decision 2/95) | Palestinian ruling, applied once the details below are settled |

## Pending verification

Sure does not implement these until a source is documented here:

- **Debt deduction details:** the exact boundaries of the installment period, and whether interest within an installment is deducted. Decision 2/95 does not define either.
- **Silver** nisab and purity rules.
- **Personal jewellery:** whether gold or silver worn as jewellery is zakatable.
- **Aggregation:** whether gold, silver and cash are combined to reach the nisab.
- **Trade goods,** including property bought for resale: their hawl and valuation conditions.
- **Advance Zakat (ta'jil):** the conditions for paying early.

## Outside the MVP

- Investments and brokerage accounts.
- Cryptocurrency.
- Retirement accounts.
- Shared ownership. An account counts only after you confirm you are its sole owner.
- Changing the hawl end date by hand to match an announced moon sighting.
- Any methodology other than the one above.
