# Release checklist

Status key: ✅ done here · ⬜ needs the owner, a Mac or Apple credentials

## Build and code
- ✅ Xcode project spec (`project.yml`), SwiftUI app, core package, StoreKit configuration
- ✅ 500 curated items (50 per game), 30 distinct daily activities, validated by automated tests
- ✅ Core package builds and 44/44 tests pass (Swift 6.1, Linux): see BUILD_RESULTS.md
- ⬜ `xcodegen generate`, then build in Xcode 16 for an iOS 17 simulator and fix any compile errors
- ⬜ Run app unit tests and UI tests (⌘U)
- ⬜ Replace the placeholder app icon if desired (current icon is original generated artwork)

## Acceptance tests (spec §10)
- ⬜ Fresh install opens into onboarding with no registration (UI test written)
- ⬜ Free games work in Airplane Mode; purchased content works offline after verification (device test)
- ⬜ All ten games: start, skip, next, pause, exit (core tests ✅; UI spot checks ⬜)
- ⬜ Prediction answers hidden during handoff and revealed only after confirmation (core tests ✅, UI test written)
- ✅ At least 500 unique valid items and 30 distinct daily challenges
- ⬜ Session survives app termination; private answers not retained (core and app tests written; device check)
- ⬜ Purchase success, cancel, pending, refund, restore and offline failure (StoreKit tests written; sandbox and device check)
- ⬜ VoiceOver, Dynamic Type, Reduce Motion manual pass (contrast ✅ by tests)
- ⬜ Erase local data keeps purchase restoration working (app test written)
- ✅ No external backend or API keys

## Apple and business
- ⬜ Enroll HinovaIQ LLC in the Apple Developer Program
- ⬜ Register bundle ID; set Team ID; configure signing
- ⬜ App Store Connect app record; Paid Apps agreement; banking and tax
- ⬜ Create the 5 non-consumable IAPs with final IDs and prices; IAP review screenshots
- ⬜ Publish privacy policy and support pages (static pages are enough), and add the URLs
- ⬜ Age rating questionnaire; App Privacy questionnaire ("Data Not Collected"; verify)
- ⬜ Screenshots (iPhone and iPad sizes), listing copy (draft in APP_STORE_LISTING.md)
- ⬜ Enable Game Center on the App ID and in App Store Connect (remote play)
- ⬜ Test remote play on two real iPhones with different Apple Accounts: invite, every game, Know Your Partner reveal, pause, leave, airplane mode mid-session
- ⬜ TestFlight internal, then external testing
- ⬜ Verify current Apple requirements, pricing and SDK minimums before submission
- ⬜ Owner approval, then Submit for Review (not done by Claude)

## Known limitations and open items
- The app layer has not been compiled. Expect a small number of fixes on the first Xcode build.
- Audio is two short, original synthesized effects (off by default). Nothing autoplays.
- Content is English only.
- Data is excluded from backups (privacy over portability). Progress does not transfer to a new device.
- iPad uses the same layout with a max content width; no iPad-specific design yet.
- The content wording review was done by the author only. A second human review of all 650 items is recommended.
- Remote play uses the inviter's unlocked cards for both people (a guess to confirm). It needs internet and Game Center on both phones; there is no reconnect after a drop yet, the session simply ends.
