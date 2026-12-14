# Responsiveness transitions exploratory session

## Charter

Explore History, Converter, and Analytics after the responsiveness changes using native gestures, isolated ledgers, and offline fixtures. Look for stale results, incorrect scroll targets, changes lost across relaunch, and interruptions when alternating tabs, gestures, and sheets.

## Environment

- Debug candidate from the responsiveness iteration.
- Dedicated iPhone 17e Simulator on iOS 26.5. Each scenario uses an isolated test store.

## Session log

| Variation | Result |
| --- | --- |
| Enter a query with no matches, change the month, clear the query, and round-trip through Analytics. | Pass. The summary followed the selected month, clearing restored its rows, and the current-month total returned to 900 USD. |
| Drag a Converter favorite outside the viewport, then delete the active EUR source. | Pass. The outside drop kept the order. Editing to 5 EUR and deleting that source preserved 6.25 USD in the remaining favorite, including after relaunch. |
| Switch from annual Categories to Trend, leave Analytics and return, then select Month. | Pass. Trend and the annual total survived the tab switch. The monthly report displayed its own total and both chart modes. |
| Tap the pinned day over a scrolled operation row. | Fail. The covered 8 EUR expense opened. The same gesture reproduced in both builds. [TC-0146](../TestCases/gestures/TC-0146.md) |
| Save an expense while a nonmatching History query is active. | Fail on the optimized build. The query cleared and the total correctly increased by 4.33 USD. The pinned card covered the saved row. The pre-optimization build placed the same row below the card. [TC-0147](../TestCases/functional/TC-0147.md) |

The reused simulator intermittently failed to start WebDriverAgent with a SpringBoard preflight Busy error. The rerun used a fresh isolated simulator and a separate WebDriverAgent port.

## Debrief

- One new regression and one existing gesture defect were reproduced. Both have numbered regression cases.
- The apparent total mismatch in the first save attempt came from the fixture's suggested purchase currency. The corrected check verified the 173 UAH original amount, 4.33 USD conversion, and 904.33 USD monthly total.
- The owned simulators were shut down after the session. Physical-device behavior and frame timing were not exercised.

## Fix verification

On the fixed Debug build, Appium and XCUITest verified that the pinned summary consumes taps while allowing vertical scrolling, and that saving after an incompatible search reveals the operation below the summary. [TC-0146](../TestCases/gestures/TC-0146.md) · [TC-0147](../TestCases/functional/TC-0147.md)
