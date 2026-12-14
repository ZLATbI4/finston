# Ledger refactor regression

Date 2026-12-04

## Run results

| Check | Environment | Result |
| --- | --- | --- |
| Core suite | macOS, synthetic XLSX workbooks | 45 passed. Includes date bounds, sorting, receipt rollback, and retry after a write error. |
| Full native UI suite | iPhone 17e Simulator, iOS 26.5, Xcode 27.2 | 67 passed, 0 failed, and 0 skipped. Xcode reported 0 runtime warnings. |
| Maximum Dynamic Type | iPhone SE (3rd generation) Simulator, iOS 26.5 | Six passed. Checked Russian History and editor, currency search, Converter keypad, and both Analytics detail flows. |
| Native Appium smoke and receipts | iPhone 17e Simulator, iOS 26.5, Appium 4.0.2 and XCUITest driver 13.8.1 | Both scenarios passed on retry. Two receipts survived relaunch, and removing one preserved the other. |
| In-place update | Previous Debug build to the candidate, iPhone 17e Simulator | All 3,168 stored operation revisions were preserved byte for byte. |
| Build and bundle audit | Debug Simulator and unsigned iPhone Release | Both app and widget contain all 13 localizations and declare iOS 26.0. Both app builds contain the UserDefaults CA92.1 privacy reason. |
| Minimum OS and routes | iPhone 13 Simulator, iOS 26.2, and iPhone 16 Pro Simulator, iOS 18.6 | Release launched into History and iOS recognized both routes. The 18.6 Simulator rejected installation with the expected minimum-version error. The full native suite verified both routed entry forms. |
| Report files | Files emitted by the native report test | One-page PDF and UTF-8 CSV contained 13 USD Food and 7 USD Health. PDF displayed the 20 USD total. |
| Public exchange rates | Candidate exchange-rate client | Positive EUR, THB, and IDR quotes dated December 3. November 2026 yielded 30 historical observations and a positive IDR-to-USD average with a Buddhist calendar in Asia/Bangkok. |

The first Appium smoke session timed out during WebDriverAgent startup. The receipts attempt then reached the editor but the harness had not exposed the receipt section. The retry used the prebuilt runner, dismissed the keypad, scrolled to the controls, and waited for save to finish before relaunching.

## Numbered case coverage

Reviewed all 141 current cases. 88 passed, 39 were not run end to end, and 14 require an unavailable prerequisite. A case with partial evidence is listed as Not run or Blocked and includes the evidence collected.

