# Split

Split is an iOS app for splitting a restaurant bill. Photograph the receipt and Split reads the items. Tap who had what, and it shows what each person owes: tax and tip are shared in proportion to what each person ordered, and every amount is rounded to the cent while still adding up exactly to the receipt total.

Built with Swift and UIKit, with no third-party dependencies.

<!-- Screenshots: capture with the -demo launch arguments (see "Running the app") and save to docs/screenshots/. -->
| Scan | Review | Assign | Summary | History |
|:---:|:---:|:---:|:---:|:---:|
| <img src="docs/screenshots/scan.png" width="180" alt="Scanning a receipt"> | <img src="docs/screenshots/review.png" width="180" alt="Review screen with parsed items"> | <img src="docs/screenshots/assign.png" width="180" alt="Assigning items to people"> | <img src="docs/screenshots/summary.png" width="180" alt="Summary of what each person owes"> | <img src="docs/screenshots/history.png" width="180" alt="History of saved splits"> |

## Features

- **Scan a receipt** with the document camera, or pick photos from the library. Text is read on device with Vision. A long receipt can be scanned as several pages.
- **Review and fix** what was read: edit, add or delete items, and correct the tax. The tip can be a percentage (with 15/18/20/25% presets) or a fixed amount. If the items don't add up to the subtotal printed on the receipt, Split warns you.
- **Add people** by name. Each gets a color and initials.
- **Assign items**: pick a person, then tap the items they had. An item tapped for several people is shared evenly. Unassigned items are marked, and the summary stays locked until every item has someone.
- **See who owes what**, with each person's items, tax and tip, and share it as plain text to any messaging app.
- **History**: splits are saved on the device. Reopen one to check it or change it, or swipe to delete it.
- **Accessibility and polish**: dark mode, Dynamic Type up to the largest accessibility sizes, VoiceOver labels and announcements, Reduce Motion support, and light haptics.

## Tech

| | |
|---|---|
| Language | Swift 6 with strict concurrency checking |
| UI | UIKit, built entirely in code with Auto Layout (no storyboards) |
| Lists | `UICollectionView` with compositional layout and diffable data sources on every screen |
| Architecture | MVVM with coordinators; Combine for binding view models to views |
| Scanning | VisionKit (`VNDocumentCameraViewController`), PhotosUI (`PHPickerViewController`), Vision (`VNRecognizeTextRequest`) |
| Storage | Core Data |
| Money | `Decimal` throughout, never `Double` |
| Tests | Swift Testing: 138 tests, plus parameterized cases |
| Requirements | iOS 17+, Xcode 26 or later. No third-party libraries. |

## Running the app

1. Open `Split.xcodeproj` and run the **Split** scheme on an iPhone simulator.
2. To run every test (app and package): **Product → Test** in Xcode, or:

   ```sh
   xcodebuild test -scheme Split -destination 'platform=iOS Simulator,name=iPhone 17'
   ```

   The split math and parser also run on their own on macOS, in about a second:

   ```sh
   cd Packages/SplitKit && swift test
   ```

3. **Demo screens:** in debug builds, a launch argument opens a screen filled with sample data. It uses a throwaway in-memory store, so your saved splits aren't touched:

   ```sh
   xcrun simctl launch booted com.davin.Split -demo review   # or people, assign, summary, history
   ```

   In Xcode, add `-demo summary` under *Edit Scheme → Run → Arguments*.

The document camera needs a real camera, so in the simulator Split offers the photo picker instead. To try scanning there, drag a receipt photo onto the simulator window to add it to Photos.

## Project structure

```
Split/                     The app
├── App/                   AppDelegate, SceneDelegate, AppCoordinator, AppDependencies
├── Features/              One folder per screen: view controller, view model, cells
│   ├── History/  Review/  People/  Assign/  Summary/  Scan/
├── Services/              Vision text recognition, camera permission
├── Persistence/           Core Data model, managed objects, SplitRepository
└── Shared/                Formatting (money, plurals), state (BillDraft), reusable UI
Packages/SplitKit/         Models, split math, receipt parser (no UIKit)
├── Sources/SplitKit/      Models/  Splitting/  Parsing/
└── Tests/SplitKitTests/   Math and parser tests, 6 sample receipts in Fixtures/
SplitTests/                View model, repository and Vision tests
```

