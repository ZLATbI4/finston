# Finston agent guide

Finston is a native SwiftUI iPhone app for iOS 26 and later. Open `Finston.xcodeproj` and select the `Finston` scheme.

## Start here

- [Requirements](docs/requirements.md) describes current app behavior and acceptance criteria.
- [QA guide](QA/README.md) has the test commands, isolated data setup, case records, and verification evidence.
- [Implementation plan](docs/plan.md) records completed iterations and signed-device setup.

## Source layout

| Area | Source |
| --- | --- |
| History screen, month selection, search, and filters | [HistoryView.swift](Finston/HistoryView.swift) |
| Timeline, totals, operation rows, and swipe actions | [HistoryTimeline.swift](Finston/HistoryTimeline.swift) |
| Operation entry and editing | [ExpenseEditor.swift](Finston/ExpenseEditor.swift) |
| Shared pickers, search field, and amount display | [LedgerControls.swift](Finston/LedgerControls.swift) |
| Other app screens and profile setup | [Finston](Finston/) |
| Widget extension | [FinstonWidget](FinstonWidget/) |
| Ledger, import, exchange rates, and core tests | [FinstonCore](Packages/FinstonCore/) |
| Native UI tests | [FinstonUITests](FinstonUITests/) |

## Working rules

- For a small, localized change, run only the checks that cover the changed behavior and a smoke check of any directly affected workflow. Expand coverage when the impact is broader or a failure points beyond that workflow. For documentation-only edits, verify the edited text and any changed links.
- Write repository documentation and QA records in English. Maintain all supported app and widget localizations.
- Evaluate app and widget UI changes on the rendered interface with representative content. Include short and long localized labels and values side by side where the layout allows. Check the smallest supported layout and relevant text sizes, including maximum Dynamic Type on app screens. Verify alignment across repeated elements, readability when content wraps, and access to controls.
- Preserve existing ledgers, receipts, preferences, bundle identifiers, the Keychain service, and the quick-entry URL across updates. Use `Decimal` for money. Keep private workbooks, account data, credentials, and simulator data out of the repository.
- Update the requirements and numbered QA cases with behavior changes. Record results in the implementation plan. Follow the [QA record rules](QA/README.md#records-and-verification) for defect closure and device evidence.
### Simulator use

- At the start of each Xcode session, inspect the available devices, device types, and iOS runtimes. Reuse an available device with the required model and OS under its standard Device Hub name. Resolve its UDID from the current inventory for this run.
- Keep up to five permanent devices covering a compact iPhone on the oldest relevant iOS, a Pro, a Pro Max, and a Duo. When a newly available model or iOS runtime would improve coverage, suggest which existing configuration to replace and why. Wait for the user's choice before changing the permanent set.
- Run the [native checks](QA/README.md#run-the-native-suite) on one destination at a time with `-parallel-testing-enabled NO` to avoid runner clones. Use `EXPENSES_TEST_STORE` for isolated ledgers and preserve manual tester data.
- If existing devices cannot cover a required scenario, create one temporary simulator under its standard model name. Record its UDID immediately. After the run, including failure or interruption, shut it down if booted, delete that temporary device by its recorded UDID, and verify removal.
- Record already-booted devices before testing. Shut down reused devices started for the run, verify their final state, and preserve pre-existing and unrelated sessions.

## Skills

| Work | Skill |
| --- | --- |
| Mobile design and SwiftUI layout | [Mobile App UI Design](https://github.com/ceorkm/mobile-app-ui-design) |
| Optional visual references when exploring a new screen or redesign. Compare hierarchy, spacing, and grouping in the iOS examples, then adapt those ideas to Finston’s typography and native SwiftUI controls. | [Awesome Design HTML](https://github.com/yzfly/awesome-design-html/tree/main/assets/ios) (`awesome-design-html`) |
| SwiftUI code review, including state, accessibility, localization, and rendering | [SwiftUI Pro](https://github.com/twostraws/SwiftUI-Agent-Skill/tree/main/swiftui-pro) (`swiftui-pro`) |
| Native XCTest and XCUITest authoring, runner failure triage, and regression verification | [Axiom Testing for Codex](https://github.com/CharlesWiltgen/Axiom/tree/main/axiom-codex/skills/axiom-testing) (`axiom-testing`) |
| Interactive checks on an isolated iOS simulator, navigation by accessibility label, screenshots, and visual comparisons | [iOS Simulator Skill](https://github.com/conorluddy/ios-simulator-skill) (`ios-simulator-skill`) |
| iPhone Duo layout and design review across closed, partially open, and open poses, including safe areas, sheets, and toolbar placement | [iPhone Duo Skills](https://github.com/mirzaaghazadeh/iphone-duo-skills) (start with `iphone-duo-readiness`, then use `iphone-duo-design-review` for visual checks) |
| Exploratory sessions and defect evidence | Use `exploratory-testing` with the [native layout exploration guide](QA/README.md#exploring-layout-changes). [Exploratory Testing Skills](https://github.com/testobsessed/exploratory-testing-skills) provides additional charters. |
| VoiceOver, Dynamic Type, control labels, and contrast | [Mobile Accessibility Testing](https://qaskills.sh/skills/qaskills/mobile-accessibility-testing) |
| Appium device workflows | [Appium Mobile](https://qaskills.sh/skills/thetestingacademy/appium-mobile) |
| Native gestures and gesture conflicts | [Mobile Gesture Tester](https://qaskills.sh/skills/Pramod/mobile-gesture-tester) |
| UI jumps, animation hitches, delayed input, and repeated SwiftUI work | Follow the [motion and responsiveness checks](QA/README.md#checking-motion-and-responsiveness). Use [Mobile Performance Testing](https://qaskills.sh/skills/thetestingacademy/mobile-performance-testing) for baselines. |
| App Store keyword research, competitor positioning, and metadata | [ASO & App Marketing Skills](https://github.com/appeeky/aso-skills) |

For ASO work, use the local marketing context (`app-marketing-context.md`) and keyword research (`docs/aso-keywords.md`) when available. Use Appeeky's [keyword-research](https://raw.githubusercontent.com/appeeky/aso-skills/main/plugin/skills/keyword-research/SKILL.md) workflow for discovery and its [metadata-optimization](https://raw.githubusercontent.com/appeeky/aso-skills/main/plugin/skills/metadata-optimization/SKILL.md) workflow for listing drafts. Record the storefront, evidence source, and observation date for measured keyword data.
