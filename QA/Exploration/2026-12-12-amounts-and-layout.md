# Amounts and layout exploration, 2026-12-12

Explore how amounts survive editing, conversion, filtering and aggregation. Compare rendered rows, summaries and controls on the compact iPhone at standard and maximum text sizes using isolated synthetic ledgers.

## Setup and arithmetic controls

Finston 1.0 (1), Debug. The iPhone 17e simulator runs iOS 26.5 (23F77). It was shut down before the session. UI tests use a fresh store UUID. Exchange-rate checks use the fixture's stored rates.

| Input | Independent expected result |
| --- | --- |
| 60 THB and 360 THB at 0.03 USD/THB, plus 10 USD and a row without a quote | 1.80 + 10.80 + 10.00 = 22.60 USD, partial |
| Same ledger at 0.025 EUR/THB and 0.9 EUR/USD | 1.50 + 9.00 + 9.00 = 19.50 EUR, partial |
| Expenses of 13 and 7, then a category filter matching only 7 | Day and month both change from 20 to 7 and return to 20 on reset |
| 18 operations at 2 USD in one category | Analytics total 36.00 USD, category share 100% |
| 0.50 USD at 0.8 EUR/USD with the German decimal separator | 0,40 EUR |

**Pass.** An additional host-side probe passed five amounts through the compiled FinstonCore report and rate APIs in each of three currencies. Inputs were 0.0049, 0.005, 1.015, 10.5005 and 123456789012345.67. Independent Python Decimal calculations rounded each operation half-up to the currency's minor unit before summing. Report total, daily bucket, category slice and spending total all equalled 123456789012358 JPY, 123456789012357.20 USD and 123456789012357.196 KWD respectively. The regular FinstonCore suite also passed all 60 tests.

## Simulator observations

**Pass.** All six selected regression tests passed. The simulator matched each arithmetic control above. Saving, reopening and relaunching preserved the editor value 1.123456789012345678901. The converter accepted a decimal comma and backspace. Analytics opened category details and interval History and restored the selected trend row on return.

**Fail.** An additional UI exercise saved 1.005 and 1.015 USD. The displayed expense magnitudes were 1.00 and 1.02. Their day and month totals were 2.03. Adding 123456789012345.67 USD produced the expected total of 123456789012347.70 in History and Analytics. The discrepancy is visible with just the first operation. [BUG-0056](../TestCases/functional/TC-0158.md) · [Screenshot](2026-12-12-amounts/half-cent.jpg)

**Pass for the sampled layouts.** At standard text size, the original THB amounts and secondary USD amounts share a right edge across the rows. The missing-rate message fits beneath its original amount. With the 15-digit amount, the month summary switches to stacked figures, the row amount fits on one line and Analytics shows the complete total. At maximum Dynamic Type, the Russian amount wraps as “−123 456 / 789 012 / 345,67 / USD”. The decimal fraction stays together and the row fits between the month selector and the Add button after scrolling. The English trend screenshot shows dates and amounts aligned to the same left edge. [Converted rows](2026-12-12-amounts/converted-rows.jpg) · [Russian maximum text size](2026-12-12-amounts/russian-large-amount.jpg)

The session sampled History, entry/editing, Analytics, report currency selection and Converter. It used simulated devices and synthetic data. Physical hardware, live rate services, iCloud, import and export UI, and the widget interface were outside this session.

**Independent reproduction, 2026-12-13.** A fresh isolated ledger reproduced the issue for 2.025 USD. History displayed 2.02 in the row and 2.03 in the day total. Adding 2.035 USD displayed a second row of 2.04 and a day total of 4.07. The final simulator inventory showed the reused iPhone 17e shut down.
