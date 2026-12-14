# Unified History exploratory session

**Date:** 2026-12-01 · **Environment:** Debug build from December 1, iPhone 17e simulator on iOS 26.4 (23E5234a) · **Data:** isolated synthetic ledgers using `EXPENSES_TEST_STORE`

## Charter

Explore the unified History after the monthly summary alignment change with mixed operations, alternate months, and standard and maximum text sizes to find display defects, inaccessible records, and state that leaks between operation types.

## Session log

| Time (+07) | Tag | Area | Observation |
| --- | --- | --- | --- |
| 18:12 | NOTE | Month navigation and mixed totals | Two native vertical drags kept December selected. Previous Month visited November, an empty October, and September in order. The USD 50 income saved through the Income filter appeared alongside USD 36 of expenses in All. The summary difference was USD 14 and the label and amount columns matched the requested alignment. |
| 18:12 | BUG | Month label at maximum Dynamic Type | In English and Russian the rendered month label was shortened with an ellipsis and the year disappeared. The accessibility element still reported the complete string. Both arrows changed the month. The previous build's maximum-text screenshot shows the same truncation, so this predates the column alignment. [BUG-0028](../README.md#closed-regressions) |
| 18:14 | BUG | Future imported month | The production parser accepted both rows of a synthetic workbook and persisted the USD 123.45 income dated January 5, 2027. On the simulator, Next Month stayed disabled in December on two attempts with that ledger. The Income selection showed zero December rows. [BUG-0029](../README.md#closed-regressions) |
| 18:14 | NOTE | Filter state | The Food criterion in Expenses yielded USD 36. Income then showed its full USD 50. Switching back restored Food in Expenses. |
| 18:15 | BUG | Daily summary overlay at maximum Dynamic Type | With the same mixed month, the pinned day occupied y=527–820 pt while the tab bar started at y=761 pt. Three native drags changed the visible accessibility rows and moved the scrollbar. The daily summary stayed in place and covered the transaction text in both languages. [BUG-0030](../README.md#closed-regressions) |

## Debrief

- **Covered:** The mixed timeline, monthly column alignment at standard text size, signed amounts, totals, empty and populated month navigation, income saving, filter isolation, and visual max-text behavior in English and Russian.
- **Partially covered:** Money Manager future dates. The production parser and simulator History were exercised using their saved ledger boundary. The native Files picker and import preview were outside this probe.
- **Unexplored:** Physical-device layout, real VoiceOver output, actual Lock Screen widgets, and backdated saves through the editor.
- **Findings:** The session confirmed three defects, including one high-severity visual access issue and two medium-severity issues. The alignment held at standard size and the monthly figures stacked at maximum size.

## Retest

Appium on the same simulator and isolated ledgers reached the imported January salary, showed the complete month and year in English and Russian at maximum Dynamic Type, and scrolled the summaries away to reveal signed transaction amounts while the month selector remained visible. See [TC-0094](../TestCases/accessibility/TC-0094.md), [TC-0095](../TestCases/integrations/TC-0095.md), and [TC-0096](../TestCases/accessibility/TC-0096.md).
