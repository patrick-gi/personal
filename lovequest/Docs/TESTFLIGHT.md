# TestFlight instructions

These steps need HinovaIQ LLC's Apple Developer account and a Mac with Xcode 16 or later. Nothing here has been run yet.

## One-time setup

1. **Enroll** HinovaIQ LLC in the Apple Developer Program (organization enrollment needs a D-U-N-S number). The fee is about $99/year; check current pricing.
2. **Register the bundle ID** (for example `com.hinovaiq.lovequest`) in Certificates, Identifiers & Profiles. No special capabilities are needed. In-App Purchase is enabled by default.
3. If the bundle ID differs from `com.hinovaiq.lovequest`, update `project.yml`, `LoveQuest/Resources/LoveQuest.storekit` and `StoreProduct.defaultBundleIdentifier`.
4. Set `DEVELOPMENT_TEAM` in `project.yml` to the Team ID, then run `xcodegen generate`.
5. In **App Store Connect**, create the app record, then accept the Paid Apps agreement and complete banking and tax details. Purchases can't be tested in the sandbox until this is done.
6. Create the five **non-consumable** in-app purchases with the exact product IDs from `Docs/APP_STORE_LISTING.md`, set prices (proposed: $14.99, $2.99, $4.99, $4.99, $29.99), and add display names, descriptions and review screenshots.

## Each build

1. Bump `CURRENT_PROJECT_VERSION` (and `MARKETING_VERSION` for new versions).
2. Run **⌘U** and confirm all tests pass on an iOS 17 simulator.
3. Choose **Product › Archive** with the "Any iOS Device" destination.
4. In the Organizer, choose **Distribute App › App Store Connect › Upload**.
5. Wait for processing, then answer the export compliance question. `ITSAppUsesNonExemptEncryption` is already `NO`: the app uses no encryption beyond Apple's.
6. **Internal testing:** add team members, who can install with the TestFlight app.
7. **External testing:** create a group and submit the build for Beta App Review with test notes (see below).

## Suggested test notes for testers

- Play each of the ten games: start, next, skip, pause, exit.
- Know Your Partner: confirm the answer is hidden while passing the device and only shows after both partners agree.
- Turn on **Airplane Mode** and play free games. Buy something in the sandbox, force-quit, then reopen offline: purchased cards should still be unlocked.
- Kill the app mid-session, reopen, and choose **Continue**.
- Sandbox purchases: buy, cancel, Ask to Buy (pending), refund (from the sandbox account settings), and Restore Purchases.
- Settings › Erase local data, then Restore Purchases.
- VoiceOver, the largest Dynamic Type size, Reduce Motion, and dark mode.

## Sandbox accounts

Create sandbox testers in App Store Connect › Users and Access › Sandbox. On the device, sign in under Settings › App Store › Sandbox Account.
