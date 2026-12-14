<h1 align="center">
  <img src="docs/finston-overview.jpg" alt="Finston — track income and expenses across currencies" width="100%">
</h1>

<p align="center">
  <strong>iPhone · iOS 26+</strong> &nbsp;·&nbsp; SwiftUI &nbsp;·&nbsp; 13 localizations &nbsp;·&nbsp; Pre-release
</p>

**Finston is a personal expense and income tracker for iPhone.** Log a grocery receipt in euros and a paycheck in dollars, then see how much you spent and earned over the month. You can record entries offline from the first launch. Each entry keeps its original amount and currency. To see totals in another currency, download the relevant rates while online or enter a monthly rate in Settings. Finston is free to use and requires no Finston account.

<p align="center">
  <a href="#inside-finston">Screenshots</a> &nbsp;·&nbsp;
  <a href="#run-locally">Run locally</a> &nbsp;·&nbsp;
  <a href="SUPPORT.md">Support</a>
</p>

## Inside Finston

These iPhone screenshots show the **Purple** theme with sample entries from Demo mode. Select any image for a closer look.

<p align="center">
  <a href="docs/screenshots/history.jpg"><img src="docs/screenshots/history.jpg" width="23%" alt="History in Purple. November income, expenses, and the difference appear above daily entries in their original currencies and US dollars."></a>
  <a href="docs/screenshots/analytics.jpg"><img src="docs/screenshots/analytics.jpg" width="23%" alt="Analytics in Purple. Category emoji and percentages surround the November spending chart. Travel leads at 18.7%."></a>
  <a href="docs/screenshots/converter.jpg"><img src="docs/screenshots/converter.jpg" width="23%" alt="Converter in Purple. Entering 25 euros shows the equivalent in US dollars, Japanese yen, Thai baht, and Polish złoty using demo rates."></a>
  <a href="docs/screenshots/categories.jpg"><img src="docs/screenshots/categories.jpg" width="23%" alt="Settings in Purple. Each expense category shows a transaction count and a pencil button. Add item appears below the list."></a>
</p>

**History** keeps income and expenses on one timeline. Enter an amount, choose a category, and add a receipt, note, or tags. The next expense starts with your last currency and payment method. Search notes and tags or filter by payment method to find an entry again.

**Analytics** shows where the money went. Tap a category on the chart to highlight it in the list, then use the chevron to see the individual transactions. Switch to **Trend** to follow spending day by day. For a trip, set a custom date range and export just those entries as Excel, CSV, or PDF.

**Converter** lets you compare a price across your favorite currencies. Tap an amount and enter a value to update the other rows. Once the app has downloaded rates for those currencies, you can keep using them offline, even after closing and reopening the app. The date under the list shows when the rates were published. Demo mode includes sample rates you can try offline immediately.

**Settings → Categories** shows how many entries use each category. Tap **[Add item](docs/screenshots/add-category.jpg)** to create one with an emoji, or open a category to add subcategories. When you retire a category, you can move its transactions to another one.

## More ways to use Finston

| If you want to… | In Finston |
| --- | --- |
| Log a purchase from the Lock Screen | Add the Expenses widget to see today’s total and open a new expense. The Income widget opens a new income entry. |
| Bring an existing ledger | In **Settings → Import data**, choose an Excel file from Finston or Money Manager. Review possible duplicates and match categories and payment methods before importing. |
| Export your full history | Choose **Settings → Export data** for all dates and both income and expenses. Excel files can be imported back into Finston. Receipt photos, tags, and settings stay outside the workbook. |
| Change the look | In **Settings → Appearance**, follow the system or choose Light, Dark, Purple, Notes, Sage, Sakura, Lagoon, or Graphite. |
| Use a specific exchange rate | Set a manual rate for a currency pair and month. Reports can also use saved monthly averages for earlier periods. |
| Try the app before entering your own records | Tap **Try demo mode** on an empty History screen. Explore sample transactions and charts, then turn Demo mode off in Settings to return to your ledger. |

## Run locally

### On a Mac with an iPhone simulator

1. Download or clone the source and open `Finston.xcodeproj` in Xcode. The project includes its Swift package and demo data. It has been verified with Xcode 27.2.
2. Select the **Finston** scheme and an **iPhone simulator running iOS 26 or later**, then press **⌘R**. If the simulator list is empty, install an iOS Simulator runtime in **Xcode → Settings → Components**.
3. Tap **Try demo mode** on the empty History screen to explore the app.

The simulator works without an Apple developer account, Team ID, or local configuration file.

### On your own iPhone

1. Sign in with your own Apple Account in **Xcode → Settings → Apple Accounts**. A free Personal Team supports local testing and the App Group used by the widgets. [Apple’s iOS capabilities](https://developer.apple.com/help/account/reference/supported-capabilities-ios/)
2. From the project folder, copy the [device configuration template](LocalCloudKit.xcconfig.example).

   ```sh
   cp -n LocalCloudKit.xcconfig.example LocalCloudKit.xcconfig
   ```

3. Open `LocalCloudKit.xcconfig` and replace `YOUR_TEAM_ID` with your own Team ID. This single value configures signing for the app, widget, and UI tests. Xcode derives separate device bundle IDs and the shared widget App Group from it.
4. Connect and unlock your iPhone running iOS 26 or later. Enable **Developer Mode** on the phone if prompted, select it as the **Finston** run destination, then press **⌘R**. Xcode manages development signing.

The device configuration stays on your Mac. iCloud sync is optional. [Existing installations, App Group troubleshooting, and iCloud](docs/plan.md#signed-builds-and-icloud)

### Tests

Run the ledger, exchange-rate, and import tests from the project root. The suite includes synthetic workbooks with fictional accounts.

```sh
swift test --package-path Packages/FinstonCore
```

For native UI tests, simulator setup, and isolated test ledgers, see the [QA guide](QA/README.md#run-the-native-suite). The [requirements](docs/requirements.md) describe app behavior and acceptance criteria.

## Support and license

Open **Settings → Source Code** in Finston to return to this repository. The [GitHub Invertocat](https://brand.github.com/foundations/logo) is a trademark of GitHub, Inc. and identifies the link to GitHub.

[Finston Support](SUPPORT.md) · [Privacy Policy](PRIVACY_POLICY.md) · [Terms of Use](TERMS_OF_USE.md) · [MIT License](LICENSE)
