# Architecture

## Layers

```
┌───────────────────────── LoveQuest (iOS app target) ─────────────────────────┐
│ Features/  Onboarding · Home · Games · ThirtyDays · Journey · Store · Settings│
│ DesignSystem/  Theme (brand colours, serif type, button/card styles)          │
│ App/  LoveQuestApp → AppModel (composition root, injected via .environment)  │
│ Core/ Persistence (SwiftData LocalStore) · Purchases (StoreKit 2)            │
│       Notifications (local reminders) · Audio (sound + haptics)              │
└──────────────────────────────────┬───────────────────────────────────────────┘
                                   │ depends on
┌──────────────────────── LoveQuestCore (Swift package) ───────────────────────┐
│ Models · ContentLibrary + ContentValidator · content.json (650 items)        │
│ GameSession state machine · PromptDeck · SeededGenerator · SessionSnapshot   │
│ StoreProduct · EntitlementPolicy · EntitlementReconciler                     │
│ Milestones · ThirtyDayProgress · BrandPalette (WCAG contrast)                │
└──────────────────────────────────────────────────────────────────────────────┘
```

The core has no UIKit, SwiftUI, SwiftData or StoreKit imports, so all game rules, content rules and entitlement rules are unit-tested on any platform, Linux included.

## Game engine

`GameSession` is a value-type state machine. Views render `session.phase` and send `SessionAction`s; invalid actions are rejected and change nothing.

| Mechanic | Games | Flow |
|---|---|---|
| `turnPrompts` | Reignite the Spark, Fall in Love Again, The Unspoken, Love Language, Build Our Future, Walk in My Shoes | handoff → card → next/skip → handoff (other partner) |
| `truthOrDare` | Romantic Truth or Dare | handoff → choose truth/dare → card → next/skip |
| `prediction` | Know Your Partner | handoff → private answer → hidden handoff → private guess → both confirm → reveal → next (roles swap) |
| `roulette` | Date Night Roulette | idle → spin → result → accept (finish) or spin again |
| `daily` | 30 Days of Love | chosen day's card → done/skip → finish |

Every mechanic supports **skip, pause/resume and end** in every phase. When the deck is used up the phase becomes `.exhausted`, which offers reshuffle, finish or Premium.

**Randomness** comes from `SeededGenerator` (SplitMix64), seeded per session. Tests use fixed seeds. The deck order and RNG state are saved in snapshots so a restored session continues identically.

**Content selection:** unlocked by entitlement → allowed by comfort level, categories, duration and explicit IDs → items matching the couple's goals shuffled first, then the rest.

**Duration** (5, 10 or 20 minutes) is a soft target. Paused time doesn't count. When time is up, a note appears and play can continue.

## Privacy of typed answers

- Prediction answers live only in two private properties of `GameSession`. They are never part of `SessionPhase`, `SessionSnapshot` or any `@Model`.
- They are cleared on next, skip, end and finish. Snapshots taken mid-round put the card back on the deck and restart at the handoff.
- Text fields use `.privacySensitive()` and `.autocorrectionDisabled()`, so the keyboard doesn't learn intimate words. A cover view hides private phases when the app goes inactive (app switcher).
- Reflections are saved only when the couple taps **Save reflection**.
- Nothing is logged. The app has no `print` or `os_log` calls with content.

## Persistence

SwiftData, local only (`cloudKitDatabase: .none`). The store sits in `Application Support/LocalData`, which uses `FileProtectionType.completeUntilFirstUserAuthentication` and is **excluded from backups**.

| Model | Purpose |
|---|---|
| `UserProfile` | onboarding flag, goals, nicknames, defaults, sound/haptics/reminder settings |
| `SessionRecord` | completed card IDs, skip count, duration (participation only) |
| `SavedReflection` | explicitly saved reflections |
| `ThirtyDayEntry` | completed days |
| `ActiveSessionRecord` | encoded `SessionSnapshot` for state restoration |
| `FavoritePrompt` | hearted content IDs (shown on Home and in Journey) |

The app pauses and saves the session whenever the scene leaves `.active`, so a terminated session reappears as **Continue where you left off**. "Erase local data" deletes all six models and cancels reminders.

## Purchases (StoreKit 2)

`PurchaseManager`:
- loads the five non-consumables with `Product.products(for:)` and shows `displayPrice`;
- `purchase()` handles `.success(.verified)` (finish, then refresh), `.success(.unverified)` (no unlock, not finished), `.pending` (Ask to Buy or SCA), `.userCancelled` and thrown errors, with offline-aware messages;
- observes `Transaction.updates` from launch, finishing verified transactions and applying revocations (refunds);
- finishes `Transaction.unfinished` at launch;
- `restorePurchases()` calls `AppStore.sync()` only on an explicit tap;
- reconciles `Transaction.currentEntitlements` through `EntitlementReconciler`:
  - **online:** StoreKit's verified set is authoritative (refunds remove access);
  - **offline:** StoreKit results can only *add* to the cache, never remove from it;
  - **unreadable:** the cache is used.

