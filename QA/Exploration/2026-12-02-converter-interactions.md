# Converter interaction exploration

## Charter

Explore the Converter with isolated ledgers, short and nine-currency lists, simulator touch gestures, and the decimal keyboard to discover where navigation, editing, scrolling, and reordering interfere with one another.

## Environment

2026-12-02. iPhone 17e Simulator, iOS 26.5. Use synthetic test stores and quotes. Compare the standard Purple appearance and a long list at an accessibility text size. Use native XCUITest touch events and simulator captures as observation tools.

## Session log

| Time (ICT) | Tag | Observation |
| --- | --- | --- |
| 22:11 | NOTE | User evidence shows a filled selection rectangle and reports the ninth row under the navigation controls. The first probe compares a short-list edit and reorder with a nine-row native scroll. |
| 22:12 | BUG | Baseline at Accessibility Medium. With nine saved currencies, six vertical swipes left THB absent from the accessible list, and its amount could not be reached. The short-list test passed keyboard dismissal, reorder, deletion, and restoration on the same build. |
| 22:14 | NOTE | The first native gesture change let nine rows scroll and allowed editing THB, but the short-list reorder assertion failed. Retest both directions of the gesture change before closing BUG-0039. |
| 22:15 | NOTE | The Purple capture shows accent text on the same row background and the system Done checkmark above the keypad. The lower selection handle is clipped at the row edge, which prompted a follow-up visual check with the editing row outside the swipe clipping. |
| 22:16 | NOTE | The de-DE boundary probe converted 20,07 EUR to 25,09 USD. Removing both favorites and relaunching restored an empty list. Searching by name found Japanese Yen for the first added row. |
| 22:16 | NOTE | At Accessibility Medium, THB at the bottom was editable with nine favorites. Zero was retained after Done and a round trip through Settings. The keyboard stayed dismissed on return. |
| 22:18 | NOTE | Video showed the lifted JPY row tracking a slow drag and the insertion line moving to the target. This SwiftUI recognizer variant still blocked ordinary vertical scrolling in the nine-row probe, even with the explicit scroll lock removed. |
| 22:20 | NOTE | Switching from EUR to USD while the keypad was open selected the displayed 16.71 USD. Replacing it with 2 updated EUR to 1.60. Canceling Add Currency kept the entered value. |
| 22:25 | NOTE | Both maintained gesture checks passed together after moving the currency rows into a native scroll viewport and attaching the hold recognizer to that viewport. THB scrolled fully above the tab bar and could be edited. Recorded frames show the JPY copy under the moving touch, the insertion line shifting, and the list reordering on release. [TC-0125](../TestCases/gestures/TC-0125.md) |
| 22:26 | BUG | In the Purple capture, the lower selection handle is still cut at the trailing text edge. An inset shifted the amount but produced the same clipping, so the inset was discarded. Typing still replaces the full selected amount. [BUG-0040](../README.md#closed-regressions) |
| 22:30 | NOTE | The exact final code passed both maintained converter tests on the dedicated simulator, including the viewport guard and the field alignment without the experimental inset. Debug and unsigned Release passed the 13-language bundle and iOS 26.0 minimum checks. |
| 22:40 | NOTE | All four exploratory XCUITest probes passed. At the bottom of the nine-row list, THB moved above CNY. Releasing a second drag over the tab bar preserved that order. The full run passed 58 maintained tests plus the four probes. The dedicated simulator and its runner clones were shut down afterward. |

## Debrief

- **Covered:** Nine favorites at Accessibility Medium, editing the last visible row, native drag feedback, reordering near the bottom, dropping outside the viewport, swipe deletion, retaining zero, direct currency changes while the keypad is open, canceling currency addition, decimal comma input, and empty-list restoration.
- **Partially covered:** Appearance. The Purple theme and standard system appearance were exercised on one simulator size. The complete language and appearance matrix is still manual.
- **Unexplored:** Physical-device touch feedback, VoiceOver speech, very long lists, network outages, and live iCloud sync.
- **Findings:** One high-severity reachability defect reproduced and fixed as [BUG-0039](../README.md#closed-regressions), guarded by [TC-0125](../TestCases/gestures/TC-0125.md). One low-severity selection handle defect was fixed in a follow-up and verified with the Purple screenshot for [TC-0120](../TestCases/functional/TC-0120.md).
