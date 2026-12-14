# Income and expenses test map

The cases cover the [income and unified History requirements](../../docs/requirements.md#income-and-unified-history). Manual cases are marked **Not run**. Simulator and core test evidence is in the [implementation plan](../../docs/plan.md#income-and-unified-history).

| Requirement | Cases |
| --- | --- |
| Existing expenses and their data survive an in-place update | [TC-0068](integrations/TC-0068.md) |
| History shows a mixed timeline with signed rows, separate totals, and a monthly difference | [TC-0069](functional/TC-0069.md), [TC-0092](functional/TC-0092.md) |
| The History header switches calendar months, including empty ones. The list scrolls within the selected month | [TC-0093](gestures/TC-0093.md), [TC-0087](accessibility/TC-0087.md) |
| Select a year and month from the History header or jump to the current month | [TC-0144](functional/TC-0144.md) |
| Operation Type offers All, Expenses, and Income. History retains each selection's filters and the viewed month | [TC-0070](functional/TC-0070.md) |
| History indicates active filtering and offers a way to recover from empty results | [TC-0145](functional/TC-0145.md) |
| Analytics has its own Expenses and Income selector, keeps its period, and restores report filters per type | [TC-0071](functional/TC-0071.md), [TC-0072](functional/TC-0072.md) |
| Seven localized income categories with editable emoji and optional, user-created subcategories | [TC-0073](functional/TC-0073.md), [TC-0074](functional/TC-0074.md), [TC-0086](accessibility/TC-0086.md) |
| Plus uses Operation Type. Saving reveals the entry at its date, retaining All or switching a conflicting type | [TC-0075](functional/TC-0075.md), [TC-0076](functional/TC-0076.md) |
| A fresh icon launch opens All in the current month. A running session retains its selected month and operation type after backgrounding | [TC-0077](functional/TC-0077.md), [TC-0078](functional/TC-0078.md) |
| Demo badge opens Settings and highlights the switch for about two seconds | [TC-0079](functional/TC-0079.md) |
| Demo provides editable and regularly refreshed income and expense examples in an isolated ledger | [TC-0080](functional/TC-0080.md), [TC-0084](integrations/TC-0084.md), [TC-0101](functional/TC-0101.md) |
| Both Lock Screen widgets show daily amounts, open their forms, and reveal the saved operation under its type | [TC-0081](integrations/TC-0081.md), [TC-0082](integrations/TC-0082.md), [TC-0083](integrations/TC-0083.md), [TC-0084](integrations/TC-0084.md) |
| CSV and PDF match the visible report in either mode | [TC-0085](integrations/TC-0085.md) |
| Money Manager import routes mixed rows by operation type and handles repeat and legacy imports | [TC-0090](integrations/TC-0090.md), [TC-0091](integrations/TC-0091.md) |
| An expense swipe reveals Delete, and confirming removes the row | [TC-0102](gestures/TC-0102.md) |
| History search stays above the month and closes explicitly or dismisses only the keyboard on an outside tap | [TC-0103](gestures/TC-0103.md), [TC-0104](gestures/TC-0104.md) |
| The operation editor suggests saved notes next to Done and dismisses the keyboard on outside taps | [TC-0107](functional/TC-0107.md), [TC-0108](gestures/TC-0108.md), [TC-0109](functional/TC-0109.md) |
| All ten supported languages, including compact headers at large text sizes | [TC-0086](accessibility/TC-0086.md), [TC-0087](accessibility/TC-0087.md) |

## Shared ledger fixture

Use a fresh isolated personal ledger for each case unless it calls for an upgrade, Demo, or a signed iPhone. Use `EXPENSES_TEST_STORE` for simulator runs and a dedicated test installation or test ledger for physical-device runs. Set the reporting currency to USD. Use English unless a case selects another language. Use synthetic records and a controlled quote cache for rate-dependent cases.

**D** is today in the device calendar. **P** is the first day of the preceding calendar month. All amounts below are USD. Each fixture record has the displayed note as its unique identifier.

| Date | Local time | Type | Category | Payment method | Amount | Note |
| --- | --- | --- | --- | --- | ---: | --- |
| D | 15:00 | Expense | Clothing | Cash | 7 | Jacket check |
| D | 13:00 | Income | Salary | Transfer | 3,500 | Salary check |
| D | 11:00 | Expense | Food | Bank card | 13 | Lunch check |
| D | 09:00 | Income | Freelance | Cash | 700 | Freelance check |
| P | 12:00 | Expense | Food | Bank card | 9 | Prior lunch check |
| P | 09:00 | Income | Interest | Transfer | 40 | Prior interest check |

For D and its month, Expenses total **20 USD**, Income totals **4,200 USD**, and the difference is **4,180 USD**. The prior month has **9 USD** in expenses, **40 USD** in income, and a **31 USD** difference. Category and payment labels in the steps refer to their localized values. Table amounts specify the monetary value independently of currency formatting.

## Import and save notes

- The mixed-file import shows separate income and expense counts. The Russian-language XLSX format identifies the operation values and original amount and currency columns. The earlier expense flow and calendar coverage are in [TC-0011](integrations/TC-0011.md) and [TC-0059](integrations/TC-0059.md).
- The save flow clears the criteria that would hide the new operation. [TC-0076](functional/TC-0076.md) covers the reveal and retained criteria.
