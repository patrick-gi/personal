# App Store listing copy (draft)

Check every field against current App Store Connect limits before entering it.

**App name (30):** Hinova LoveQuest
**Subtitle (30):** Couples games to reconnect
**Primary category:** Lifestyle · **Secondary:** Entertainment
**Age rating:** answer the questionnaire honestly. Content is romantic and suggestive but not explicit, so a 17+ rating is likely appropriate for "mature/suggestive themes". Confirm in App Store Connect.

**Promotional text (170):**
Eleven cozy games for two, 650 original prompts, no account and no internet needed. For new couples getting closer and long-time partners reconnecting.

**Description:**

Rediscover the love that brought you together.

Hinova LoveQuest is a collection of games for two, played together on one phone or iPad. Whether you're just getting to know each other or have been together for decades, it gives you easy, warm ways to talk, laugh and feel closer. Both of you choose to play, and either of you can skip anything.

ELEVEN GAMES FOR TWO
• Getting Closer: questions that deepen gradually, for two people early on
• Reignite the Spark: romantic prompts and small shared activities
• Fall in Love Again: relive your favorite memories together
• Know Your Partner: predict each other's answers, then reveal together
• Romantic Truth or Dare: choose your comfort level, skip freely
• The Unspoken: guided listening and gentle sharing
• Love Language Challenge: practice showing appreciation
• Date Night Roulette: spin for an offline date idea
• Build Our Future: dream and plan as a team
• Walk in My Shoes: see everyday situations from both sides
• 30 Days of Love: one small daily activity, at your own pace

PLAY TOGETHER FROM DIFFERENT PLACES
• Invite your partner through Game Center and play the same game live on two phones
• Turns and reveals stay in sync; typed answers stay hidden until you both tap Reveal
• Needs internet only for remote play. Everything else works offline

MADE FOR REAL COUPLES
• Tell it where you are together, and it picks cards that fit
• 650 original, curated prompts and activities
• Comfort levels from gentle to bold, and you can skip anything, anytime
• No scores, ever. LoveQuest never rates your relationship
• Optional relationship goals tailor which cards come first

PRIVATE BY DESIGN
• No account, no sign-up
• Works fully offline after installation (remote play needs internet)
• Your progress and reflections stay on your device
• No ads and no tracking

FREE TO START
Every game includes free cards. Unlock more with one-time purchases, not subscriptions: the Full Core Library, the Romantic and Marriage Reconnection expansions, the full 30 Days of Love, or the All-Access Bundle with everything at launch.

LoveQuest is for entertainment and is not a substitute for counseling or therapy.

**Wording rule:** describe LoveQuest as helping two people who both want to get closer. Never say or imply it makes someone fall in love, wins someone over, or works on a person who hasn't chosen to play. Apple review and users would both rightly object.

**Keywords (100):** couples,relationship,date night,romance,marriage,love language,questions,truth or dare,games for two

**Support URL:** [required: simple static page]
**Privacy Policy URL:** [required: publish Docs/PRIVACY_POLICY.md]
**Marketing URL:** optional

## In-app purchase display names and descriptions

| Product ID | Display name | Description (≤ 55) |
|---|---|---|
| `<bundle>.core_library` | Full Core Game Library | Base content of all eleven games |
| `<bundle>.romance_pack` | Romantic Expansion | 30 romantic cards in three games |
| `<bundle>.reconnect_pack` | Marriage Reconnection | 40 reconnection cards in four games |
| `<bundle>.thirty_days` | Full 30 Days of Love | All 30 days plus 20 bonus activities |
| `<bundle>.lifetime` | All-Access Bundle | Everything available at launch |

Each in-app purchase needs a review screenshot of the store screen.

## App Privacy ("nutrition label") answers, based on the current implementation

- **Data collection:** "No, we do not collect data from this app." The app transmits nothing to the developer. Data kept only on device is not "collected" under Apple's definition, and Apple-processed purchases are covered by Apple.
- **Remote play (Game Center):** match messages (display name, card IDs, taps, and Know Your Partner text after both reveal) go device to device through Apple's Game Center network and never reach HinovaIQ, so they should not count as "collected" either. *To confirm before submission:* re-read Apple's current App Privacy guidance on data sent through Apple services, and note in App Review notes that remote play uses Game Center with no developer server.
- **Capabilities:** enable Game Center for the App ID in the Apple Developer portal, and turn on Game Center for the app in App Store Connect. `LoveQuest.entitlements` already requests it.
- **Tracking:** No.
- Re-check these answers if any SDK, analytics or network call is added.

## Screenshots to prepare

iPhone 6.9" and iPad 13" (check the current required sizes). Suggested frames: welcome screen, game library, prompt card, Know Your Partner reveal gate, Date Night Roulette result, 30 Days grid, Journey milestones, Premium store with Restore Purchases.
