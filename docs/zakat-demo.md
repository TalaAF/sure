# Palestine Zakat demo

Use this isolated development family for the hackathon. It has nine manual ILS accounts, dated local gold and silver prices, a completed Hawl to review, and a ₪400 expense ready to link. Preview features are enabled and Zakat tracking starts off.

## Preparation

Run `bin/rails demo_data:zakat` in the development environment with `ZAKAT_DEMO_PASSWORD` set to a private password. The login is `zakat-demo@example.test` unless you set `ZAKAT_DEMO_EMAIL`. The task adds one family and refuses to overwrite an existing user. Use a different demo email for a fresh rehearsal after recording the assessment. The example prices are for the demo.

## Walkthrough

1. **Activate Zakat.** Sign in as the demo user and open [Preferences → Zakat tracking](/settings/preferences#user_zakat_enabled). Show that **Zakat tracking** starts off. Turn it on, then open **Zakat** from the sidebar.
2. **Show the estimate.** **Overview** uses the family's ILS balances and the default Gold Nisab of **₪34,000**. The current wealth after debts is **₪39,600** and the current estimate is **₪990**.
3. **Show where the numbers come from.** Open **Assets & Debts**. Point out **Bank of Palestine**, **Arab Bank – Savings**, **Gold Savings – 21K**, and **Land for Sale**. **Gold Jewellery** and **Family Home** stay outside the estimate. **Car Loan** subtracts ₪6,000 from a ₪18,000 balance and **Personal Loan** subtracts ₪2,000. **View full breakdown** shows the valuation dates and prices.
4. **Review and record the completed Hawl.** Open **History & Payments → Review and record**. At completion, included assets were ₪48,000 and selected debts were ₪8,000, giving ₪40,000 and **₪1,000** estimated Zakat. Confirm the demo land valuation and record it.
5. **Link the existing payment.** Open **Bank of Palestine → Zakat donation** and choose **Apply to Zakat assessment**. Select the recorded Hawl. Back in **History & Payments**, show **Paid ₪400** and **Remaining ₪600**. The original expense already lowered the bank balance.
