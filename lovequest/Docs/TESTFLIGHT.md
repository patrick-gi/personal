# TestFlight instructions

You don't need a Mac. GitHub builds, signs and uploads the app for you with the **LoveQuest TestFlight upload** workflow (`.github/workflows/lovequest-testflight.yml`). It only runs when you start it yourself. Never paste keys or passwords into a chat; they go only into Apple's and GitHub's own pages.

## One-time setup (about 30 minutes, all in a web browser)

1. **Find your Team ID.** Go to developer.apple.com › Account › Membership details. Copy the 10-character Team ID.
2. **Register the bundle ID.** Go to Certificates, Identifiers & Profiles › Identifiers › **+** › App IDs › App. Use the description "LoveQuest" and the explicit Bundle ID `com.hinovaiq.lovequest`. Under Capabilities, tick **Game Center** (In-App Purchase is on by default). Then Continue › Register.
3. **Create the app record.** Go to appstoreconnect.apple.com › Apps › **+** › New App. Choose platform iOS, name "Hinova LoveQuest", primary language English (U.S.), the bundle ID from step 2, and any SKU (for example `lovequest-ios`). Choose Full Access.
4. **Agreements.** Go to App Store Connect › Business. Accept the **Paid Apps** agreement and complete the banking and tax forms. In-app purchases can't be tested until this is done.
5. **In-app purchases.** In your app › Monetization › In-App Purchases, create five **Non-Consumable** products with exactly these product IDs:
   - `com.hinovaiq.lovequest.core_library`: Full Core Game Library ($9.99)
   - `com.hinovaiq.lovequest.romance_pack`: Romantic Expansion Pack ($2.99)
   - `com.hinovaiq.lovequest.reconnect_pack`: Marriage Reconnection Pack ($3.99)
   - `com.hinovaiq.lovequest.thirty_days`: 30 Days of Love ($3.99)
   - `com.hinovaiq.lovequest.lifetime`: All-Access Bundle ($12.99)

   Give each a price, a display name and description (see `Docs/APP_STORE_LISTING.md`), and a review screenshot of the Premium screen.
6. **Game Center.** In your app › Services (or Features) › Game Center, make sure it's enabled for the app.
7. **API key for GitHub.** Go to App Store Connect › Users and Access › Integrations › App Store Connect API › Team Keys › **+**. Name it "GitHub LoveQuest" with access **Admin**. Admin is needed so Xcode can create the distribution certificate and profile for you. Download the `.p8` file; Apple lets you download it only once. Note the **Key ID** and the **Issuer ID** shown above the list.
8. **Add four secrets in GitHub.** Go to github.com/patrick-gi/personal › Settings › Secrets and variables › Actions › **New repository secret** and add:
   - `APPLE_TEAM_ID`: the Team ID from step 1
   - `ASC_KEY_ID`: the Key ID from step 7
   - `ASC_ISSUER_ID`: the Issuer ID from step 7
   - `ASC_KEY_P8`: open the `.p8` file in a text editor and paste all of it, including the BEGIN and END lines

   Then delete the `.p8` file from your Downloads, or keep it somewhere safe.

> **Note:** the bundle ID was registered in App Store Connect as `Com.hinovaiq.lovequest`, with a capital C. Apple treats it as the same ID as the lowercase one, so the project uses that exact spelling. In-app purchase product IDs stay lowercase: `com.hinovaiq.lovequest.core_library` and so on.

## Uploading a build

1. Go to GitHub › Actions › **LoveQuest TestFlight upload** › Run workflow. Choose the branch, type `upload` in the confirm box, and run it.
2. It takes about 10 to 15 minutes. Build numbers come from the workflow run number, so each upload is unique.
3. The build appears in App Store Connect › your app › TestFlight after Apple's processing, usually 5 to 30 minutes later. `ITSAppUsesNonExemptEncryption` is already `NO`, so there's no export compliance question.
4. **Internal testing:** add yourself and your team under Internal Testing, then install from the TestFlight app on your iPhone.
5. **External testing:** create a group and submit the build for Beta App Review with the notes below.

Submitting to the App Store itself stays a separate, manual step in App Store Connect.

## Suggested test notes for testers

- Play each of the eleven games: start, next, skip, pause, exit. Try both "Where are you together?" choices.
- Remote play (needs two iPhones with different Apple Accounts, both signed in to Game Center): invite, play a few rounds of each kind of game, Know Your Partner reveal, pause, leave, and turn on Airplane Mode mid-session.
  - Before inviting: both phones have the same TestFlight build installed and opened once, each is signed in to Game Center (Settings › Game Center) with its own Apple Account, and the two Game Center accounts are friends or the invited phone number/email belongs to the other person's Apple Account.
  - Easiest way: on phone A pick a game and tap **Play from different places with a code**. On phone B tap **Join your partner with a code** on the Play tab and type the 6 numbers. No invite or Game Center friendship needed.
  - Typed answers: on a card, type in the box under it and tap Send. It should appear on both phones, and clear on the next card.
  - The invited person taps the invite (the Messages link or the Game Center notification) on the phone that has the build. LoveQuest opens and shows Apple's lobby; the game starts by itself on both phones. If tapping the invite opens the App Store instead, that phone doesn't have the TestFlight build.
- Know Your Partner: confirm the answer is hidden while passing the device and only shows after both partners agree.
- Turn on **Airplane Mode** and play free games. Buy something in the sandbox, force-quit, then reopen offline: purchased cards should still be unlocked.
- Kill the app mid-session, reopen, and choose **Continue**.
- Sandbox purchases: buy, cancel, Ask to Buy (pending), refund (from the sandbox account settings), and Restore Purchases.
- Settings › Erase local data, then Restore Purchases.
- VoiceOver, the largest Dynamic Type size, Reduce Motion, and dark mode.

## Sandbox accounts

Create sandbox testers in App Store Connect › Users and Access › Sandbox. On the device, sign in under Settings › App Store › Sandbox Account.
