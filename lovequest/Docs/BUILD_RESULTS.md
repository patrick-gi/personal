# Build and test results

Recorded 6 December 2026. Environment: Linux x86_64 (Ubuntu 24.04) in a cloud container, Swift 6.1.3 (`swift:6.1-noble` Docker image). No macOS, Xcode, iOS SDK or Apple Developer credentials were available.

## What ran, and the results

| Check | Command | Result |
|---|---|---|
| Core package build and tests | `cd Packages/LoveQuestCore && swift test` | ✅ **44 tests, 0 failures** |
| Content generation | `python3 Tools/generate_content.py` | ✅ 500 items, 50 per game, 500 unique texts |
| Syntax check of all 24 app, test and UI-test Swift files | `swiftc -parse <file>` per file | ✅ no syntax errors |
| JSON/plist validity | `python3 -m json.tool LoveQuest.storekit`, `plistlib` on Info.plist and PrivacyInfo.xcprivacy | ✅ valid |
| No logging or network calls in app/core source | `grep` for `print(`, `os_log`, `Logger(`, `URLSession`, `http` | ✅ none found |

Core test output (summary):

```
Swift version 6.1.3 (swift-6.1.3-RELEASE)
Test Suite 'ContentTests' passed            Executed 11 tests, with 0 failures
Test Suite 'ContrastTests' passed           Executed 3 tests, with 0 failures
Test Suite 'EntitlementTests' passed        Executed 8 tests, with 0 failures
Test Suite 'GameSessionTests' passed        Executed 19 tests, with 0 failures
Test Suite 'JourneyTests' passed            Executed 2 tests, with 0 failures
Test Suite 'ValidatorWordMatchTests' passed Executed 1 test,  with 0 failures
Test Suite 'All tests' passed               Executed 44 tests, with 0 failures
```

One defect was found and fixed during this run. The content validator matched "loser" inside "closer" (items `un-023` and `td30-049`), so it now matches whole words, and a regression test was added.

## What could not run, and why

| Check | Blocker |
|---|---|
| Type-check and compile the iOS app target (SwiftUI, SwiftData, StoreKit, UIKit) | Needs Xcode and the iOS SDK on macOS |
| `LoveQuestTests` (SwiftData store, `SKTestSession` purchase/refund/Ask to Buy/restore) | Needs Xcode and an iOS simulator |
| `LoveQuestUITests` | Needs Xcode and an iOS simulator |
| Generating `LoveQuest.xcodeproj` | XcodeGen wasn't available here; run `xcodegen generate` on a Mac |
| Airplane-mode, offline-entitlement, VoiceOver, Dynamic Type and Reduce Motion checks | Need a physical device |
| Sandbox purchases, TestFlight, App Store Connect | Need HinovaIQ LLC's Apple Developer account |

**Not claimed:** the app has not been built, launched or tested on iOS. Expect a few compile fixes on the first Xcode build. The engine and rules underneath it are tested.

## Update: polish, generous free play, favorites (6 December 2026)

| Check | Result |
|---|---|
| `swift test` in `Packages/LoveQuestCore` after raising the free sample to 20 per game and days 1 to 10 | ✅ 44 tests, 0 failures |
| `swiftc -parse` on all app, test and UI-test Swift files | ✅ no syntax errors |

New app code (favorites, last played note, card flip and swipe, ambient music) is in the not-yet-compiled iOS layer, like the rest of the UI. New app tests cover favorites, the last played note, ambient-off-by-default and erasing favorites.

## Update: two audiences and Getting Closer (6 December 2026)

| Check | Result |
|---|---|
| `python3 Tools/generate_content.py` | ✅ 650 items, all unique, 265 free; no existing item changed entitlement |
| `swift test` in `Packages/LoveQuestCore` (stage tags, stage filtering, round order, featured rotation by stage, wording rules) | ✅ 50 tests, 0 failures |
| `swiftc -parse` on all app, test and UI-test Swift files | ✅ no syntax errors |

The onboarding stage step, Settings picker and Home wording are in the not-yet-compiled iOS layer. New app test: the stage is optional and saved.

## Update: real-time remote play over Game Center (6 December 2026)

| Check | Result |
|---|---|
| `swift test` in `Packages/LoveQuestCore`, including 8 new remote play tests (same deck on both phones, turn ownership, forged requests rejected, answers not on the wire before both reveal, out-of-order and duplicate messages, host's library, leaving, handshake) | ✅ 58 tests, 0 failures |
| `swiftc -parse` on all app, test and UI-test Swift files | ✅ no syntax errors |

Not verified here: the GameKit controller and remote play screen (need Xcode), and a real match between two devices signed in to Game Center (needs two iPhones and the Game Center capability on the App ID).

## Update: first real iOS build and test run in the cloud (6 December 2026)

GitHub Actions workflow `LoveQuest iOS` (`.github/workflows/lovequest-ios.yml`) on a `macos-15` runner with Xcode 26.3 and Swift 6.2.4. XcodeGen 2.49 generates the project, which then builds for an iPhone simulator without signing and runs every test.

| Check | Result |
|---|---|
| `swift test` for LoveQuestCore on macOS | ✅ 58 tests, 0 failures |
| `xcodebuild build-for-testing` (app, unit tests, UI tests) | ✅ succeeded |
| App unit tests (LocalStore, PurchaseManager with StoreKit Test) on the simulator | ✅ 17 tests, 0 failures |
| UI tests on the simulator (onboarding, turn game, Know Your Partner hiding, roulette, erase data, store) | ✅ 6 tests, 0 failures |
| LoveQuestCore tests on the simulator | ✅ 58 tests, 0 failures |

Green run: https://github.com/patrick-gi/personal/actions/runs/47674868880

It took three fixes to get green:
- Swift 6.2 flagged an overlapping access in the truth-or-dare draw (`GameSession`). Swift 6.1 on Linux had accepted it.
- `StoreView`'s body was too big to type-check in reasonable time. It is now split into sections.
- Three UI tests tapped buttons that lists only create once they're scrolled into view. The tests now scroll to them.

Still not verified: a real device, sandbox purchases, and a live Game Center match between two phones.
