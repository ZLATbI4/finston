# Version 1.0 prerelease exploration

Date: 2026-12-03

## Charters

- Explore an existing personal ledger across a calendar change, the Heisei–Reiwa boundary, and offline relaunch. Compare historical rates, History totals, Analytics buckets, and exports for the same physical dates.
- Explore empty and populated ledgers on an isolated simulator. Vary localization, text size, missing exchange rates, and personal and Demo transitions. Look for inaccessible controls, incorrect amounts, and profile data leakage.
- Inspect the Release archive and App Store materials against Apple's current submission requirements. Check app and widget resources, deployment target, privacy declarations, and listing assets.

## Observations

- The baseline macOS core suite passed 39 tests with no skips. The new calendar probes exercise cases beyond that suite.
- The repository had no privacy manifest or public support and privacy URLs. The app uses private `UserDefaults` storage for preferences, converter input, and sync state. [Apple required reasons](https://developer.apple.com/documentation/bundleresources/app-privacy-configuration/nsprivacyaccessedapitypes/nsprivacyaccessedapitype)
- Three focused core tests reproduced calendar-dependent key changes, loss of a stored conversion, and the Japanese month reconstruction error. After the fix, 41 core tests passed. The test matrix included Gregorian, Buddhist, Japanese, and Hebrew calendars, a Bangkok purchase crossing the UTC month boundary, a saved manual override and average, and Japanese Trend buckets across April and May 2019.
- The Analytics year picker stored only the displayed year number. A Japanese calendar probe returned Heisei 31 for April 2019 and Reiwa 8 for the current year. The old numeric range excluded 2019, and subtracting era year numbers could not select the intended year. The picker now keeps each year period's physical start date. [TC-0061](../TestCases/integrations/TC-0061.md)
- HTTPS responses from Frankfurter contained positive EUR, THB, and IDR observations dated 2026-12-03. The ECB fallback provided USD and IDR on the same latest publication day, 2026-12-02. Service probes sent currency codes only. Provider precedence, missing quotes, and offline reuse were exercised separately with synthetic data.
- The App Store screenshot archive passed ZIP integrity and image checks. All 65 captures were opaque JPEGs at 1320 × 2868, five per locale. Metadata length checks passed for all 13 locales and both English alternatives.
- Local iPhone archives built using Xcode 27.2. The development signature passed bundle verification. Local App Store export failed because Xcode did not find App Store provisioning profiles for the app and its widget. The public privacy and support pages were pending publication at the time. [Release verification](../../docs/plan.md#publication-readiness-on-2026-12-08)
- On iPhone SE (3rd generation) with iOS 27.2, the same ledger retained its 1.80 USD conversion after switching from Gregorian to Buddhist. The Japanese year picker offered Heisei and showed 20 USD across the two 2019 entries. The following year showed 42 USD.
- The four narrow-screen cases passed in dark appearance at maximum Dynamic Type. Screenshots showed both lines of the Russian expense editor heading, converted History amounts, and exact amounts in the Trend list. The ninth converter row could open the decimal keypad.
- The converter preserved an intentionally empty personal favorites list after relaunch and a Demo round trip. Adding the first currency from the empty state worked. [TC-0137](../TestCases/functional/TC-0137.md)
- The iOS 27.2 export produced an English A4 PDF and a UTF-8 CSV. The actual files contained the expected 13 USD Food and 7 USD Health expenses. The rendered PDF displayed a 20 USD total, shares of 65% and 35%, both rows, and a page number.
- The full iOS 26.5 regression passed 62 UI tests without skips or reported runtime warnings. The serial baseline was stopped to switch to the updated candidate. The first parallel invocation was interrupted during runner setup. A fresh build under a temporary parallel scheme completed. Targeted checks of the Japanese year filter and updated Converter cold-quote test passed on the final revision. The iPhone 13 Simulator first boot stalled during the Release launch. A simulator restart recovered the environment and Release displayed Russian History. iOS recognized the unchanged income quick-entry URL.
- Apple's current screenshot specification identifies the medium Dynamic Island iPhone size. A separate native English (U.S.) screenshot was captured and visually inspected on iPhone 17 Simulator. Its dimensions are 1206 × 2622 and it has no alpha channel. [Screenshot](../../docs/aso-screenshot-medium-en-US.jpg) · [Apple screenshot specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/)
- All four dedicated simulators were verified shut down afterward. The XCTest device set contained no remaining clones for the prerelease run.

## Release decision

No-go for App Store submission. The main simulator regressions and local archives pass. Public privacy and support pages remain open. Store export is blocked by distribution provisioning for both bundle identifiers. The development archive lacks a production CloudKit container, so the two-device sync and restore promises remain unverified on release hardware. The follow-up build can recover ambiguous non-Gregorian overrides after user confirmation. [Release verification](../../docs/plan.md#publication-readiness-on-2026-12-08) · [TC-0139](../TestCases/integrations/TC-0139.md)
