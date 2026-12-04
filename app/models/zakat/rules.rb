# Verified Zakat rules for the Shafi'i school with Palestinian Dar Al-Ifta
# rulings. Only rules with a documented source belong here; everything else is
# listed under "Pending verification" in docs/zakat.md.
module Zakat::Rules
  # Supreme Fatwa Council of Palestine, decision 1/94/4 (2 Rajab 1415 AH /
  # 22 Dec 1994), item 6: paper currency uses the gold nisab of 20 mithqal at
  # 4.25 g each (85 g), priced per gram of 24-karat bullion in the local market.
  CASH_NISAB_GOLD_GRAMS = 85
  NISAB_GOLD_KARAT = 24

  # Dar Al-Ifta Palestine, fatwa #889: a quarter of a tenth (2.5%) for each
  # year in which the conditions for Zakat were met.
  RATE = BigDecimal("0.025")

  # Where each rule comes from, for the breakdown's source links.
  SOURCES = {
    rate: "https://www.darifta.ps/fatawa/showfatwa.php?subfatwa=حكم+زكاة+مال+تم+العثور+عليه+لاحقًا",
    # Cash nisab (above).
    cash_nisab: "https://www.darifta.ps/majles/show.php?id=310",
    # al-Nawawi, al-Majmu' 6/19-20: the nisab must be held for the whole hawl.
    # If it drops below at any moment the hawl breaks, and a new hawl starts
    # once the nisab is complete again.
    continuous_nisab: "https://ablibrary.net/book_content/b/3952/19?lang=ar",
    # Council decision 2/95 (23 Feb 2012): currently payable debts and the
    # annual installment are deducted before the nisab is assessed. Applied in
    # Task 7; the installment period and interest treatment are still pending.
    debt_deduction: "https://www.darifta.ps/majles/show.php?id=189"
  }.freeze
end
