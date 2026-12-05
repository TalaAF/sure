# Verified Zakat rules for the Shafi'i school with Palestinian Dar Al-Ifta
# rulings. Only rules with a documented source belong here; everything else is
# listed under "Pending verification" in docs/zakat.md.
module Zakat::Rules
  # Supreme Fatwa Council of Palestine, decision 1/94/4 (2 Rajab 1415 AH /
  # 22 Dec 1994), item 6: paper currency uses the gold nisab of 20 mithqal at
  # 4.25 g each (85 g), priced per gram of 24-karat bullion in the local market.
  CASH_NISAB_GOLD_GRAMS = 85
  NISAB_GOLD_KARAT = 24

  # Israa magazine 116, p. 55: 200 dirham at 2.975 g each (595 g). An
  # alternative benchmark only; the official Palestinian cash nisab is gold.
  SILVER_NISAB_GRAMS = 595
  NISAB_BASES = %w[gold silver].freeze

  # Dar Al-Ifta Palestine, fatwa #889: a quarter of a tenth (2.5%) for each
  # year in which the conditions for Zakat were met.
  RATE = BigDecimal("0.025")

  # Where each rule comes from, for the breakdown's source links.
  SOURCES = {
    rate: "https://www.darifta.ps/fatawa/showfatwa.php?subfatwa=حكم+زكاة+مال+تم+العثور+عليه+لاحقًا",
    # Cash nisab (above).
    cash_nisab: "https://www.darifta.ps/majles/show.php?id=310",
    # Silver nisab in grams (above).
    silver_nisab: "https://www.darifta.ps/israamagazine/116/116/files/israa-116.pdf#page=56",
    # al-Nawawi, al-Majmu' 6/19-20: the nisab must be held for the whole hawl.
    # If it drops below at any moment the hawl breaks, and a new hawl starts
    # once the nisab is complete again.
    continuous_nisab: "https://ablibrary.net/book_content/b/3952/19?lang=ar",
    # Fatawa vol. 6, pp. 66-67: a personal residence is exempt; a rental's
    # value is exempt and its kept income is assessed as cash; property held
    # for resale is zakatable at market value at the end of the hawl.
    property: "https://darifta.ps/press/fatawa6/fatawa6.pdf#page=66",
    # Fatawa vol. 6, p. 65: gold held for savings or trading is zakatable,
    # subject to nisab and hawl.
    gold: "https://darifta.ps/press/fatawa6/fatawa6.pdf#page=65",
    # Israa magazine 159, p. 65: gold and silver held for savings or trading
    # are zakatable, unlike qualifying personal jewellery.
    precious_metals: "https://www.darifta.ps/israamagazine/159/159.pdf#page=65",
    # Zakah booklet, p. 40: jewellery is exempt when worn for permissible
    # adornment, within customary limits, and not kept as savings.
    jewellery_exemption: "https://darifta.ps/press/zakah/zaka.pdf#page=40",
    # Council decision 2/95 (23 Feb 2012): currently payable debts and the
    # annual installment are deducted before the nisab is assessed. The
    # installment period and interest treatment are not defined, so the user
    # chooses what to deduct per liability (ZakatAssetProfile).
    debt_deduction: "https://www.darifta.ps/majles/show.php?id=189"
  }.freeze
end