## How the receipt parser works

Vision returns text as separate boxes, each with a position on the page. Two steps turn those boxes into items.

**1. Rebuild the lines** (`TextLineAssembler`). On a receipt, an item's name and its price are usually two boxes at opposite edges of the paper. Boxes that overlap vertically by at least half a line are treated as one row and read left to right, so `Burger` and `12.50` become `Burger 12.50` again. Matching by overlap instead of exact position means a slightly tilted photo still lines up.

**2. Parse the lines** (`ReceiptParser`), a rule-based pipeline:

1. **Normalize.** Fix common OCR misreads inside prices: `O` read for `0`, `l` or `I` read for `1`, a leading `S` read for `$`, `12 . 50` with stray spaces, and `12,50` with a decimal comma. Also strip dot leaders (`Burger ........ 12.50`) and tax flags (`12.50 T`).
2. **Find the price.** A line ending in an amount is split into a label and a price. `-3.00`, `(3.00)` and `3.00-` are all read as discounts.
3. **Pair columns.** Vision sometimes reads a receipt column by column, returning five names followed by five prices. Price-only lines are matched back to the labels before them.
4. **Classify** each priced line as an item, discount, subtotal, tax, tip, total, or noise. The order of the checks matters: "Subtotal" contains "total", so subtotal is checked first. Noise includes addresses, phone numbers, dates, card and change lines, and "thank you".
5. **Assemble.** Items stop at the first total, so card slips and "change due" lines below it are never read as items. A tip guide ("18% … $8.10, 20% … $9.00") is recognized and ignored. Several tax lines are added together. Quantities like `2 x Coffee`, `2 @ 2.50` and `Coffee x2` are read, and the first plain-text line above the items becomes the restaurant name.

**Why rules instead of machine learning?** Rules run instantly on the device and need no training data. When a receipt parses wrongly, it becomes a new test case, and the fix is a few lines that can be reviewed. The parser is tested against six realistic receipts (`Fixtures/`): a clean diner bill, messy OCR, price columns read separately, quantities with discounts, a bar tab with a printed tip, and a receipt with several taxes and lots of noise.

If the scanned items don't add up to the printed subtotal, the Review screen warns you, so a misread line gets caught before anyone pays.

## How the split math works

`SplitCalculator` is a pure function from a `Bill` to what each person owes. It works in three steps.

**1. Items.** A shared item is split evenly among the people sharing it.

**2. Tax and tip.** These are shared in proportion to each person's item subtotal, not split evenly. Someone who had a $40 steak pays more of the tip than someone who had a $10 salad, as they would if they'd paid separately. For example, with subtotals of $20 and $22 out of $42, a $4.20 tax splits as $2.00 and $2.20. A percentage tip is taken on the subtotal before tax.

**3. Rounding.** Every amount must be whole cents, and the shares must add up to exactly the receipt total. Rounding each share on its own fails, because $10.00 ÷ 3 rounds to 3 × $3.33 = $9.99. Split handles this in two parts:

- **Largest remainder** (`CentAllocator`). Round every exact share down to a cent, then give the leftover cents one at a time to the shares that lost the most in rounding. $10.00 three ways becomes $3.34 + $3.33 + $3.33. No share is ever more than a cent from its exact value, and the total always matches.
- **A rounding ledger** (`RoundingLedger`). When shares tie, the extra cent must still go to someone, and it shouldn't always be the same person. Split three $10 items three ways and the first person would pay $10.02 while the others pay $9.99. The ledger keeps a running record of how far each person has been over- or undercharged by rounding, across items, tax and tip. Each leftover cent goes to whoever has been undercharged the most so far, so over the whole bill everyone ends up within a cent of their exact share.

Edge cases are handled deliberately:

- Someone whose discounts are bigger than their items is treated as having a zero subtotal for tax and tip, rather than being "owed" tax.
- If every subtotal is zero, tax and tip are split evenly, so no money disappears.
- The calculator refuses to split while any item is unassigned. It reports exactly which items those are, and the app points them out.