| Case | Result | Evidence or remaining check |
| --- | --- | --- |
| [TC-0001 Add an expense and relaunch](../TestCases/functional/TC-0001.md) | Pass | Expense saved and reopened in the native suite. |
| [TC-0002 Switch themes and persist the selection](../TestCases/functional/TC-0002.md) | Pass | Dark, System, Purple, and Notes theme persistence exercised by XCUITest. |
| [TC-0003 CSV and PDF match the selected report](../TestCases/functional/TC-0003.md) | Pass | Compared the actual 20 USD PDF and UTF-8 CSV, including both expenses. Native test opened both share sheets. |
| [TC-0004 Control labels, values, and touch targets](../TestCases/accessibility/TC-0004.md) | Not run | Native accessibility metadata; exact target sizes across all controls still need manual measurement. |
| [TC-0005 Add expense button contrast in dark mode](../TestCases/accessibility/TC-0005.md) | Not run | Dark appearance tested; no measured contrast ratio for the plus. |
| [TC-0006 Expense form and history at maximum Dynamic Type](../TestCases/accessibility/TC-0006.md) | Pass | Russian entry and History at maximum Dynamic Type on iPhone SE. |
| [TC-0007 Swipe a choice and cancel removal](../TestCases/gestures/TC-0007.md) | Pass | Payment row swipe and cancellation in Appium smoke. |
| [TC-0008 Distinguish tap from long press](../TestCases/gestures/TC-0008.md) | Pass | Tap versus long press on the payment row in Appium smoke. |
| [TC-0009 Scroll Analytics and drill into an expense](../TestCases/gestures/TC-0009.md) | Pass | Chart scroll and category and Trend drill-down in Appium smoke. |
| [TC-0010 Measure cold app launch](../TestCases/performance/TC-0010.md) | Pass | XCTApplicationLaunchMetric in the full suite. |
| [TC-0011 Import the Money Manager sample twice](../TestCases/integrations/TC-0011.md) | Not run | Core imported and deduplicated 3,168 synthetic expenses. The native picker flow was not exercised. |
| [TC-0012 Apply and reset a manual exchange rate](../TestCases/integrations/TC-0012.md) | Pass | Controlled RatesTests verified 45 USD, a 48 USD manual override and CSV, then 45 USD after reset. |
| [TC-0013 Synchronize offline changes across iPhones](../TestCases/integrations/TC-0013.md) | Blocked | Local revision merge covered. Two signed iPhones with the same QA account and controlled upload failure are required. |
| [TC-0014 Amount and Note label contrast in dark mode](../TestCases/accessibility/TC-0014.md) | Not run | Native editor at maximum text size; dark contrast measurements pending. |
| [TC-0015 Scroll history with 3,168 expenses](../TestCases/performance/TC-0015.md) | Pass | Native scroll metric and Appium search, clear, steady total, and previous month on the 3,168-operation fixture. |
| [TC-0016 Daily and monthly totals in compact History](../TestCases/functional/TC-0016.md) | Pass | Native separate day and month amounts and core conversion totals. |
| [TC-0017 Measure foreground resume](../TestCases/performance/TC-0017.md) | Pass | Foreground resume metric in the full native suite. |
| [TC-0018 Monthly total has an understandable accessibility label](../TestCases/accessibility/TC-0018.md) | Pass | Native monthly total label check. |
| [TC-0019 Search notes and tags in History](../TestCases/functional/TC-0019.md) | Pass | Native note and tag search. |
| [TC-0020 Save and remove multiple receipt photos](../TestCases/functional/TC-0020.md) | Pass | Two synthetic receipt photos, both opened after relaunch, one removed and the other retained. |
| [TC-0021 Switch between category and trend views](../TestCases/functional/TC-0021.md) | Pass | Native Categories and Trend switch with unchanged report total. |
| [TC-0022 Tags field remains labelled while editing](../TestCases/accessibility/TC-0022.md) | Pass | Tags label remains available at focus in the notes and tags test. |
| [TC-0023 Return to an expense after viewing a receipt](../TestCases/functional/TC-0023.md) | Pass | Receipt preview returns to the same editor and original attachment set. |
| [TC-0024 Open the correct choice editor on the first tap](../TestCases/functional/TC-0024.md) | Pass | Editing a payment method and opening an empty Add form in Appium smoke. |
| [TC-0025 Open expense entry from the icon-only plus](../TestCases/accessibility/TC-0025.md) | Pass | Native Add expense button and first form navigation. |
| [TC-0026 Rename a top-level category from its row](../TestCases/functional/TC-0026.md) | Pass | Native category rename and persistence. |
| [TC-0027 Choose and edit category and subcategory emoji](../TestCases/functional/TC-0027.md) | Pass | Native category emoji selection, edit, and removal, plus legacy emoji core checks. |
| [TC-0028 Make unqualified imported emoji editable](../TestCases/integrations/TC-0028.md) | Not run | Core legacy emoji decoding and round-trip covered. Editing the original imported workbook choices in the app was not replayed. |
| [TC-0029 Update the History total at a month boundary](../TestCases/gestures/TC-0029.md) | Pass | Native History month navigation and totals. |
| [TC-0030 Keep the pinned History day in one readable surface](../TestCases/accessibility/TC-0030.md) | Not run | Native pinned day and maximum text runs. The full text-size and Reduce Transparency matrix was not replayed. |
| [TC-0031 Wrap a localized month title at maximum text size](../TestCases/accessibility/TC-0031.md) | Not run | Russian month title and maximum-size History coverage. Every long language and material combination was not replayed. |
| [TC-0032 Show reporting-currency equivalents in History](../TestCases/functional/TC-0032.md) | Pass | Native original and converted amounts, missing rates, reporting currency changes, and matching-currency rows. |
| [TC-0033 Keep foreign-currency expenses reachable at maximum text size](../TestCases/accessibility/TC-0033.md) | Pass | Native accessibility-size foreign currency rows and maximum-size History. |
| [TC-0034 Verify the shared Liquid Glass appearance](../TestCases/functional/TC-0034.md) | Not run | Native Settings navigation and several theme checks. Full visual comparison of all Liquid Glass surfaces was not replayed. |
| [TC-0035 Show a complete title in the Excel import screen](../TestCases/accessibility/TC-0035.md) | Pass | Native Settings navigation verified the full Excel import title and hittable file-selection button on iPhone 17e. |
| [TC-0036 Localize and edit starter categories](../TestCases/functional/TC-0036.md) | Pass | Native Russian starter catalog, editing, and subcategory lifecycle. |
| [TC-0037 Check monthly and cross-year totals with synthetic expenses](../TestCases/functional/TC-0037.md) | Pass | Native Money Manager period fixture and annual chart totals. |
| [TC-0038 Select and retain a Home Screen icon](../TestCases/functional/TC-0038.md) | Pass | Native alternate icon selection and persistence. |
| [TC-0039 Read and retain Purple and Notes themes](../TestCases/accessibility/TC-0039.md) | Not run | Purple and Notes native persistence. All visual, contrast, and VoiceOver steps were not replayed. |
| [TC-0040 Read Notes report captions and form values](../TestCases/accessibility/TC-0040.md) | Not run | Notes theme persistence covered; report caption contrast not measured. |
| [TC-0041 Reconcile monthly and annual analytics](../TestCases/functional/TC-0041.md) | Pass | Native yearly/monthly Analytics totals and interactive charts. |
| [TC-0042 Highlight and inspect interactive report charts](../TestCases/gestures/TC-0042.md) | Pass | Native chart highlight, Trend interaction, and drill-down. |
| [TC-0043 Read today's spending and open quick entry from the Lock Screen](../TestCases/integrations/TC-0043.md) | Blocked | Core daily snapshots and native quick-entry link covered. Signed Lock Screen placement and refresh remain required. |
| [TC-0044 Display the new name and preserve data across the rename](../TestCases/functional/TC-0044.md) | Not run | Tested candidate bundle names, both link routes, and an update from the preceding build. The earlier rename upgrade was not replayed. |
| [TC-0045 Isolate Demo mode from personal data](../TestCases/functional/TC-0045.md) | Not run | Native Personal/Demo switching, both personal saves, and relaunch covered. The controlled delayed historical response and signed widget checks were not replayed. |
| [TC-0046 Enforce the iOS 26 deployment minimum](../TestCases/integrations/TC-0046.md) | Pass | Release bundle minimum and simulator installation/launch check. |
| [TC-0047 Order currencies by global turnover and purchase frequency](../TestCases/functional/TC-0047.md) | Pass | Native and core global and historical purchase currency order, including edit and deletion. |
| [TC-0048 Resolve the local core package when opening the Xcode project](../TestCases/integrations/TC-0048.md) | Pass | Xcode resolved the package and built the scheme, widget, and native tests. |
| [TC-0049 Enter Demo mode from empty History](../TestCases/functional/TC-0049.md) | Pass | Native empty-History Demo shortcut and visible switch. |
| [TC-0050 Exercise the additional app and widget languages](../TestCases/functional/TC-0050.md) | Not run | All 13 app and widget language bundles checked, and locale UI tests run. Full on-device visual matrix was not replayed. |
| [TC-0051 Fetch historical rates with a Buddhist calendar](../TestCases/integrations/TC-0051.md) | Not run | Live historical IDR/THB query with a Buddhist Bangkok calendar succeeded. The same provider request was not inspected from the simulator UI. |
| [TC-0052 Render the Demo badge in the History summary](../TestCases/accessibility/TC-0052.md) | Not run | Native Russian Demo shortcut and large-text controls. Full visual Badge scan across locales was not replayed. |
| [TC-0053 Preserve amounts pasted in regional number formats](../TestCases/functional/TC-0053.md) | Not run | Core localized amount parsing and German native entry. Every regional paste path was not replayed. |
| [TC-0054 Verify the Health and Beauty starter trees](../TestCases/functional/TC-0054.md) | Pass | Native starter trees and core stable Health identity. |
| [TC-0055 Search the currency pickers](../TestCases/functional/TC-0055.md) | Pass | Native currency search across entry, reporting, and manual rates. |
| [TC-0056 Retain the selected manual-rate target currency](../TestCases/functional/TC-0056.md) | Pass | Native manual-rate target retention. |
| [TC-0057 Keep History stable while searching](../TestCases/gestures/TC-0057.md) | Pass | Native History search field and unchanged summary. |
| [TC-0058 Keep currency search above the results](../TestCases/gestures/TC-0058.md) | Pass | Native currency search, keyboard, and scrolling. |
| [TC-0059 Import Money Manager dates independently of the system calendar](../TestCases/integrations/TC-0059.md) | Pass | Core workbook date and fingerprint invariance across calendars. |
| [TC-0060 Retain saved exchange rates when the system calendar changes](../TestCases/integrations/TC-0060.md) | Pass | Core and native saved conversion across Gregorian-to-Buddhist switch. |
| [TC-0061 Preserve month boundaries across Japanese eras](../TestCases/integrations/TC-0061.md) | Pass | Core transition days and native previous Japanese era annual filter. |
| [TC-0062 Show the complete custom period label in Analytics](../TestCases/accessibility/TC-0062.md) | Pass | Native Spanish and Romanian custom-period navigation. |
| [TC-0063 Reuse stored exchange rates after an offline relaunch](../TestCases/integrations/TC-0063.md) | Not run | Stored-rate calculations and fixture-based offline behavior covered. Separate offline quote-cache restart automation was not replayed. |
| [TC-0064 Keep the active app icon visible in Demo mode](../TestCases/functional/TC-0064.md) | Pass | Native app icon preview in Demo mode. |
| [TC-0065 Apply History filters to the monthly total](../TestCases/functional/TC-0065.md) | Pass | Native daily and monthly totals follow History category filters. |
| [TC-0066 Use automatic exchange rates with simplified Settings](../TestCases/functional/TC-0066.md) | Not run | Native simplified Settings destinations and public rate service check. Full live settings matrix was not replayed. |
| [TC-0067 Verify the Home Screen artwork on a physical iPhone](../TestCases/functional/TC-0067.md) | Blocked | The physical Home Screen check needs a candidate installed on an isolated iPhone. |
| [TC-0068 Retain existing expenses after an in-place update](../TestCases/integrations/TC-0068.md) | Blocked | The original expense-only build and a signed widget installation are required. Core compatibility and an update from the immediately preceding build were covered separately. |
| [TC-0069 Show income and expenses together in one History timeline](../TestCases/functional/TC-0069.md) | Pass | Native mixed History and core separate income and expense aggregates. |
| [TC-0070 Restore criteria independently for All, Expenses, and Income](../TestCases/functional/TC-0070.md) | Not run | Native switches between History operation types. The independent filter set for every type was not fully replayed. |
| [TC-0071 Select an Analytics report type independently of History](../TestCases/functional/TC-0071.md) | Not run | Native reports and History operation-type behavior exercised separately. The complete independent-mode scenario was not replayed. |
| [TC-0072 Restore Analytics report filters independently for each mode](../TestCases/functional/TC-0072.md) | Not run | Native Analytics date and navigation tests. The independent two-type filter round-trip was not replayed. |
| [TC-0073 Offer seven income starter categories with no seeded subcategories](../TestCases/functional/TC-0073.md) | Not run | Core seeded income catalog. Manual on-screen verification of all seven choices and empty child lists was not replayed. |
| [TC-0074 Edit income categories and add a user-defined subcategory](../TestCases/functional/TC-0074.md) | Not run | Native category editing and child lifecycle plus local merge. The full income-specific UI variant was not replayed. |
| [TC-0075 Open the form from Plus and keep All after saving from All](../TestCases/functional/TC-0075.md) | Pass | Native saving income and expenses with All retained. |
| [TC-0076 Reveal a saved operation after changing its type in the form](../TestCases/functional/TC-0076.md) | Pass | Native editor changes operation type and reveals the saved operation. |
| [TC-0077 Open All in the current month on a fresh icon launch](../TestCases/functional/TC-0077.md) | Pass | Native fresh launch opens History with All after saving via the income link. |
| [TC-0078 Resume the last visible tab and selection after backgrounding](../TestCases/functional/TC-0078.md) | Not run | Native warm resume and widget routing. Manual verification of every tab and selected period was not replayed. |
| [TC-0079 Highlight the Demo mode setting after tapping either badge](../TestCases/functional/TC-0079.md) | Not run | Native Demo settings reveal via empty History. Both summary badge routes were not independently replayed. |
| [TC-0080 Try income and expenses in an isolated demo ledger](../TestCases/functional/TC-0080.md) | Pass | Native demo isolation and previous-month synthetic income. |
| [TC-0081 Place both Lock Screen widgets and read their daily totals](../TestCases/integrations/TC-0081.md) | Blocked | Needs two widgets placed on the signed iPhone Lock Screen. |
| [TC-0082 Route each widget to its form and reveal the saved type in History](../TestCases/integrations/TC-0082.md) | Blocked | Native tests opened both links. Signed Lock Screen taps and unlock timing are still required. |
| [TC-0083 Refresh daily widget totals, expire yesterday's values, and respect Lock Screen privacy](../TestCases/integrations/TC-0083.md) | Blocked | Core expiry and partial totals passed. Signed automatic refresh at midnight and Lock Screen privacy are unverified. |
| [TC-0084 Use the active personal or Demo ledger for both widgets](../TestCases/integrations/TC-0084.md) | Blocked | Core profile-isolated widget snapshots and native profile separation passed. Signed widget rendering and both Demo quick entries remain unverified. |
| [TC-0085 Export the visible Income and Expenses reports to CSV and PDF](../TestCases/integrations/TC-0085.md) | Not run | Core conversions and native expense export verified. The same export walkthrough for Income was not replayed. |
| [TC-0086 Localize income screens, starter categories, reports, and widgets in all ten languages](../TestCases/accessibility/TC-0086.md) | Not run | All 13 app and widget bundles checked. Per-screen income localization and physical VoiceOver were not replayed for every language. |
| [TC-0087 Keep the mixed timeline, type filters, and Demo controls accessible](../TestCases/accessibility/TC-0087.md) | Not run | Native mixed History and maximum text size. Physical VoiceOver variants remain unverified. |
| [TC-0088 Restore the blue Home Screen icon on iOS 27.2.1](../TestCases/functional/TC-0088.md) | Blocked | Requires the affected iOS 27.2.1 physical environment. Native icon selection passed on iOS 26.5. |
| [TC-0089 Select the renamed Purple icon and theme](../TestCases/functional/TC-0089.md) | Pass | Native Purple icon and theme selection and retention. |
| [TC-0090 Preview and import both operation types from a Money Manager workbook](../TestCases/integrations/TC-0090.md) | Not run | Core mixed XLSX preview data and import covered. The full native Files picker workflow was not replayed. |
| [TC-0091 Import a previously skipped income without duplicating legacy expenses](../TestCases/integrations/TC-0091.md) | Pass | Core mixed workbook import after a legacy expense-only run preserves expenses and adds income. |
| [TC-0092 Calculate the monthly difference and flag incomplete conversion](../TestCases/functional/TC-0092.md) | Not run | Core and native income/expense totals and missing-rate behavior covered; specific partial difference fixture was not replayed in the UI. |
| [TC-0093 Switch History months from the summary header and scroll within each month](../TestCases/gestures/TC-0093.md) | Pass | Native month arrows and pinned day while scrolling. |
| [TC-0094 Show the whole History month and year at maximum Dynamic Type](../TestCases/accessibility/TC-0094.md) | Not run | Russian month labels and maximum text layout passed independently; the full long-title matrix was not replayed. |
| [TC-0095 Reach a future-dated operation accepted by Money Manager import](../TestCases/integrations/TC-0095.md) | Not run | Native future-dated income is reachable and Next Month stops at the latest stored month. The combined workbook picker and future-income flow was not replayed. |
| [TC-0096 Keep transaction rows readable below a mixed daily summary](../TestCases/accessibility/TC-0096.md) | Pass | Native maximum-text History rows and daily summary scrolling. |
| [TC-0097 Use backup exchange rates for IDR](../TestCases/integrations/TC-0097.md) | Pass | Core forced provider fallbacks and live IDR spot/historical retrieval. |
| [TC-0098 List active currencies and retain legacy records](../TestCases/functional/TC-0098.md) | Pass | Native withdrawn currency editing and exclusion from new entry. |
| [TC-0099 Display exact long IDR amounts on a narrow iPhone](../TestCases/accessibility/TC-0099.md) | Not run | Narrow maximum-size History checked. The exact long IDR visual fixture was not replayed. |
| [TC-0100 Convert demo income to IDR in the current and previous month](../TestCases/integrations/TC-0100.md) | Pass | Native Demo IDR in both current and previous months and relaunch. |
| [TC-0101 Keep Demo history current with varied operations](../TestCases/functional/TC-0101.md) | Pass | Core Demo catch-up, fractional income, previous month, and old sample stores. |
| [TC-0102 Confirm expense deletion after a swipe in History](../TestCases/gestures/TC-0102.md) | Pass | Native swipe reveal, confirmation, and deletion. |
| [TC-0103 Dismiss the History search keyboard by tapping outside](../TestCases/gestures/TC-0103.md) | Pass | Native History search keyboard dismissal. |
| [TC-0104 Open and close the top History search panel](../TestCases/gestures/TC-0104.md) | Pass | Native search placement and open/close, including Russian maximum text. |
| [TC-0105 Reveal an operation after editing its month](../TestCases/functional/TC-0105.md) | Pass | Native edit crosses a month and reveals the operation. |
| [TC-0106 Preserve the full stored decimal when editing an operation](../TestCases/functional/TC-0106.md) | Pass | Native precise stored amount is retained after edit. |
| [TC-0107 Reuse a saved operation note](../TestCases/functional/TC-0107.md) | Pass | Native note suggestions and core distinct recent notes. |
| [TC-0108 Dismiss the operation editor keyboard with an outside tap](../TestCases/gestures/TC-0108.md) | Pass | Native editor outside-tap keyboard dismissal. |
| [TC-0109 Keep note suggestions visible above the keyboard](../TestCases/functional/TC-0109.md) | Pass | Native note suggestions and Done in the same keyboard bar. |
| [TC-0110 Keep the Analytics chart in place during rate refresh](../TestCases/performance/TC-0110.md) | Pass | Native simulated rate refresh and no chart jump. |
| [TC-0111 Show currency flags in Settings and the operation editor](../TestCases/functional/TC-0111.md) | Pass | Native flag checks and theme comparison in currency pickers. |
| [TC-0112 Seed the converter with the reporting currency, USD, and EUR](../TestCases/functional/TC-0112.md) | Pass | Native default Converter favorites use the reporting currency. |
| [TC-0113 Recalculate from any currency while editing an amount](../TestCases/functional/TC-0113.md) | Pass | Native Converter amount editing and recalculation. |
| [TC-0114 Add currencies by code or name without duplicates](../TestCases/functional/TC-0114.md) | Pass | Native currency add and search in Converter flows. |
| [TC-0115 Expose Delete on swipe and remove the row only after tapping](../TestCases/gestures/TC-0115.md) | Pass | Native Converter swipe delete reveal and explicit deletion. |
| [TC-0116 Reorder a held currency row and preserve scroll and tap](../TestCases/gestures/TC-0116.md) | Pass | Native Converter reorder and scroll. |
| [TC-0117 Restore local favorites, order, and input after relaunch](../TestCases/functional/TC-0117.md) | Pass | Native relaunch restored favorites and amount. |
| [TC-0118 Refresh published quotes while keeping the source amount fixed](../TestCases/integrations/TC-0118.md) | Pass | Native controlled live quote arrival maintains source amount during entry. |
| [TC-0119 Use saved quotes offline and show unavailable rows](../TestCases/integrations/TC-0119.md) | Not run | Native missing-quote display and persisted cached rates present. The complete offline device resume scenario was not recreated. |
| [TC-0120 Render converter flags, names, and amounts in supported themes and languages](../TestCases/functional/TC-0120.md) | Not run | Native Converter row/name/amount tests. Full language and theme visual matrix was not replayed. |
| [TC-0121 Read and manage converter rows with VoiceOver at maximum Dynamic Type](../TestCases/accessibility/TC-0121.md) | Blocked | Maximum-text Converter checks passed. Physical VoiceOver reading and action order remain unverified. |
| [TC-0122 Sync favorites in both directions while keeping amount selection local](../TestCases/integrations/TC-0122.md) | Blocked | Two signed iPhones and QA Apple Account required. Local revisions and converter state covered. |
| [TC-0123 Sync offline favorites changes after reconnecting](../TestCases/integrations/TC-0123.md) | Blocked | Two signed iPhones and QA Apple Account required. Local revision order covered. |
| [TC-0124 Restore a custom or deliberately empty list on a new iPhone](../TestCases/integrations/TC-0124.md) | Blocked | New-device restore requires signed CloudKit on two iPhones. Local empty-list merge covered. |
| [TC-0125 Scroll to the ninth currency above the tab bar](../TestCases/gestures/TC-0125.md) | Pass | Native ninth Converter row scroll and input, also at maximum text size. |
| [TC-0126 Read a converted History row in order at accessibility text sizes](../TestCases/accessibility/TC-0126.md) | Pass | Native converted History rows at accessibility size and maximum-size History layout. |
| [TC-0127 Create and edit an operation with the keyboard open at large text sizes](../TestCases/accessibility/TC-0127.md) | Pass | Native Russian editor on iPhone SE at maximum text size. |
| [TC-0128 Read category amounts and shares and return from details at large text sizes](../TestCases/accessibility/TC-0128.md) | Pass | Native accessible category detail and return, including iPhone SE maximum text size. |
| [TC-0129 Open a Trend interval and restore the filtered report at large text sizes](../TestCases/accessibility/TC-0129.md) | Pass | Native accessible Trend interval and return, including iPhone SE maximum text size. |
| [TC-0130 Read Settings labels and selected values at large text sizes](../TestCases/accessibility/TC-0130.md) | Not run | Native reporting and manual rates layout at maximum text size. The full Settings value and label matrix was not replayed. |
| [TC-0131 Read and select long currency names while the keyboard is open](../TestCases/accessibility/TC-0131.md) | Pass | Native reporting and manual rate search at maximum text size. |
| [TC-0132 Scroll enlarged History rows and reveal Delete only with a horizontal swipe](../TestCases/gestures/TC-0132.md) | Not run | Native horizontal versus vertical deletion gesture at standard size. The complete maximum-size gesture sequence was not replayed. |
| [TC-0133 Reach, edit, and reorder the last converter currency at maximum text size](../TestCases/gestures/TC-0133.md) | Not run | Native last Converter row and keypad at maximum size, reorder tested at standard size. The full combined sequence was not replayed. |
| [TC-0134 Reach all tabs and return from pushed screens and sheets at maximum text size](../TestCases/accessibility/TC-0134.md) | Not run | Native navigation across several tabs and sheets at maximum size. The manual full tab and VoiceOver walkthrough was not replayed. |
| [TC-0135 Edit the first converter amount while quotes are loading](../TestCases/performance/TC-0135.md) | Pass | Native cold entry with a delayed quote and immediate editing. |
| [TC-0136 Verify the privacy manifest and policy link in the release bundle](../TestCases/integrations/TC-0136.md) | Blocked | Debug and Release contain UserDefaults CA92.1. A published policy and support URL configured in the candidate are required for link verification. |
| [TC-0137 Restore an empty personal converter after using Demo mode](../TestCases/functional/TC-0137.md) | Pass | Native intentionally empty personal Converter through Demo and restart. |
| [TC-0138 Switch converter amounts with the keypad open](../TestCases/performance/TC-0138.md) | Pass | Native Converter focus/amount switches and keyboard behavior. |
| [TC-0139 Restore a saved manual rate to a confirmed month](../TestCases/integrations/TC-0139.md) | Pass | Native legacy rate copy, conflict protection, and relaunch. Core covers idempotency and merge. |
| [TC-0140 Enter and paste an amount with the converter keypad](../TestCases/functional/TC-0140.md) | Pass | Native localized decimal, editing keys, and paste. |
| [TC-0141 Use the same currency text color in Settings and expense entry](../TestCases/functional/TC-0141.md) | Pass | Native currency text color in Settings and the editor, including Purple. |

## Evidence scope

The simulator runs used isolated test stores and synthetic receipts and workbooks. Signed CloudKit synchronization, physical Lock Screen behavior, and physical-device accessibility and latency require separate evidence.
