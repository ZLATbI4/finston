# Charter

Explore the app's localized layouts and calendar-sensitive workflows with isolated iPhone simulator ledgers, a fixed date comparison, and a Money Manager import. Look for visually broken controls, changes to stored dates or rates under another calendar, and mismatched periods or dates on reports.

## Session log

### Experiment E1 — localized screens

Hold the build and synthetic ledger constant while varying the ten supported app languages with their common regions. Review rendered History, Analytics, Settings, and expense entry at normal size. Use the results to choose larger-text and navigation probes.

### Experiment E2 — calendar boundaries

Compare the same instants and workbook in Gregorian and Thai Buddhist calendars using Asia/Bangkok. Separate local year display from persistent exchange-rate keys, Excel dates, and provider ISO dates. Check the Japanese calendar at an era boundary if the same production paths can be exercised.

<a id="observation-o1"></a>

### Observation O1 — 22:10 +07 — BUG — import dates

With identical workbook bytes and Asia/Bangkok, Buddhist calendar parsing skipped rows. Both Buddhist and Japanese parsing changed the stored years and row fingerprints, breaking duplicate matching.

<a id="observation-o2"></a>

### Observation O2 — 22:10 +07 — BUG — persisted rate identity

With a February 29, 2024 purchase of THB 1,500 and a saved Gregorian THB-to-USD manual rate of 0.032, RateBook returned USD 48. Changing only the calendar produced the keys 2567-02 (Buddhist) and 0006-02 (Japanese) instead of 2024-02. Both reported one missing rate. This checks local lookup of a saved rate independently of the historical provider request.

<a id="observation-o3"></a>

### Observation O3 — 22:10 +07 — BUG — Japanese era boundary

In the Japanese calendar, creating a Month from April 30, 2019 extracts Heisei year 31 and discards its era. Calling Month.start reconstructs April 1, 2049 in Reiwa. History captions, report buckets, and any period comparisons using that value can select or label the wrong period. The fixed date probe linked the production Month and RateBook implementations.

<a id="observation-o4"></a>

### Observation O4 — 22:10 +07 — NOTE — importer regression

The new workbook test failed against the baseline with both alternate calendars. After interpreting workbook dates with a Gregorian calendar in the device time zone, the same test passed. It checked every row’s date and fingerprint, zero skips, matched rows, and repeat-import rejection. This is a fix for parsing on import. A separate recovery procedure would be required for previously stored incorrect dates.

<a id="observation-o5"></a>

### Observation O5 — 22:15 +07 — BUG — truncated period labels

The iPhone Air iOS 26.4 run captured History, expense entry, Analytics, and Settings for English, Russian, Thai, Romanian, Bulgarian, Ukrainian, Japanese, Indonesian, German, and Spanish with one synthetic ledger shape. Visual review of all 40 captures found an ellipsis in the third Analytics segment in Romanian and Spanish at standard text size. The Romanian app showed `Interval personaliz…` and the Spanish app showed `Intervalo personali…`. Long receipt captions can wrap. History intentionally truncates secondary note lines. BUG-0024 · [TC-0062](../TestCases/accessibility/TC-0062.md)

<a id="observation-o6"></a>

### Observation O6 — 22:15 +07 — NOTE — Thai date and report display

The iOS 26.4 Thai History screenshot showed November 2569. On iOS 27.0 with the Buddhist calendar, Analytics showed 900 USD in November 2569, 1,100 USD in October 2569, 14,100 USD in year 2569, and 15,600 USD in year 2568. The next-year action returned to 2569. The displayed year offset was correct for the same physical dates.

### Experiment E3 — offline rate fallback

Use an isolated Debug ledger and suppress network refresh through the existing synthetic fixture switch. Prepopulate the ledger and its regular latest-quote cache file. Open History and Analytics, navigate to a closed month with both an average and an override, and relaunch with the same files. The current month contains one purchase with a saved quote and one without a quote.

<a id="observation-o7"></a>

### Observation O7 — 22:19 +07 — NOTE — rates offline

With network refresh disabled on iOS 27.0, History and Analytics reused the saved daily quote after two cold launches. The current subtotal was 50 USD, with the quote date and one missing conversion shown. The previous month totaled 158 USD using the saved average and the manual override. [TC-0063](../TestCases/integrations/TC-0063.md)

<a id="observation-o8"></a>

### Observation O8 — 22:19 +07 — BUG — calendar switching in the app

On the same simulator and with the exact same on-disk ledger and quote cache, the Gregorian run showed 50 USD this month and 158 USD last month. Switching to the Buddhist calendar preserved the 50 USD current subtotal but made the previous month's two saved conversions unavailable. The read-only exploratory test failed its expected 158 USD assertion under Thai settings. [BUG-0022](../README.md#closed-regressions)

<a id="observation-o9"></a>

### Observation O9 — 22:19 +07 — NOTE — custom period retest

Both shortened labels were fully visible in the control on the final iPhone 18 Pro screenshots. Tapping `Interval` in Romanian and `Intervalo` in Spanish opened the respective date filters. [TC-0062](../TestCases/accessibility/TC-0062.md)

## Findings summary

The four-screen rendering matrix covered all ten languages at standard text size. The Thai simulator exercise covered month and year navigation. Gregorian, Buddhist, and Japanese workbook parsing were compared at a fixed time zone. The offline simulator exercised the saved quote cache and monthly rates through relaunch, using a seeded cache and disabled refresh. The Japanese era boundary was covered in the production date probe. Visual review did not include PDFs in every language or the physical Lock Screen.

Four defects were confirmed. The importer and truncated captions were corrected during this session. [BUG-0022 and BUG-0023](../README.md#closed-regressions) were closed in the 2026-12-03 follow-up. The workbook parsing fix is applied to new imports. The exploration used isolated stores and made no changes to previously imported entries.