The math is tested with hand-checked examples, rounding edge cases (1¢ across three people, $10 three ways, negative totals), and randomized tests. One generates 100 random bills and checks that the shares always add up exactly to the totals, in whole cents. Another runs 50 random allocations and checks that no share is ever more than a cent from its exact value.

## Design decisions

**SplitKit is a separate package with no UIKit.** The models, math and parser don't need an iPhone, so they live in a local Swift package. The package boundary means the app can use SplitKit, but SplitKit can never depend on app code. Its tests also run on macOS in about a second.

**`Decimal` for money.** `Double` can't represent 0.10 exactly, so `0.1 + 0.2 != 0.3`. Every amount is a `Decimal`, built from strings rather than number literals, and stored in Core Data as a decimal attribute.

**MVVM with coordinators.** View controllers only display state and pass along taps. The decisions live in `@MainActor` view models, which are tested without any UI. An `AppCoordinator` owns navigation: no screen knows which screen comes next, so reopening a saved split can build Review → People → Assign → Summary in one go. The screens of one split share a single `BillDraft`, so a change on one screen shows up on the others immediately.

**Services behind protocols.** Text recognition, camera permission and storage are protocols, so view models are tested with fakes. One integration test still runs real Vision on a receipt drawn in code, to prove the coordinate conversion, line assembly and parser fit together.

**Assigning works like a paintbrush.** You pick a person, then tap their items. Each person usually had two or three items, so this takes about one tap per item, where opening a picker for every item would take three or four. Items stay in receipt order instead of moving into an "assigned" section, so rows don't jump while you're tapping. Each person's running total comes from the real calculator, so it matches the summary to the cent.

**Core Data stays inside the persistence layer.** Managed objects belong to one thread, so the rest of the app only sees SplitKit's value types (`Bill`, `Person`), which are safe to pass between threads. All reading and writing happens on background contexts. Item order is kept in an explicit position number rather than an ordered relationship. The bill's total is stored with it, so the history list doesn't load every item. Tests run against SQLite at `/dev/null`: an in-memory store of the same type the app uses.

**Concurrency.** The project uses the Swift 6 language mode. Vision runs in a `@concurrent` function, so it never blocks the main thread. The photo picker and document camera delegates are wrapped in a single `async` call that returns the images, or `nil` if the user cancels. Reading a receipt is cancelled if you leave the screen.

**Accessibility is part of each screen, not a final pass.** Rows with an amount on the right move the amount below the name at accessibility text sizes. The bottom button bar stops growing at a set size and offers the Large Content Viewer instead, as iOS tab bars do. VoiceOver announces changes that would otherwise go unnoticed ("Ana added to Pizza"). Light-mode warning text uses a darker orange that passes WCAG AA contrast.

## Known limitations

- **A leading number is read as a quantity.** "7 Layer Dip 9.50" becomes 7 × "Layer Dip". It's easy to fix on the Review screen, but the parser can't tell the two apart.
- **The parser expects English, US-style receipts.** Decimal commas are handled, but labels like "MwSt" or "Summe" aren't recognized.
- **Shared items are split evenly.** There's no way to say one person had two-thirds of the pizza.
- **Unsaved changes are discarded without asking.** Backing out of a split you haven't saved loses it without a confirmation.
- **iPhone only, and one currency** (the one for the device's region).
- **Only on-device storage.** There's no sync between devices.

## What I'd improve next

- **Parser:** use Vision's per-character confidence to flag doubtful prices on the Review screen. Learn a quantity versus a name number from the line's arithmetic (quantity × unit price = line price). Add a receipt fixture for each new failure seen in real use.
- **Uneven shares:** let an item be split by portions (2 slices of 3) or by fixed amounts.
- **Payments:** a "Request" button per person that pre-fills an amount in a payment app.
- **Sync:** `NSPersistentCloudKitContainer`, so history follows you across devices.
- **Localization:** move the strings into a String Catalog (they already use `String(localized:)`), and add parser rules for other languages.
- **Tests:** XCUITest flows for scan → summary, and snapshot tests of each screen in dark mode and at large text sizes.
- **iPad:** a split-view layout with the items and the summary side by side.