The cache is a JSON `EntitlementSnapshot` in the **Keychain** (`AfterFirstUnlockThisDeviceOnly`). It is written only from verified StoreKit results and overridden whenever the device is online, so a hand-edited preference can never unlock content by itself. It survives "Erase local data" on purpose, because purchases belong to the Apple Account.

**Entitlement map:** `core_library` → base content of all games · `romance_pack` → 30 cards · `reconnect_pack` → 40 cards · `thirty_days` → days 11 to 30 and 15 bonus activities · `lifetime` → everything. Overlap notices appear before any purchase that duplicates owned content, and fully covered products show "Included" with no buy button.

## Feel

- Prompt cards flip in (3D rotation with a spring) and can be swiped: right = done, left = skip, with a light haptic tick when the swipe passes the threshold. With Reduce Motion on, cards fade instead of flipping and swipes don't rotate. The buttons and VoiceOver actions (Done, Skip, Save to favorites) do the same things.
- Sound effects and the ambient music are both **off by default**. The ambient track (`ambient.wav`) is an original 24-second loop synthesized by `Tools/generate_audio.py`, so there is no licensing question. Once turned on in Settings it fades in during a game session, fades out on pause, summary and background, and respects the silent switch (`.ambient` audio session).

## Accessibility

- Semantic colours come from `BrandPalette`. Every text/background pair is checked by `ContrastTests` for WCAG AA (4.5:1). Rose and gold on cream fail AA, so they are used only decoratively.
- Dynamic Type everywhere through text styles (`.largeTitle`, `.title2` and so on, with serif design).
- VoiceOver labels and hints on custom controls. Decorative images are hidden, and day cells announce locked/completed state.
- Reduce Motion swaps card slide transitions for fades.
- 44 pt or larger touch targets, with 52 pt primary buttons.
- Light and dark appearance through adaptive colours.

## Testing

| Suite | Runs where | Covers |
|---|---|---|
| `LoveQuestCoreTests` (44) | `swift test` on macOS or Linux, and Xcode ⌘U | content counts, uniqueness and schema; every game's start/next/skip/pause/exit; prediction privacy; exhaustion; seeded determinism; restoration; entitlements and overlap; offline reconciliation; milestones; contrast |
| `LoveQuestTests` | Xcode, iOS simulator | SwiftData store, restoration without private text, erase keeps purchases, StoreKit purchase/Ask to Buy/failure/refund/restore with `SKTestSession` |
| `LoveQuestUITests` | Xcode, iOS simulator | onboarding without login, game flows, hidden-answer handoff, roulette, erase, store |

## Remote play (Game Center)

`LoveQuestCore/Remote/RemotePlay.swift` holds the protocol and is fully unit-tested on Linux; `LoveQuest/Core/Remote/RemotePlayController.swift` carries it over a `GKMatch`.

- **Handshake:** each side sends `hello(protocolVersion, contentFingerprint, nickname)`. A version or content mismatch stops the session with "Update LoveQuest on both phones".
- **Start:** the host (inviter, player 0) sends `start(config, hostProducts)`. Both phones build the same `GameSession`, so decks match without sending card text.
- **Authority:** the guest sends `request(action)`; the host checks it's the guest's turn (`RemoteSession.isAllowed`), applies it and broadcasts `accepted(seq, action)`. The guest applies accepted actions strictly in sequence, holding out-of-order ones and ignoring duplicates.
- **Turns:** turn steps (ready, truth/dare choice, answer, guess, own reveal) belong to one person; Next, Skip, Pause, Spin and End are open to both.
- **Typed answers:** on an open card (and after a reveal or roulette spin) either person can type an answer; `reply(itemID, text)` goes out at once and both phones show the thread under the card. It lives in memory for that card only (max 40) and is never saved. Know Your Partner's private steps stay sealed until Reveal.
- **Joining with a code:** besides Game Center invites, the host can show a 6-digit code (`RemoteRoomCode`); the partner taps "Join your partner with a code" on Home and types it. Both phones ask `GKMatchmaker.findMatch` for a 2-player match in that code's `playerGroup`, so no invite, notification or Game Center friendship is involved. Protocol version is 2.
- **Private text:** the shared session only holds a placeholder. Each phone keeps its own answer or guess in memory and sends it once as `revealText` after both confirmed the reveal; it's cleared on the next card.
- **Leaving:** `leave` or a Game Center disconnect ends the session on both sides. Finished remote sessions are recorded in Journey without touching a paused local game.
- **Invites:** at every launch the controller signs in to Game Center quietly (no sign-in screen; it's held back until the person starts remote play) and registers a `GKLocalPlayerListener`. GameKit only delivers `player(_:didAccept:)` after both, so without this a first invite opens the app and goes nowhere while the inviter's lobby stays on "Invited".
- **Isolation:** nothing in offline play imports GameKit. The controller is created at launch and listens for invites, but sends nothing until a session is started or accepted.
