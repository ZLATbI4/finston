# Charter

Explore whether Spendi records the same amount that users type or paste with the new regional number formats. Hold the requested amount constant and vary separators, digit scripts, and the expense and manual-rate input boundary.

# Session log

Started 2026-11-30 13:26 +07. Timebox one hour.

### Experiment E1

Call the same parser used by the expense editor and manual rates. Compare normal German decimal input, German grouped input, Indonesian grouped input, and Thai numbering. Keep English and a manually typed exchange rate as controls.

### Observation O1

The shared production parser accepted German 1234,56 as 1234.56 and English 1234.50 as 1234.5. It rejected German 1.234,56, Indonesian 12.345,50, Thai ๑๒๓๔.๕๐, and English 1,234.50. German 1.234 was interpreted as 1.234 instead of 1234. The manual-rate control 0.032 returned 0.032 in German. The probe linked the compiled SpendiCore module and used the same amount-validation function as the two UI entry points.

### Bug reports

BUG-0017. Locale-formatted spending amounts can be rejected or recorded with a different value. Set the region to Germany and paste 1.234 into the amount field. The parser produces 1.234 rather than 1234. In the Thai number system, paste ๑๒๓๔.๕๐. The parser rejects the amount instead of accepting 1234.50. See [O1](#observation-o1) and [TC-0053](../TestCases/functional/TC-0053.md).

### Experiment E2

Retest the failing inputs with native digits and valid local groups enabled for expense amounts. Hold the locale fixed and compare against malformed groups, a manually entered decimal-dot rate, and values with no grouping.

### Observation O2

The corrected production parser produced 1234 for German expense input 1.234, 1234.56 for 1.234,56, 12345.5 for Indonesian 12.345,50, and 1234.5 for Thai ๑๒๓๔.๕๐ and English 1,234.50. It rejected 12.34,56 and trailing text. In manual-rate mode, German 1.234 and 0.032 stayed decimal values. An iOS 26.2 XCUITest entered 1.234 in the German expense editor and verified that History showed 1.234,00.

### Findings summary

BUG-0017 was reproduced and fixed at the shared input boundary. [TC-0053](../TestCases/functional/TC-0053.md) retains the German History regression and core cases for Indonesian grouping, Thai digits, malformed input, and manual rates. The device-level scenario used the simulator. The Thai and Indonesian values were exercised directly against the production parser.

Closed 2026-11-30 13:32 +07. The charter's amount and manual-rate cases returned the expected values.
