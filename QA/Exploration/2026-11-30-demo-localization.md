# Charter

Explore Spendi's demo entry and navigation across language, text size, and appearance. Probe whether non-Gregorian regional calendars preserve the dates sent for historical exchange rates. Use isolated simulator stores and synthetic or public rate data.

# Session log

Started 2026-11-30 13:17 +07. Timebox one hour.

### Experiment E1

Hold the underlying date and currency pair constant. Compare Gregorian and Buddhist month bounds at the historical-rate boundary, then query the same public provider with both ranges.

### Observation O1

Using the same instant, leap month, Bangkok time zone, and USD/THB pair, the existing month bounds were 2024-02-01 through 2024-02-29 with the Gregorian calendar and 2567-02-01 through 2567-02-29 with the Buddhist calendar. The public Frankfurter endpoint returned HTTP 200 and 29 observations for 2024 and HTTP 422 with `invalid date` for 2567. The development probe compiled Spendi's unchanged Month.swift and executed the same bound calculation as ExchangeRatesClient.history.

### Bug reports

BUG-0015. Historical rates are unavailable with a Buddhist calendar. Select the Thai Buddhist calendar, open a closed February 2024 USD/THB period with no cached rates, and refresh the report. The expected request uses Gregorian dates for the same local month. The observed provider request used year 2567 and was rejected. See [observation O1](#observation-o1) and [TC-0051](../TestCases/integrations/TC-0051.md).

### Experiment E2

After pausing exploration to correct the date boundary, open the sample ledger from an empty personal History in light and dark appearance. Vary the initial Settings screen and Dynamic Type. Observe the enabled switch, the yellow History title chip, and whether adjacent controls are reachable.

### Observation O2

The corrective probe called the built SpendiCore exchange-rate client for both calendars in the Bangkok time zone. Both requests returned the same 29 observation dates, and the new automated test checks the Gregorian date bounds and leap day. The ledger's month keys remain based on its local calendar.

### Observation O3

On the iOS 26.2 dark simulator, the enabled switch was revealed, the chip reopened Settings, and Search and Filters remained tappable. However, the captured History screenshot showed only the play icon inside the gold pill. XCUITest still reported the accessibility label Demo mode. This disproved the assumption that the accessibility label established visible text.

### Bug report BUG-0016

Enable Demo mode and open the root History screen in dark appearance. The centered chip is expected to display a readable Demo mode label. The screenshot shows the play glyph alone. See [observation O3](#observation-o3) and [TC-0052](../TestCases/accessibility/TC-0052.md).

### Experiment E3

After correcting the rendering, rerun the same scenario in dark and light appearance. Compare the screenshot with the accessible chip frame and look for clipping beside Search and Filters.

### Observation O4

The final light and dark screenshots on the iPhone 17 Simulator visibly show both the play glyph and Demo mode in the History title. The chip fits between Search and Filters, opens Settings directly at the enabled switch, and retains the demo ledger. The Russian action reaches the enabled switch at maximum Dynamic Type. The eight added languages opened their localized History and expense editors on iOS 26.4. Auditing the Debug and Release bundles confirmed 236 app keys and eight widget keys in each of the ten languages.

### Findings summary

BUG-0015 and BUG-0016 were reproduced and corrected. The same production rate client returned 29 dates for both calendars. The visually verified title and its navigation are covered by [TC-0049](../TestCases/functional/TC-0049.md), [TC-0051](../TestCases/integrations/TC-0051.md), and [TC-0052](../TestCases/accessibility/TC-0052.md). Widget text was checked in the compiled bundle. This charter did not exercise the physical Lock Screen or review rendered PDFs in every locale.

Closed 2026-11-30 13:32 +07. The charter's calendar and navigation questions were answered. The regional amount-entry investigation has its own [session](2026-11-30-regional-amounts.md).
