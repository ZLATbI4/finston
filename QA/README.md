# QA

- [Test cases](TestCases/) are grouped by category.
- [Income and expenses test map](TestCases/income-and-expenses-draft.md) links the current cases and their shared fixture.
- [Currency Converter acceptance criteria](../docs/requirements.md#currency-converter) link the converter test cases.
- The shared currency picker cases cover [expense order](TestCases/functional/TC-0047.md), [flags](TestCases/functional/TC-0111.md), and [theme color](TestCases/functional/TC-0141.md).
- [Analytics report calculation and chart switching](TestCases/performance/TC-0142.md) uses the offline Money Manager periods fixture.
- [History month selection](TestCases/functional/TC-0144.md) and [empty result recovery](TestCases/functional/TC-0145.md) use the timeline months fixture.
- [Saved manual rate recovery](TestCases/integrations/TC-0139.md) covers the legacy month and destination conflict.
- [Dynamic Type acceptance criteria](../docs/requirements.md#dynamic-type-layouts-and-interactions) link the large-text layout, navigation, and gesture cases.
- [Open bugs](Bugs/) contains active defects. Keep the regression case after closing its bug.
- [Exploratory sessions](Exploration/) capture charters, observations, and confirmed findings.
- [AGENTS.md](../AGENTS.md#skills) lists the project's testing and design skills.

Next available TC is TC-0160. Next available BUG is BUG-0059.

## Exploring layout changes

Start with a question about the changed interaction. For example, “After I scroll Categories, does Remove still present its choices at the row I swiped?” Use an isolated ledger with enough synthetic rows to scroll.

1. Run the ordinary path on the compact iPhone. Pause before confirming. Capture the full screen immediately before opening and again once the presentation settles. Compare the initiating control, the presented content, and the screen edges. If the reported problem is a jump during animation, record the transition as well.
2. Move the same row from near the bottom to near the top by scrolling, then reopen the dialog. On a layout that presents a popover, its pointer should still lead to the selected row. It may switch sides to fit. For a system action sheet, check that its title and actions fit the available space and can be reached. Tap Cancel or dismiss, then open Remove on a different row and check which category the action affects.
3. Pick the next variation from what you saw. If the title nearly clips, try a used category with a long localized name and maximum Dynamic Type. If the position looks stale, cancel, change the scroll offset and reopen. Change one condition at a time so the observation can be reproduced.
4. In the [session notes](Exploration/), record the device, OS, language, text size, trigger position, expected and observed placement, and evidence. Mark visual placement as verified only after inspecting the rendered interaction. For a confirmed defect, follow the record rules below and add a focused regression assertion when the expected relationship can be measured reliably.

### Checking motion and responsiveness

Watch the changed interaction from the gesture through the last visible update. For category removal, keep the swiped row and a neighboring row in view. Watch the swipe close, the dialog appear, and Cancel return to the list. Look for a row snapping to another position, a dialog flashing at the top before settling, or scrolling that briefly stalls. Repeat once after first use and vary one relevant condition, such as a background refresh completing mid-gesture.

When something looks uneven, record the transition and note the gesture, the first visible response, and the moment the motion changes. Step through the recording to locate a jump. For content that should stay still, compare an identifiable element's position across the transition, as in the [Analytics chart regression](TestCases/performance/TC-0110.md). For a slow response, measure first use and repeat use separately, as in the [keypad case](TestCases/performance/TC-0135.md).

For a repeatable pause, profile the same gesture in Instruments on an iPhone when available. Align the hitch interval with SwiftUI view updates and main-thread work. For suspected redundant work, repeat the gesture with unchanged inputs and inspect which view or calculation ran, how often, and how much time it took. The [report calculation case](TestCases/performance/TC-0142.md) illustrates counting work with a signpost. Record the visible symptom and any measured cause separately. A repeated view update alone does not establish a dropped frame.

## Records and verification

- File test cases under `QA/TestCases/<category>/TC-XXXX.md` and active bugs under `QA/Bugs/<category>/BUG-XXXX.md`. Use the same ID in the heading and filename. The categories are accessibility, gestures, performance, functional, and integrations.
- Allocate the next unused four-digit TC and BUG IDs from the separate counters above. Keep allocated IDs. Each test case names the requirement or bug and includes preconditions, steps, expected results, and verification.
- Each confirmed bug records its environment, severity, reproduction, expected and observed behavior, evidence, and a relative link to its regression case. After verifying a fix, remove the open bug file and retain its ID, test case, and evidence under Closed regressions.
- Use Pass, Fail, Blocked, and Not run for verification. Record harness and environment failures in the run results. File product bugs for reproducible app behavior. Distinguish simulator, fixture, service, and physical-device evidence. Record two-iPhone iCloud sync separately from local merge tests.
- For exploratory work, start a charter in `QA/Exploration/`, vary one condition at a time where useful, and preserve observations and linked regressions. See the Agent guide for the upstream skill.
- Check accessibility labels, values, target sizes, Dynamic Type, and contrast. Use native touch events for gestures and verify conflicts and alternative controls. Use the XCUITest driver, accessibility selectors, and explicit waits for Appium. Record the build, device, sample, metrics, and simulator limits for performance.

## Run the native suite

Run the core suite from the project root.

    swift test --package-path Packages/FinstonCore

The core suite includes the [synthetic XLSX fixtures](../Packages/FinstonCore/Tests/FinstonCoreTests/Fixtures/). The expense workbook contains 3,168 rows across six original currencies, including 2,450 rows with subcategories, emoji, and a timestamped leap day. The mixed workbook contains three expenses and one income. To rerun with compatible local test workbooks, set one or both optional overrides.

    MONEY_MANAGER_FIXTURE=/path/to/expenses.xlsx \
      MONEY_MANAGER_MIXED_FIXTURE=/path/to/mixed.xlsx \
      swift test --package-path Packages/FinstonCore

For the category mapping UI cases, place the [synthetic workbook](Fixtures/Finston%20Mapping%20QA.xlsx) in Files → On My iPhone on the selected simulator before running. Keep its filename. Remove the staged QA copy after verification. [Mapping workflow](TestCases/integrations/TC-0154.md) · [Mapping layout](TestCases/accessibility/TC-0155.md)

Select an isolated iPhone simulator running iOS 26 or later. UI tests set `EXPENSES_TEST_STORE` to a separate UUID to preserve manual tester data.

    xcodebuild -project Finston.xcodeproj -scheme Finston \
      -destination 'platform=iOS Simulator,id=SIMULATOR_UUID' -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO test

To test maximum Dynamic Type, set the simulator content size to accessibility-extra-extra-extra-large with `simctl ui`, run `MobileQATests.testRussianExpenseAtLargeTextSize`, and restore the prior size.

Add or update automated coverage as features change. Choose the test scope using the [agent working rules](../AGENTS.md#working-rules). For focused runs, select core tests with `swift test --filter` or simulator tests with `xcodebuild test -only-testing:`. Record the checks run and their outcome in the implementation plan. Run cases that depend on a device setting in the corresponding configuration and report physical-device validation separately.

Use the bundle checks on the Debug and Release builds when verifying localization and deployment compatibility.

    python3 QA/check_localizations.py /path/to/Finston.app
    python3 QA/check_minimum_ios.py /path/to/Finston.app

### Synthetic Money Manager periods

The synthetic periods fixture generates 3,168 expenses across 30 months using six purchase currencies and three payment methods. It generates dates, amounts, category assignments, and notes. Its relative calendar months stay useful as the current date changes. It provides saved historical averages and a current-month override for USD reports, with rate requests disabled for this fixture.

Install a Debug build on a QA simulator and launch it with a new isolated store:

    SIMCTL_CHILD_EXPENSES_TEST_STORE=$(uuidgen) SIMCTL_CHILD_EXPENSES_TEST_SEED=money-manager-periods xcrun simctl launch SIMULATOR_UUID dev.expenses.tracker

For repeat launches into the same fixture, retain the generated store UUID and pass it again. The source workbook is needed only for the separate importer regression.

## Run Appium

Use Node.js 24 and an isolated npm directory with appium@4.0.2 and appium-xcuitest-driver@13.8.1. Start Appium from that directory with address 127.0.0.1 and port 4727. Install the Debug build on a QA simulator.

    python3 QA/appium_smoke.py --udid SIMULATOR_UUID --app /path/to/Finston.app

For the receipt scenario, make two synthetic images the newest items in the isolated simulator's Photos library and use --scenario receipts. Use --failure-source with a temporary file path to capture the native tree on a failing assertion.

## App Store release audit on 2026-12-06

All 46 core tests passed. All 74 XCUITest cases ran on isolated iPhone 17e simulators with iOS 26.5. Seventy-one passed on the first attempt. The Analytics export and large-history scroll cases passed on focused retest. The expense widget-link case reproduced its cold-launch keyboard failure on the focused rerun. All 10 selected tests passed on iPhone 18 Pro Simulator, iOS 27.2. Native Appium checks covered receipt persistence, the published-rate date, and the mixed workbook flow. [Audit and remaining gates](Exploration/2026-12-06-app-store-readiness.md) · [Open defects](Bugs/)

After the fixes on 2026-12-06, all 48 core and 74 simulator tests passed. Appium on iOS 27.2 also verified the published day, both report formats, temporary-file cleanup, and mixed-workbook wording. The iPhone Release archive and both bundles passed the minimum OS and 13-language checks. All five audit simulators used for the follow-up were verified shut down. [Closed regressions](#closed-regressions) · [Verification notes](../docs/plan.md#app-store-audit-fixes-on-2026-12-06)

## Finston rename verification on 2026-12-04

| Result | Environment | Evidence |
| --- | --- | --- |
| Pass | Debug simulator and unsigned iPhone Release builds | The app and widget use Finston across all 13 languages and declare iOS 26.0. The new local Swift package resolves in Xcode and all 45 core tests passed on macOS. [TC-0044](TestCases/functional/TC-0044.md) · [TC-0048](TestCases/integrations/TC-0048.md) |
| Pass | iPhone 17e Simulator, iOS 26.5, in-place update | History showed the same monthly total. The 3,168-expense ledger and attached receipt matched their earlier SHA-256 digests, and Finston loaded the saved Purple appearance. iOS offered to open both existing widget URLs in Finston. [TC-0044](TestCases/functional/TC-0044.md) |
| Pass | Full XCUITest suite on isolated iPhone 17e simulators, iOS 26.5 (23F77) | All 67 tests passed with zero skips and zero runtime warnings. The suite found the Finston Home Screen icon and opened both quick-entry editors. The dedicated simulator was verified shut down, and Xcode removed the three runner clones. [TC-0044](TestCases/functional/TC-0044.md) |
| Not run | Signed iPhone and App Store Connect | Physical-device verification and live listing changes. [Release verification](../docs/plan.md#publication-readiness-on-2026-12-08) |

## Ledger refactor regression on 2026-12-04

The complete native suite passed all 67 XCUITests on iPhone 17e Simulator with iOS 26.5, with zero skips or runtime warnings. All 45 core tests passed. Six additional tests passed on iPhone SE (3rd generation) at maximum Dynamic Type. Appium smoke, receipt persistence, and search with 3,168 operations passed. A separate upgrade preserved all 3,168 stored operation revisions byte for byte. The regression simulators were verified shut down and Xcode removed the three test clones.

The case-by-case record covers all 141 numbered cases, including 88 Pass, 39 Not run end to end, and 14 Blocked. [Regression evidence and remaining case steps](Exploration/2026-12-04-ledger-regression.md)

## Dynamic Type verification

| Result | Environment | Evidence |
| --- | --- | --- |
| Pass | iPhone 17e Simulator, iOS 26.5 | 59 XCUITests passed before the final layout adjustments. The core suite passed all 39 tests. |
| Pass | iPhone 17e Simulator, iOS 26.5, maximum accessibility size | Six focused XCUITests passed for Russian History and entry, report and manual-rate currency search, Analytics drill-down and return, and the ninth converter row and keypad. Captures show both Analytics mode labels in full and the History original and converted amounts in reading order. [TC-0126](TestCases/accessibility/TC-0126.md) · [TC-0129](TestCases/accessibility/TC-0129.md) · [TC-0133](TestCases/gestures/TC-0133.md) |
| Pass | iPhone 17e Simulator, iOS 26.5, default text size | Four focused XCUITests passed for History deletion, converter reordering and deletion, appearance, and interactive charts. |
| Pass | iPhone SE (3rd generation) Simulator, iOS 26.5 | Three checks passed at the first accessibility size for Russian History and entry and currency search. Two checks passed at the maximum size for History rows and Analytics drill-down and return. |
| Pass | Final editor build, iPhone SE (3rd generation) Simulator, iOS 26.5, 2026-12-03 | Three XCUITests passed after the heading change. The maximum-size Russian capture shows the full heading and toolbar actions. The other checks cover exact decimal editing and the keyboard bar at standard text size. Debug and unsigned Release audits passed for 13 languages and iOS 26.0. All dedicated simulators were shut down. [TC-0127](TestCases/accessibility/TC-0127.md) |
| Pass | Foundation formatting check | The wrapping code preserves the sign, locale-specific grouping, and decimal precision in representative English, Indonesian, and Russian strings. The visual IDR fixture is tracked separately. [TC-0099](TestCases/accessibility/TC-0099.md) |
| Not run | Physical iPhone and full localized visual matrix | Physical VoiceOver, the full manual case matrix, and visual long-IDR wrapping on the new layout. [Dynamic Type acceptance criteria](../docs/requirements.md#dynamic-type-layouts-and-interactions) |

## Prerelease verification on 2026-12-03

| Result | Environment | Evidence |
| --- | --- | --- |
| Pass | macOS and bundled synthetic workbooks | 41 core tests passed, including 3,168 imported expenses, repeat import, calendar-independent rates, and Japanese Trend boundaries. |
| Pass | iPhone 17e Simulator, iOS 26.5 | 62 XCUITests passed with zero skips and no runtime warnings in the full run. The updated Converter cold-quote test and new Japanese year-filter test passed on the final revision in a separate run. |
| Pass | iPhone SE (3rd generation), iOS 27.2 | Eight focused cases passed on the final app code. Four used dark appearance and maximum Dynamic Type. The others checked a stored rate across a calendar change, Japanese and Gregorian annual reports, and PDF and CSV exports. |
| Pass | iPhone 13 Simulator, iOS 26.2 | Release launched into Russian History with an empty local ledger. The existing income quick-entry URL opened the candidate. |
| Pass | iPhone Release archive and listing assets | Local development signature, privacy manifest, iOS 26.0 deployment floor, and 13 app and widget localizations verified. The 65 large screenshots, one medium screenshot, and 13 metadata sets passed format checks. |
| Blocked | App Store submission preparation and production CloudKit | Public privacy and support pages are unpublished. Local App Store export requires distribution profiles for both bundles. The archive has no production CloudKit container. |
| Not run | Physical iPhones | Production two-device sync and restore, device VoiceOver, and Lock Screen widget placement on the candidate. |

[Exploration and release decision](Exploration/2026-12-03-release-candidate.md) · [Release verification](../docs/plan.md#publication-readiness-on-2026-12-08)

## Manual rate recovery and currency picker verification

| Result | Environment | Evidence |
| --- | --- | --- |
| Pass | Core suite on macOS | All 43 tests passed, including rate recovery, exact decimal preservation, conflict handling, and independent expense and income ordering. [TC-0139](TestCases/integrations/TC-0139.md) · [TC-0047](TestCases/functional/TC-0047.md) |
| Pass | iPhone 17e Simulator and runner clones, iOS 26.5 | All 65 XCUITests on the rate recovery and flag revision passed with zero skips or reported runtime warnings. |
| Pass | iPhone 17e Simulator, iOS 26.5, final theme revision | Four focused tests passed for Dark and Purple picker appearance, purchase reranking, and income widget routing. Captured text and checkmark colors matched in both navigation paths. [TC-0141](TestCases/functional/TC-0141.md) |
| Pass | Debug and unsigned iPhone Release bundles | The app and embedded widget passed the 13-language resource audit and iOS 26.0 deployment check. |

The two dedicated simulators were verified shut down. The XCTest device set contained no remaining clones for these runs.

## Verification on 2026-12-02

| Result | Environment | Evidence |
| --- | --- | --- |
| Pass | Dedicated iPhone 17e simulator and runner clones, iOS 26.5 | 58 maintained XCUITests and four temporary exploratory probes passed. Both converter regressions passed again on the exact final code. All 39 core tests passed. The dedicated simulator and runner clones were shut down after verification. [Converter exploration](Exploration/2026-12-02-converter-interactions.md) |
| Pass | Isolated iPhone 17e simulator clones, iOS 26.5, and macOS core suite | All 57 XCUITests and 39 core tests passed. The converter tests verified reporting-currency defaults, a missing quote, exact arithmetic, reordering, swipe deletion, and persistence. Debug and unsigned Release passed the localization and deployment target audits. [Converter cases](../docs/requirements.md#currency-converter) |
| Pass | Final suggestions revision on isolated iPhone 17e simulators, iOS 26.5 | All 55 UI tests passed with zero skips and no runtime warnings. [TC-0109](TestCases/functional/TC-0109.md) · [TC-0108](TestCases/gestures/TC-0108.md) |
| Pass | Isolated iPhone 17e simulators, iOS 26.5 | All 55 XCUITests passed. A focused run and screenshots verified currency flags in the report and both manual-rate pickers, the USD checkmark, and the globe for XOF. [TC-0111](TestCases/functional/TC-0111.md) |
| Pass | Isolated iPhone 17e simulators, iOS 26.5 and 27.2 | Three focused tests on each OS verified the shared keyboard bar, suggestion selection, and outside taps. The Russian editor case passed at maximum Dynamic Type on iOS 27.2. [TC-0109](TestCases/functional/TC-0109.md) · [TC-0108](TestCases/gestures/TC-0108.md) |
| Blocked | Three concurrent command-line XCUITest launches for the suggestions fix | The runners stalled before starting any cases. Stopped those invocations and restarted through the app scheme. |
| Pass | iPhone 17e Simulator, iOS 26.5, and iPhone 18 Pro Simulator, iOS 27.2 | Both Analytics regressions passed on each simulator with synthetic quotes. The heading stayed in place during background refresh and when the first quote replaced the placeholders. The earlier full run was interrupted when the loading design changed. [TC-0110](TestCases/performance/TC-0110.md) |
| Pass | Isolated iPhone 17e simulators, iOS 26.5, and macOS core tests | All 52 UI tests passed, including note suggestions and outside taps in the editor. Xcode logged invalid-frame-dimension warnings. The core suite passed 34 tests and skipped three workbook cases. [TC-0107](TestCases/functional/TC-0107.md) · [TC-0108](TestCases/gestures/TC-0108.md) |
| Pass | Core suite on macOS, bundled synthetic XLSX fixtures | All 37 core tests passed with zero skips. The import suite covered all 3,168 expenses, repeat imports after a ledger round-trip, Gregorian date and fingerprint parity across calendars, and adding just the skipped income to a legacy expense-only ledger. [Workbook fixtures](../Packages/FinstonCore/Tests/FinstonCoreTests/Fixtures/) · [TC-0059](TestCases/integrations/TC-0059.md) · [TC-0091](TestCases/integrations/TC-0091.md) |
| Fail | Full XCUITest run on isolated iPhone 17e simulators, iOS 26.5, before the editor gesture fix | 51 of 52 tests passed. The outside-tap case failed. A separate run of the subsequent editor revision reproduced loss of tag focus and missing note suggestions. [TC-0108](TestCases/gestures/TC-0108.md) · [TC-0107](TestCases/functional/TC-0107.md) |
| Pass | Isolated iPhone 17e simulators, iOS 26.5, after the editor gesture fix | Seven focused cases passed for exact decimals, moving an edited operation across months, note suggestions, keyboard dismissal, note and tag search, Russian maximum Dynamic Type, and persistence after relaunch. Xcode still emitted the invalid-frame-dimension warning. [TC-0105](TestCases/functional/TC-0105.md) · [TC-0106](TestCases/functional/TC-0106.md) · [TC-0107](TestCases/functional/TC-0107.md) · [TC-0108](TestCases/gestures/TC-0108.md) |
| Pass | Isolated iPhone 17e and iPhone 17 Pro Max simulators, iOS 26.5, and Debug and unsigned iPhone Release bundles | All 48 UI tests passed. Polish, Turkish, and Mexican Spanish opened localized History, tabs, and expense entry. The screenshot run verified Demo totals in PLN, TRY, and MXN and produced 12 localized assets. Both bundles passed the 13-locale and iOS 26.0 minimum version checks. The full run logged invalid-frame-dimension warnings. [TC-0050](TestCases/functional/TC-0050.md) |
| Pass | Core suite on macOS, market localization revision | 33 tests passed. Three importer tests skipped because the workbook fixtures were unavailable. |
| Pass | iPhone 17e Simulator, iOS 26.4, in-place update after the rename | History reopened the same synthetic ledger with 3,168 expenses and the Purple theme. The ledger and a synthetic receipt matched their pre-update hashes. The original quick-entry URL scheme opened the renamed build. [TC-0044](TestCases/functional/TC-0044.md) |
| Pass | Debug simulator and unsigned iPhone Release builds | The new name appeared in all ten app and widget localizations. Both targets declared iOS 26.0. The build matched its predecessor's app and widget bundle IDs, App Group, URL registration, and alternate-icon identifiers. [TC-0044](TestCases/functional/TC-0044.md) · [TC-0048](TestCases/integrations/TC-0048.md) |
| Pass | Core suite on macOS with a Money Manager import | 35 tests passed, including date and duplicate-import regressions with the import workbook. The mixed-workbook case was skipped because its fixture was unavailable. |
| Pass | Full XCUITest suite on isolated iPhone 17e simulators, iOS 26.4 (23E5234a) | All 48 tests passed, including the renamed app's Home Screen icon and both widget quick-entry flows. Xcode logged invalid-frame-dimension warnings during the run. |
| Pass | iPhone 17e Simulator, iOS 26.4, History search keyboard | Tapping the selected month or the blank results area dismissed the keyboard. The query and matching row remained, and tapping the result opened the editor. [TC-0103](TestCases/gestures/TC-0103.md) |
| Pass | iPhone 17e Simulator, iOS 26.4, top History search panel | The panel opened above the month, remained stable during search, and closed with an empty or populated field. The original month and list returned. The Russian maximum Dynamic Type, outside-tap, note and tag search, and currency search cases passed. [TC-0104](TestCases/gestures/TC-0104.md) |
| Pass | iPhone 17e Simulator, iOS 26.4, source organization | Six focused XCUITests covered History search, swipe deletion, readable rows at maximum Dynamic Type, currency selection, income entry, and Analytics. All 36 core tests and the Release bundle checks passed. [Source layout](../AGENTS.md#source-layout) |

## Verification on 2026-12-01

| Result | Environment | Evidence |
| --- | --- | --- |
| Fail | iPhone 17e Simulator, iOS 26.4, unified History exploration | Confirmed month heading truncation and rows covered by the pinned daily summary at maximum Dynamic Type. An income accepted by the Money Manager parser could not be reached in its future month. [Session](Exploration/2026-12-01-unified-history.md) · [Closed regressions](#closed-regressions) |
| Pass | iPhone 17e Simulator, iOS 26.4, unified History retest | Appium replayed the same synthetic ledgers. The imported salary is reachable and the complete month heading and transaction rows are readable at maximum Dynamic Type in English and Russian. [Retest](Exploration/2026-12-01-unified-history.md#retest) |
| Pass | iPhone 17e Simulator, iOS 26.4, launch and currency regressions | Eight focused XCUITests passed. An old startup selection no longer controls a fresh launch, widget routing and resume passed, and BGN remains available on its existing expense while new-entry search offers IDR and omits BGN. Separate live simulator checks converted current and closed-month IDR records. [TC-0077](TestCases/functional/TC-0077.md) · [TC-0097](TestCases/integrations/TC-0097.md) · [TC-0098](TestCases/functional/TC-0098.md) |
| Pass | iPhone SE (3rd generation) Simulator, iOS 26.4, exact IDR layout | Appium screenshots verified the full IDR 1,234,567,890,123 income, signed rows, and Analytics total on a 375-point-wide device. Trend shows compact localized axis labels. Targeted checks for accessibility conversion, History scrolling, and interactive Trend also passed on iPhone 17e. [TC-0099](TestCases/accessibility/TC-0099.md) |
| Pass | iPhone 17e Simulator, iOS 26.4, Demo exchange rates | The baseline displayed unavailable conversions in current and closed months. The fixed build showed the expected IDR subtotals and preserved the selected reporting currency across relaunch. The separate personal and Demo isolation test passed. [TC-0100](TestCases/integrations/TC-0100.md) |
| Pass | iPhone 17e and iPhone SE simulators, iOS 26.4, rolling Demo samples | Four native tests passed. Fixed-date coverage verified a 36-day gap. An in-place update added prior-month fractional income and preserved 3,258 operation revisions and the reporting currency. The subsequent same-day launch preserved the ledger file. [TC-0101](TestCases/functional/TC-0101.md) |
| Pass | iPhone 17e Simulator, iOS 26.4, expense swipe action | Swipe revealed Delete and left both records intact. Cancel preserved the expense, and confirmation removed the selected row. Totals and relaunch agreed, tap-to-edit worked, and the three History scroll and presentation regressions passed. [TC-0102](TestCases/gestures/TC-0102.md) |
| Pass | Final UI suite on iOS 26.2 and 26.4 with an isolated export rerun | All 39 UI cases passed across the successful runs. Two test runners restarted after interrupted connections. An initial simulator IPC failure affected the export case. Its rerun opened both PDF and CSV share sheets. |
| Pass | Final Debug build on the dedicated Demo QA simulator | The app launched using the existing isolated QA ledger. |
| Pass | iOS 27.0 Simulator, including dark appearance, and iOS 27.2 Simulator (24B114) | The launcher screenshots on iOS 27.2 showed the Dracula artwork immediately after enabling Demo mode, after relaunch in Demo mode, and after returning to personal mode. Both focused iOS 27.2 XCUITests passed. [TC-0064](TestCases/functional/TC-0064.md) |
| Pass | Dracula PNG candidate, iOS 27.2 Simulator and iPhone app bundles | Both focused icon XCUITests passed. Four launcher screenshots showed Dracula, including immediately after selection with Demo mode off. Debug and Release iPhone bundles contain both file scales and the existing catalog entry. [TC-0067](TestCases/functional/TC-0067.md) |
| Pass | iOS 27.2 Simulator, simulated iOS 27.2.1 rule | All three focused XCUITests passed. Native Dracula reset to the blue primary icon and the Home Screen screenshot showed the blue artwork. The picker disabled Dracula under the rule, retained the red selection across relaunch, and allowed Dracula with the rule inactive. [TC-0088](TestCases/functional/TC-0088.md) |
| Pass | Purple rename on iOS 27.2 Simulator and signed iPhone build | Four focused XCUITests passed. All four Home Screen captures showed Purple. The old theme value resolved to Purple, the new theme persisted, and the bundle has matching labels in all ten languages. [TC-0089](TestCases/functional/TC-0089.md) |
| Fail | Physical iPhone, iOS 27.2.1 (24B156), earlier build | Selecting Dracula with Demo mode off produced a white Home Screen placeholder. The blue icon remained visible in both modes. The later PNG candidate also reproduced the placeholder. [BUG-0027](#closed-regressions) · [TC-0067](TestCases/functional/TC-0067.md) |
| Pass | Physical iPhone, iOS 27.2.1 (24B156), Purple build | Switching to Purple displayed the icon on the Home Screen. [BUG-0027](#closed-regressions) · [TC-0089](TestCases/functional/TC-0089.md) |

## Verification on 2026-11-30

| Result | Environment | Evidence |
| --- | --- | --- |
| Pass | Debug simulator and unsigned Release iPhone builds | The main app and embedded widget both declare a minimum of iOS 26.0. CoreSimulator on iOS 18.6 rejected the Debug build and required iOS 26.0. [TC-0046](TestCases/integrations/TC-0046.md) |
| Blocked | iPhone 17 Simulator, iOS 26.2 | 25 of 26 UI tests passed. LaunchServices could not present the icon confirmation because it failed to load its system UI bundle. [TC-0038](TestCases/functional/TC-0038.md) |
| Pass | iPhone Air Simulator, iOS 26.4 | Targeted tests switched and restored the seven native app icons and opened expense entry using the widget link from another tab. [TC-0038](TestCases/functional/TC-0038.md) · [TC-0043](TestCases/integrations/TC-0043.md) |
| Pass | Core tests with import workbook and iPhone Air Simulator, iOS 26.4 | All 20 core tests and both targeted currency-picker UI tests passed. Verified the global order, usage frequency, tie breaking, edits and deletions, and saving an expense in THB. [TC-0047](TestCases/functional/TC-0047.md) |
| Pass | Full XCUITest suite on iPhone Air Simulator, iOS 26.4 | All 28 tests passed, including expense persistence, both languages, alternate icons, the widget link, Demo mode, analytics, and both currency picker scenarios. |
| Pass | Core tests, unsigned iPhone Release build, and iOS 26.2 and 26.4 simulators | Built with SpendiCore and ran all 20 core tests and four focused XCUITests. The in-place upgrade retained a byte-identical 3,168-expense synthetic ledger and displayed it in History. The old quick-entry link still opened the editor. [TC-0044](TestCases/functional/TC-0044.md) |
| Pass | Xcode 27.2, iOS 26.4 Simulator, and physical iPhone | Xcode resolved the relocated Swift package and signed the app and embedded widget. A fresh unsigned Release build, 20 core tests with the workbook, and two focused simulator tests passed. Installation was verified on hardware. [TC-0048](TestCases/integrations/TC-0048.md) |
| Pass | First launch on the physical iPhone | A manual check confirmed that the development-signed build opened. |
| Pass | iOS 26.2 Simulator, light and dark | The title shows a visible Demo mode label and keeps Search and Filters reachable. Both shortcuts reveal the Settings switch, and the Russian action passed at maximum Dynamic Type. [TC-0049](TestCases/functional/TC-0049.md) · [TC-0052](TestCases/accessibility/TC-0052.md) |
| Pass | iOS 26.4 Simulator and compiled Debug and Release bundles | All eight new languages reached the localized History and expense editor. The app and widget each contain the expected keys in ten languages. [TC-0050](TestCases/functional/TC-0050.md) |
| Pass | 24 core tests, live Frankfurter request, and iOS 26.2 Simulator | The corrected client fetched the same 29 dates with both calendars. The German expense saved as 1234. Core cases covered Thai numerals, Indonesian grouping, invalid input, and manual rates. [TC-0051](TestCases/integrations/TC-0051.md) · [TC-0053](TestCases/functional/TC-0053.md) |
| Not run | Physical Lock Screen and per-language PDF review | Visual inspection of the translated widget on a phone and of rendered PDFs in all ten languages. [TC-0050](TestCases/functional/TC-0050.md) |
| Pass | Full XCUITest suite on isolated iOS 26.2 and 26.4 simulators | All 32 distinct cases passed on the final build. The 24 core tests and the unsigned iPhone Release build also passed. |
| Pass | 25 core tests with the Money Manager workbook, iOS 26.4 Simulator, and both build configurations | Verified 13 starter parents and 42 children, compatibility with legacy Health references, and Russian names and emoji for both new parents and their eight children. The Debug and Release localization audits covered ten languages. [TC-0054](TestCases/functional/TC-0054.md) |
| Pass | iOS 26.4 Simulator | Found Thai baht by name and saved an expense in THB. Verified matching by ISO code, order, empty results, and search in reporting and manual-rate pickers. The manual form retained EUR and GBP on return. [TC-0055](TestCases/functional/TC-0055.md) · [TC-0056](TestCases/functional/TC-0056.md) |
| Pass | Final app revision on isolated iOS 26.2 and 26.4 simulators | All 34 distinct XCUITests passed across the runs. The pie test was rerun with selection checked against the current chart, and the export test was rerun using a visible Health row in the expanded picker. Both PDF and CSV share sheets opened. |
| Pass | Native XCUITest on iOS 26.4 | Baseline failures measured a 54-point History summary shift and a 99-point currency search shift. Both cases passed with anchored fields, and report and manual-rate search still applied the chosen currencies. [TC-0057](TestCases/gestures/TC-0057.md) · [TC-0058](TestCases/gestures/TC-0058.md) |
| Pass | iOS 26.2 in-place simulator update, Debug and unsigned iPhone Release builds, and the core suite | That update retained the same app and widget identifiers and opened a byte-identical ledger from Spendi. The compiled app and widget passed the display-name and localization checks in all ten languages and declared iOS 26.0. All 25 core tests passed with the Money Manager workbook. [TC-0044](TestCases/functional/TC-0044.md) · [TC-0048](TestCases/integrations/TC-0048.md) |
| Pass | Full XCUITest suite on iOS 26.2 and 26.4, then focused checks on the final build | All 36 UI tests passed after the rename and inline search change. The first maximum-text run exposed a related empty-results shift in History. After retaining the last visible month, all six focused iOS 26.2 and 26.4 checks and all three maximum-text iOS 27.0 checks passed. Final checks included notes and tags, month scrolling, Demo entry, the existing widget URL, and the position of both search fields. [TC-0057](TestCases/gestures/TC-0057.md) · [TC-0058](TestCases/gestures/TC-0058.md) |
| Pass | iPhone Air iOS 26.4 and iPhone 18 Pro iOS 27.0 | Compared 40 images across the ten supported languages. The shorter Spanish and Romanian period labels fit and opened the date filters. Thai month and year navigation showed the correct Buddhist periods and synthetic totals. [Exploratory log](Exploration/2026-11-30-language-calendar-matrix.md) · [TC-0062](TestCases/accessibility/TC-0062.md) |
| Pass | Core suite with the import workbook | All 26 tests passed. Gregorian, Buddhist, and Japanese import runs all returned identical dates and matching fingerprints, zero skipped rows, and no additional expenses on repeat. [TC-0059](TestCases/integrations/TC-0059.md) |
| Pass | iOS 27.0 Simulator with isolated seeded cache and refresh disabled | After relaunch, the latest quote converted the current purchase and exposed the quote date. The unmatched foreign purchase was flagged. The historical average and override yielded 158 USD. [TC-0063](TestCases/integrations/TC-0063.md) |
| Fail | Calendar transition on iOS 27.0 and production date probes on macOS | Switching to Buddhist lost lookup of past-month saved rates with the same ledger. A Japanese era probe reconstructed April 2019 in April 2049. [BUG-0022 and BUG-0023](#closed-regressions) |
| Pass | Native UI regression and compiled Debug and Release audits | All 36 prior UI cases passed after the importer fix. The new Spanish and Romanian test passed with the final captions. Both bundles passed their localization and minimum iOS checks. |
| Pass | iOS 26.2, 26.4, and 27.0 simulators | Demo Settings shows the selected icon preview across relaunch. Screenshots show the same Dracula artwork in the iOS launcher before and after Demo activation. The launcher rerun ignored zero-size SpringBoard entries. All 38 UI cases passed across the runs. The 26-test core suite and both build audits also passed. [TC-0064](TestCases/functional/TC-0064.md) |
| Pass | iOS 26.4 and 27.0 simulators | A baseline category filter kept the monthly total at 20 USD while the daily total showed 7 USD. The corrected simulator run showed 7 USD for both totals and restored 20 USD after clearing the filter. [TC-0065](TestCases/functional/TC-0065.md) |
| Pass | iOS 26.4 native launcher and iOS 27.0 app settings | Selected Dracula and enabled Demo mode in the same session. The selected preview and launcher icon persisted, including after relaunch. The prior build also retained the launcher icon on the simulator. The original report on a physical iPhone remains unverified. [TC-0064](TestCases/functional/TC-0064.md) |
| Pass | Settings and manual-rate XCUITest, offline simulator, and the public quote endpoint | Settings opens the manual-rate form. The isolated offline relaunch still used cached quotes and stored monthly rates. The public source returned USD pairs for EUR and THB. [TC-0066](TestCases/functional/TC-0066.md) · [TC-0063](TestCases/integrations/TC-0063.md) |

## Verification on 2026-11-29

| Result | Environment | Evidence |
| --- | --- | --- |
| Pass | Core tests with the Money Manager workbook | 10 tests passed. The first import saved the expenses and a repeat import added zero. Tests also covered monthly averages, manual rate precedence and reset, note and tag matching, receipt storage, and local iCloud merges. |
| Pass | iPhone 17 Pro Max Simulator, native Files picker | The importer saved the multi-currency expenses. The app rejected the repeat import, and the saved expenses appeared in History. [TC-0011](TestCases/integrations/TC-0011.md) |
| Pass | XCUITest on iOS 18.6, 26.4, and 26.5 simulators | Expense persistence, English and Russian interface, theme persistence, compact totals, note and tag search, category shares, month navigation, Trend, and CSV and PDF sharing. The Russian entry screen was tested at the largest Dynamic Type size. |
| Pass | iPhone 17 Pro Max Simulator, Appium XCUITest driver | Added two synthetic photos through the system picker, opened both after relaunch, removed one, and verified the other persisted. The payment method editor, swipe actions, context menu, scrolling from inside the chart, and both category and trend drilldowns also passed. |
| Pass | iOS 18.6 simulator accessibility audit and contrast sampling | The native description audit passed. Checked labels, the Add expense target, large text, and light and dark contrast. |
| Pass | iPhone 17e Simulator, iOS 26.4 | The 56-point plus opened expense entry and retained its localized accessible label. Light and dark History screenshots showed the icon-only control. XCUITest verified visible parent editing, category and subcategory emoji, invalid input, persistence, and removal. [TC-0025](TestCases/accessibility/TC-0025.md) · [TC-0026](TestCases/functional/TC-0026.md) · [TC-0027](TestCases/functional/TC-0027.md) |
| Pass | Core tests and the existing iPhone 17 Pro Max simulator ledger | All 12 core tests passed with the import workbook. Checked a previously imported pictograph in the native editor and verified that the update preserved the ledger byte for byte. [TC-0028](TestCases/integrations/TC-0028.md) |
| Pass | iOS 26.4, 26.5, and 18.6 simulators | Month-boundary swipes in both directions updated the title and amount together. The previous month used a manual exchange rate. Verified Russian labels, one complete pinned day, light and dark Liquid Glass, and the material fallback at maximum Dynamic Type. [TC-0029](TestCases/gestures/TC-0029.md) · [TC-0030](TestCases/accessibility/TC-0030.md) · [TC-0031](TestCases/accessibility/TC-0031.md) |
| Pass | iOS 26.4, 26.5, and 18.6 simulators | Checked smaller right-aligned equivalents in light and dark appearance, USD to EUR changes, partial totals, and a single amount for matching currencies. The Russian maximum Dynamic Type run verified the converted row and search access. [TC-0032](TestCases/functional/TC-0032.md) · [TC-0033](TestCases/accessibility/TC-0033.md) |
| Pass | iOS 26.4 and 18.6 simulators | Verified the shared Liquid Glass appearance and older-iOS materials. Covered expense entry, search, category editing, appearance, report filters and export, Settings destinations, and the native Files picker. The Russian History and expense editor passed at maximum Dynamic Type on iOS 18.6. [TC-0034](TestCases/functional/TC-0034.md) · [TC-0035](TestCases/accessibility/TC-0035.md) |
| Pass | iPhone 16 Pro Simulator, iOS 18.6, and core tests | Four UI tests passed for starter choices and synthetic monthly data. Fifteen core tests passed with the import workbook, including repeated import and local merge compatibility. [TC-0036](TestCases/functional/TC-0036.md) · [TC-0037](TestCases/functional/TC-0037.md) |
| Pass | iOS 18.6 and 27.0 simulators | Switched the seven native app icons, including Dracula, and restored blue. Themes applied to History, Analytics, Settings, and the editor and persisted after relaunch. The report captions measured 6.41:1 for Notes and 8.06:1 for Dracula. [TC-0038](TestCases/functional/TC-0038.md) · [TC-0039](TestCases/accessibility/TC-0039.md) · [TC-0040](TestCases/accessibility/TC-0040.md) |
| Pass | iOS 18.6 and 27.0 simulators | The offline fixture verified both annual totals, the return to Month, pie highlighting and clearing, and the Trend interval drilldown. [TC-0041](TestCases/functional/TC-0041.md) · [TC-0042](TestCases/gestures/TC-0042.md) |
| Pass | Core tests, iOS 18.6 and 27.0 simulators, and Appium on iOS 26.4 | The widget URL opened entry, and the shared App Group data updated by 13 USD after saving on a signed simulator build. Core coverage checked missing rates and midnight expiry. [TC-0043](TestCases/integrations/TC-0043.md) |
| Pass | iPhone Air Simulator, iOS 26.4 | Verified Spendi in both compiled display-name localizations and installed over the previous QA build. The same simulator installation retained its 13 USD expense. [TC-0044](TestCases/functional/TC-0044.md) |
| Pass | iOS 18.6 and 27.0 simulators and core tests | Demo mode toggled in both directions and retained its own expenses and reporting currency on relaunch. The 47 USD personal ledger remained intact. Core tests verified that the widget does not fall back to a personal total in Demo mode. [TC-0045](TestCases/functional/TC-0045.md) |
| Pass | Signed iOS 26.4 simulator and iOS 27.0 accessibility run | The Lock Screen editor displayed the Spendi widget. Both widget profiles used separate shared files, and the personal aggregate stayed byte-identical. The two themes and the Russian editor passed at maximum Dynamic Type. [TC-0039](TestCases/accessibility/TC-0039.md) · [TC-0043](TestCases/integrations/TC-0043.md) · [TC-0045](TestCases/functional/TC-0045.md) |
| Not run | Signed physical iPhone | End-to-end Lock Screen authentication and WidgetKit refresh outside the simulator. [TC-0043](TestCases/integrations/TC-0043.md) |
| Pass | Live Frankfurter requests | Confirmed current and historical quotes for the currencies under test. |
| Blocked | Authenticated exchange-rate service and signed iPhone builds | Intraday quotes require an Open Exchange Rates App ID. Real iCloud sync, including receipt assets, requires signing and two iPhones with one Apple Account. |
| Not run | Physical iPhone | Hands-on VoiceOver, frame hitches, battery, and thermal measurements. |
| Not run | Simulator accessibility settings | Reduce Transparency was not toggled separately during the History or appearance runs. |

The first iOS 18.6 export run tried to open the report menu while the PDF share sheet was still dismissing. The updated XCUITest waits for dismissal and for the report menu to become actionable. PDF followed by CSV then passed on both iOS 18.6 and 26.4.

The first iOS 26.4 History assertion used the absolute screen position even though the search bar collapses during scrolling. Checking the day surface relative to the monthly summary passed.

The first alternate-icon run on iOS 27 advanced before the yellow icon confirmation was fully dismissed. Waiting for the native alert to become hittable and for it to disappear resolved the failure on retry.

The post-rename iOS 18.6 suite covered 26 UI cases. The existing app-icon case needed to handle confirmation in the app as well as in SpringBoard. The existing period case lost a tap while SpringBoard interrupted the report. After the harness changes, both cases passed on rerun. The complete Swift package suite passed all 18 tests with the external workbook.

## Simulator performance baseline

Measurements were taken on 2026-11-29 with Xcode 27.2 and the Debug build of compact History on iPhone 17 Pro Max Simulator, iOS 26.5.

| Case | Measurement | Samples | Mean | Range |
| --- | --- | ---: | ---: | ---: |
| [TC-0010](TestCases/performance/TC-0010.md) | Cold launch duration | 5 | 1.276 s | 1.224–1.340 s |
| [TC-0017](TestCases/performance/TC-0017.md) | Foreground resume through the first accessible control | 5 | 1.632 s | 1.591–1.672 s |
| [TC-0015](TestCases/performance/TC-0015.md) | Scroll and deceleration duration with 3,168 expenses | 3 | 2.572 s | 2.566–2.582 s |
| TC-0015 | Process CPU time during the scroll exercise | 3 | 1.154 s | 1.130–1.180 s |
| TC-0015 | Peak physical memory during the scroll exercise | 3 | 52.1 MB | 52.1–52.2 MB |

The measured warm-resume interval includes UI automation and its first-accessible-control assertion. These values are a simulator comparison baseline. Production launch, frame hitches, battery, and thermal measurements require an installed build on an iPhone.

The scroll-aware History run on iPhone 17e Simulator, iOS 26.4, completed three scroll samples with 3,168 synthetic expenses. Mean scroll and deceleration duration was 2.567 s, mean process CPU time was 1.044 s, and mean peak physical memory was 49.5 MB. This device differs from the original baseline device.

### Simulator performance on 2026-12-13

Finston 1.0 (1), Debug, Xcode 27.2 (27B52), iPhone 17 Pro Max Simulator, iOS 26.5 (23F77). One runner used separate UUID stores. The comparison uses the November 29 means above. The scroll fixture contains 3,168 hourly expenses across months. Only the selected month appears in History, so the visible workload varies with the date.

| Metric | November 29 | First run | Repeat | Samples per run |
| --- | ---: | ---: | ---: | ---: |
| [Cold launch](TestCases/performance/TC-0010.md) | 1.276 s | 1.141 s | — | 5 |
| [Resume through the Add button check](TestCases/performance/TC-0017.md) | 1.632 s | 1.695 s | 1.716 s | 5 |
| [Scroll and deceleration](TestCases/performance/TC-0015.md) | 2.572 s | 2.578 s | 2.572 s | 3 |
| Process CPU time during scrolling | 1.154 s | 1.203 s | 1.100 s | 3 |
| Mean peak physical memory during scrolling | 52.1 MB | 54.0 MB | 54.1 MB | 3 |

Pass for launch (1.167, 1.256, 1.096, 1.082, 1.104 s) and resume (1.646–1.750 s across both runs). Launch measured process startup with an empty ledger. Resume includes XCTest activation and polling. The higher resume time and peak memory repeated. CPU time varied in both directions.

Fail for the final first-row hit check in two of four scroll runs. The table includes the repeat measurements collected before that assertion failed. Two additional diagnostic runs reproduced one pass and one failure. A SpringBoard banner interrupted the passing diagnostic run. The [scroll evidence](TestCases/performance/TC-0015.md) explains why the failed assertion alone cannot establish a product defect.

Pass for [rate refresh and first quote](TestCases/performance/TC-0110.md) and [annual chart switching](TestCases/performance/TC-0142.md). With 3,168 synthetic operations, the Analytics log showed three background calculations taking 1.12, 12.78 and 13.53 ms for the month, current year and previous year. Ten chart changes preserved the total without another calculation. These times exclude rendering.

Pass for History search field and summary stability, [first converter input during loading](TestCases/performance/TC-0135.md) and [switching currencies](TestCases/performance/TC-0138.md). The simulator log showed no Finston AttributeGraph cycle messages. Not run on physical hardware. These checks do not measure keypad latency, frame hitches, energy or thermal behavior.

## Closed regressions

- BUG-0058 moved the Demo mode switch offscreen after a manual profile change on iPhone SE (3rd generation) Simulator, iOS 26.5. Settings now reveals the switch in the new profile. The English test enabled Demo mode and opened both legal links. The Russian test returned to personal mode at maximum Dynamic Type. [Reproduction and verification](TestCases/functional/TC-0045.md) · [Release review](../docs/plan.md#release-review-on-2026-12-14)
- BUG-0057 replaced Unspecified with Cash after switching to Income and back. The regression verified untouched defaults, Bank card and a cleared payment through save and reopen on iPhone 17e Simulator, iOS 26.5. [TC-0159](TestCases/functional/TC-0159.md) · [Original evidence](Exploration/2026-12-13-payment.md)
- BUG-0056 rounded original History amounts differently from expense totals at half a cent. The regression checks the visible rows, both summaries, Analytics and the full editor value. [TC-0158](TestCases/functional/TC-0158.md)

- BUG-0055 is covered by [TC-0157](TestCases/functional/TC-0157.md). The user’s screenshot showed the removal menu for Education (three transactions) at the top of the category list. The iPhone 17e simulator regression scrolled the list, tapped Remove on Food, measured the menu’s proximity to the row, and completed a transfer. The screenshot shows the arrow directly above Food.

- BUG-0054 is covered by [TC-0153](TestCases/functional/TC-0153.md). At standard text size, both THB and IDR category amounts fit on a single line on the compact simulator.

- BUG-0053 is covered by [TC-0152](TestCases/integrations/TC-0152.md). Appium on iOS 27.2 verified the combined label, separate income and expense counts, and the duplicate message. The saved test ledger retained three expenses and one income after the second attempt.
- BUG-0052 is covered by [TC-0151](TestCases/integrations/TC-0151.md). The focused iOS 26.5 test opened the decimal keyboard on cold launch and saved the amount without a separate tap. The first attempt was interrupted by the test runner during session setup. The focused rerun completed both warm and cold paths.
- BUG-0051 is covered by [TC-0150](TestCases/integrations/TC-0150.md). Appium on iOS 27.2 verified cleanup after cancel, successful save to Files, and restart. The saved CSV matched the working copy byte for byte.
- BUG-0050 is covered by [TC-0149](TestCases/integrations/TC-0149.md). The core CSV regression verified literal handling of user-entered text and numeric fields using ordinary text with leading punctuation and formatting characters.
- BUG-0049 is covered by [TC-0148](TestCases/integrations/TC-0148.md). Core tests verified legacy caching and explicit timestamps. On iOS 27.2, a daily quote showed the same provider day in Bangkok and Los Angeles. Analytics and the generated CSV and PDF preserved the published day and converted amount.
- BUG-0048 is covered by [TC-0147](TestCases/functional/TC-0147.md). On iOS 26.5, the newly saved expense was visible below the pinned card after the incompatible search cleared, and the total included the new expense.
- BUG-0047 is covered by [TC-0146](TestCases/gestures/TC-0146.md). Native touch on iOS 26.5 verified that the pinned card consumes a tap, permits a vertical drag, and leaves exposed expense rows editable.
- BUG-0046 is covered by [TC-0141](TestCases/functional/TC-0141.md). Screenshots on iOS 26.5 confirmed matching text and checkmark RGB values in Settings and expense entry in Dark and Purple. The shared row reads the theme directly and the expense sheet now receives the active theme.
- BUG-0042 is covered by [TC-0139](TestCases/integrations/TC-0139.md). The saved-rates screen exposes the original month key and copies the exact rate after Gregorian month confirmation. The iOS 26.5 regression verified the existing-rate conflict and restored 48 USD conversion after relaunch.
- BUG-0041 is covered by [TC-0136](TestCases/integrations/TC-0136.md). Debug and iPhone Release include a valid manifest with the approved private `UserDefaults` reason. The public policy and support URLs are tracked in the App Store handoff.
- BUG-0022 is covered by [TC-0060](TestCases/integrations/TC-0060.md). A saved Gregorian-month rate survives reopening the same ledger under the Buddhist calendar on iOS 27.2. The core test also verifies stored averages and overrides in Japanese and Hebrew at a local month boundary. [Legacy override recovery](TestCases/integrations/TC-0139.md)
- BUG-0023 is covered by [TC-0061](TestCases/integrations/TC-0061.md). The tested Japanese period preserves the April and May 2019 boundaries, provider range, and monthly Trend values. On iOS 27.2, the year filter selected the former era and showed 20 USD for 2019 and 42 USD for 2020.

- BUG-0040 is covered by [TC-0120](TestCases/functional/TC-0120.md). The Purple screenshot from iPhone 17e Simulator on iOS 26.5 shows both native amount selection handles fully visible. The input, Done, reorder, and nine-row scroll regressions passed.

- BUG-0039 is covered by [TC-0125](TestCases/gestures/TC-0125.md). Six vertical swipes failed to reach the ninth currency on the baseline. The corrected native scroll viewport lets the whole row clear the tab bar and opens its editor at Accessibility Medium. [Converter exploration](Exploration/2026-12-02-converter-interactions.md)

- BUG-0001 is covered by [TC-0005](TestCases/accessibility/TC-0005.md). Measured Add expense text contrast improved from 2.18:1 to 9.65:1 in dark mode.
- BUG-0002 is covered by [TC-0014](TestCases/accessibility/TC-0014.md). The persistent Amount and Note labels measured 13.94:1 in dark mode.
- BUG-0003 is covered by [TC-0018](TestCases/accessibility/TC-0018.md). The monthly summary exposes the period and amount in a single accessible label. The native description audit passed on iOS 18.6.
- BUG-0004 is covered by [TC-0022](TestCases/accessibility/TC-0022.md). XCUITest verified that the Tags name remains present after entering a value.
- BUG-0005 is covered by [TC-0023](TestCases/functional/TC-0023.md). A thumbnail now opens the viewer inside the expense editor's navigation stack. Appium verified that closing each preview returns to the same editor with both photos available.
- BUG-0006 is covered by [TC-0024](TestCases/functional/TC-0024.md). Appium verified that the first Edit action shows the existing value and Add opens an empty field.
- BUG-0007 is covered by [TC-0026](TestCases/functional/TC-0026.md). XCUITest renamed a top-level category through its visible pencil. The renamed category retained its subcategory and existing expense.
- BUG-0008 is covered by [TC-0028](TestCases/integrations/TC-0028.md). Core tests and the imported simulator ledger confirmed that the original framed-picture sequence appears in Emoji and the name can be edited independently.
- BUG-0009 is covered by [TC-0031](TestCases/accessibility/TC-0031.md). The iOS 18.6 screenshot at maximum Dynamic Type shows the complete Russian title on two lines, with the amount and day surface below it.
- BUG-0010 is covered by [TC-0033](TestCases/accessibility/TC-0033.md). At accessibility text sizes the partial status uses a smaller line and the search field opens on demand, leaving more room for the expense rows.
- BUG-0011 is covered by [TC-0035](TestCases/accessibility/TC-0035.md). The full Excel import title and file action were verified on iOS 18.6 and 26.4.
- BUG-0012 is covered by [TC-0040](TestCases/accessibility/TC-0040.md). The measured contrast for the Notes report captions improved from 3.36:1 to 6.41:1.
- BUG-0014 is covered by [TC-0049](TestCases/functional/TC-0049.md). The History title chip and Analytics status leave navigation accessible.
- BUG-0015 is covered by [TC-0051](TestCases/integrations/TC-0051.md). Both calendars use the correct provider date range. [Exploration](Exploration/2026-11-30-demo-localization.md#observation-o1)
- BUG-0016 is covered by [TC-0052](TestCases/accessibility/TC-0052.md). The full title chip is visible in dark and light screenshots. [Exploration](Exploration/2026-11-30-demo-localization.md#observation-o3)
- BUG-0017 is covered by [TC-0053](TestCases/functional/TC-0053.md). The tested expense formats preserve the amount. [Exploration](Exploration/2026-11-30-regional-amounts.md#observation-o1)
- BUG-0018 is covered by [TC-0056](TestCases/functional/TC-0056.md). XCUITest verified that returning to the manual-rate form retains the chosen GBP target and EUR source.
- BUG-0019 is covered by [TC-0057](TestCases/gestures/TC-0057.md). History keeps its summary and search field in place on focus and uses the last visible month for a query with no results. Verified on iOS 26.4 and iOS 27.0 at maximum Dynamic Type.
- BUG-0020 is covered by [TC-0058](TestCases/gestures/TC-0058.md). The currency search field stayed above the results while the keyboard opened, the query changed, and the list scrolled on iOS 26.4.
- BUG-0021 is covered by [TC-0059](TestCases/integrations/TC-0059.md). The workbook keeps its Gregorian dates and import fingerprints in the device time zone across all three tested calendars.
- BUG-0024 is covered by [TC-0062](TestCases/accessibility/TC-0062.md). The updated Spanish and Romanian labels fit and open the date filters.
- BUG-0025 is covered by [TC-0064](TestCases/functional/TC-0064.md). Demo Settings retains the selected icon as a preview, and both launcher screenshots show Dracula.
- BUG-0026 is covered by [TC-0065](TestCases/functional/TC-0065.md). An applied History filter now changes both daily and monthly totals. Clearing it restores the previous totals.
- BUG-0027 is covered by [TC-0089](TestCases/functional/TC-0089.md). On iOS 27.2.1 the old Dracula selection produced a white Home Screen placeholder while CoreDevice returned the correct artwork. Separate PNGs did not resolve the issue. Physical-device verification confirmed that switching to Purple displays the artwork under the new native identifier `AppIcon-purple`. [Original reproduction](TestCases/functional/TC-0067.md)
- BUG-0028 is covered by [TC-0094](TestCases/accessibility/TC-0094.md). Appium screenshots on iOS 26.4 show the full November and December month and year at maximum Dynamic Type in English and Russian. [Retest](Exploration/2026-12-01-unified-history.md#retest)
- BUG-0029 is covered by [TC-0095](TestCases/integrations/TC-0095.md). Appium reopened the parser-produced ledger and advanced from December 2026 to January 2027, where History showed the USD 123.45 salary and subtotal. [Retest](Exploration/2026-12-01-unified-history.md#retest)
- BUG-0030 is covered by [TC-0096](TestCases/accessibility/TC-0096.md). At maximum Dynamic Type, a native drag scrolls the monthly figures and mixed day summary out of view while the month controls stay visible. Transaction rows and signed amounts are visible in English and Russian. [Retest](Exploration/2026-12-01-unified-history.md#retest)
- BUG-0031 is covered by [TC-0099](TestCases/accessibility/TC-0099.md). The iPhone SE baseline broke the `890` digit group at maximum Dynamic Type. The fixed build displays the full grouped amount on a single line in the monthly summary and the transaction row.
- BUG-0032 is covered by [TC-0100](TestCases/integrations/TC-0100.md). The Demo quote fixture omitted IDR and the History summary showed `Rate unavailable`. XCUITest verified current and previous month IDR totals after adding a synthetic quote and providing it to the closed-month fallback.
- BUG-0033 is covered by [TC-0103](TestCases/gestures/TC-0103.md). The baseline History search kept the keyboard open after both outside taps. XCUITest verified that both taps dismissed it and that the typed query and matching row remained.
- BUG-0034 is covered by [TC-0105](TestCases/functional/TC-0105.md). On iOS 26.5, moving an existing operation to another month left History on the original month. XCUITest verified that the fixed build opened the new month and showed the operation and its total.
- BUG-0035 is covered by [TC-0106](TestCases/functional/TC-0106.md). On iOS 26.5, the baseline editor rounded the stored amount before displaying it. XCUITest verified that the fixed build preserved all 21 fractional digits through reopening, saving, and relaunch.
- BUG-0036 is covered by [TC-0108](TestCases/gestures/TC-0108.md) and [TC-0107](TestCases/functional/TC-0107.md). The editor gesture interfered with keyboard dismissal, focus changes, and the note suggestion list on iOS 26.5. In the retest, outside taps dismissed the keyboard, switching inputs preserved both drafts, and the ranked suggestions appeared and could be inserted.
- BUG-0037 is covered by [TC-0109](TestCases/functional/TC-0109.md). The physical iPhone report showed a suggestion row clipped behind the keyboard and Done in Purple. Simulator retests on iOS 26.5 and 27.2 verified the shared bar, selection, and keyboard dismissal. The revised build awaits a physical-device retest.
- BUG-0038 is covered by [TC-0110](TestCases/performance/TC-0110.md). Opening Analytics on iOS 26.5 triggered a rate refresh. The progress row changed the summary's height and shifted the chart with the same report data. The updated screen keeps available data visible and uses placeholders for totals and charts that are waiting for their first usable rate.
- BUG-0043 is covered by [TC-0135](TestCases/performance/TC-0135.md). The first USD tap after a fresh iOS 27.2 Simulator boot took 1,104 ms to select the amount. The updated converter highlights the amount before UIKit initializes selection. A recording verified the handoff during keypad presentation, and XCUITest verified that the first digit replaces the full selection. Physical iPhone verification remains pending.
- BUG-0044 is covered by [TC-0138](TestCases/performance/TC-0138.md). Switching currency rows with the keypad open produced 15 AttributeGraph cycle diagnostics in the iOS 27.2 baseline. The revised converter changes focus outside SwiftUI layout updates and uses its own Done bar. The diagnostics were absent in the simulator retest. The temporary control app reproduced UIKit keyboard-rendering messages with standard fields. Physical iPhone verification remains pending.
- BUG-0045 is covered by [TC-0135](TestCases/performance/TC-0135.md). In the cold iOS 27.2 Simulator baseline, the amount highlighted but the keypad took 667 ms to begin presentation. Deferring native selection until after the keypad appeared reduced the start to 353–440 ms in two cold retests. The real keypad digit replaced the full amount. Physical iPhone verification remains pending.
- The follow-up for BUG-0045 replaced the system amount keyboard with the approved in-app keypad. The panel laid out in 74 ms in a cold iOS 27.2 Simulator sample, and the updated first-tap regression passed without displaying the system keyboard. [TC-0135](TestCases/performance/TC-0135.md)
