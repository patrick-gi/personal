# Hinova LoveQuest (offline iOS MVP)

**HinovaIQ LLC** · *Reconnect. Reignite. Fall in Love Again.*

A native SwiftUI couples game for iPhone and iPad. Two partners play together on one device, fully offline, with no account. It includes eleven games, 650 original curated prompts, a "Where are you together?" choice (Getting closer or Already in love), StoreKit 2 one-time purchases, local-only data, and optional real-time play on two phones through Game Center.

> **Status:** source complete for the Week 1 to 3 scope, with Week 4 docs drafted. The pure-Swift core (content, engine, entitlements) **builds and passes 44 tests** on Swift 6.1 (Linux). The iOS app layer has **not been compiled yet**, because that needs Xcode on a Mac. See [Docs/BUILD_RESULTS.md](Docs/BUILD_RESULTS.md).

## What's inside

| Path | What it is |
|---|---|
| `LoveQuest/` | iOS app (SwiftUI, SwiftData, StoreKit 2, UserNotifications, AVFoundation) |
| `Packages/LoveQuestCore/` | Platform-independent Swift package: models, bundled `content.json`, game engine, entitlement policy, journey, colour-contrast checks |
| `Tests/` | App unit tests (SwiftData store, erase, StoreKit purchase/refund/Ask to Buy/restore via `LoveQuest.storekit`) |
| `UITests/` | XCUITest flows: onboarding without login, start/next/skip/pause/exit, private prediction reveal, roulette, erase data, store |
| `Tools/` | Content source files and generators (`generate_content.py`, `generate_audio.py`, `generate_icon.py`) |
| `Docs/` | Architecture, privacy policy draft, App Store listing copy, TestFlight guide, release checklist, build results |
| `project.yml` | XcodeGen spec that generates `LoveQuest.xcodeproj` |

## Getting it running on a Mac

Requirements: macOS 14 or later, Xcode 16 or later, iOS 17 simulator or device.

```bash
brew install xcodegen          # one time
cd LoveQuest
xcodegen generate              # creates LoveQuest.xcodeproj from project.yml
open LoveQuest.xcodeproj
```

1. Select the **LoveQuest** scheme and an iPhone simulator, then press Run. The scheme uses `LoveQuest.storekit`, so the store works locally with no App Store Connect setup.
2. Press **⌘U** to run all tests: core package tests, app unit tests and UI tests.
3. Core tests also run without Xcode: `cd Packages/LoveQuestCore && swift test`.

To sign for a device or TestFlight, set `DEVELOPMENT_TEAM` in `project.yml` (or in Xcode › Signing & Capabilities) to HinovaIQ LLC's Team ID after Apple Developer enrollment.

## Editing content

Prompts live in `Tools/content/<game>.txt`, one item per line: `category|comfort|goals|minutes|text|stage`, where stage is `any`, `new` (fits two people early on) or `established` (assumes shared history). Run `python3 Tools/generate_content.py` to rebuild `content.json`, then `swift test` in the package to validate it (uniqueness, schema, counts, 30 daily activities, free samples, disallowed wording). **Only append lines.** IDs come from line positions, so reordering would change saved progress references.

## Key decisions

- **Bundle ID** `com.hinovaiq.lovequest` and product IDs `com.hinovaiq.lovequest.<suffix>` are placeholders until the real bundle ID is registered. Change them in `project.yml`, `LoveQuest.storekit` and `StoreProduct.defaultBundleIdentifier`. The app derives product IDs from `Bundle.main.bundleIdentifier` at runtime.
- **Free tier:** 25 cards in each of 9 original games, 20 in Getting Closer, plus days 1 to 10 and 5 bonus activities of 30 Days of Love (265 free items in total). Paid packs hold 385 items. The free/paid split of the first 50 lines per game is frozen; appended lines are free for the first 5, then paid.
- **Two audiences:** the optional stage in onboarding and Settings filters out cards that don't fit (for example "our first home" for a new couple) and changes the featured game and Home wording. With no stage chosen, everything shows. Copy says the app helps two people who both want to get closer; it never claims to make anyone fall in love, and the validator rejects wording like "make them fall" or "seduce".
- **Remote play (Game Center):** "Play from different places" on any game's setup screen invites a partner through Game Center. The inviter's device is the referee: both phones build the same deck from the same seed, the guest sends requests, the host applies and broadcasts them in order. Typed Know Your Partner answers leave a phone only after both tap Reveal. No server of our own. Guess to confirm: the deck uses the **inviter's unlocked cards** (free cards plus their purchases) for both people during that session. Offline play never touches GameKit; Game Center sign-in happens only when someone starts or accepts remote play (and quietly at launch after that, so invites arrive).
- **Store data is excluded from backups** because it can hold saved reflections. The trade-off is that progress does not move to a new phone. Revisit this if users ask for it.
- **Swift 5 language mode** for the app target, to keep the first Xcode build low-risk. The core package already compiles with the Swift 6.1 compiler (in Swift 5 mode, tools version 5.10).

See [Docs/ARCHITECTURE.md](Docs/ARCHITECTURE.md) for the full design.
