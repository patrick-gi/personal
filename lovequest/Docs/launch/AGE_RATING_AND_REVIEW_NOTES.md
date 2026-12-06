# Age rating answers and App Review notes

Prepared for Hinova LoveQuest 1.0 (bundle ID `com.hinovaiq.lovequest`, HinovaIQ LLC). Checked against Apple's current age-rating questionnaire ([App Store Connect Help: Age ratings](https://developer.apple.com/help/app-store-connect/reference/age-ratings), read 2026-12-06). Apple changes this questionnaire from time to time, so re-read each question in App Store Connect before saving.

## Expected result: 16+

The only answer that sets the rating is **Mature or Suggestive Themes: Frequent**, which maps to 16+. Romance runs through most of the app (flirting, kissing, cuddling, a romantic Truth or Dare), but nothing is sexual or explicit. That fits the app's adult audience; the spec's original "17+" no longer exists in Apple's system (it is now 4+, 9+, 13+, 16+, 18+).

If you would rather list the app as 18+, App Store Connect lets you choose a higher rating than the questionnaire gives. We don't think that's needed.

## Questionnaire answers

| Section | Question | Answer | Why |
|---|---|---|---|
| In-app controls | Parental Controls | No | None in the app. |
| In-app controls | Age Assurance | No | No age check. The app is listed 16+. |
| Capabilities | Unrestricted Web Access | No | No browser or web views. The only links open Apple pages in Safari. |
| Capabilities | User-Generated Content | No | Nothing anyone writes is published or shared broadly. Typed answers go only to the invited partner during a live session and are never saved. |
| Capabilities | Social Media | No | No feed, profiles or discovery. |
| Capabilities | Messaging and Chat | **Yes** (conservative) | In remote play, a typed Know Your Partner answer is shown on the invited partner's phone after both tap Reveal. It's limited, but it is one person's text reaching another, so we answer Yes to be safe. This doesn't raise the rating. |
| Capabilities | Shared Location | No | |
| Capabilities | Advertising | No | No ads. |
| Mature themes | Profanity or Crude Humor | None | No profanity in the 650 cards (author-reviewed). |
| Mature themes | Horror/Fear Themes | None | |
| Mature themes | Alcohol, Tobacco, or Drug Use or References | None | Checked on 2026-12-06: four cards mention "a drink" or "a toast" with no alcohol named. If a future card mentions wine or other alcohol, answer Infrequent (13+). |
| Mature themes | Dating and Relationships | **No** | Apple defines this as "features that enable dating or relationship connections between real people, or a virtual companion". LoveQuest never matches or introduces people. Two people who already know each other play together, and remote play only connects someone you invite through Game Center. There's no AI companion. Explain this in the review notes (below). |
| Medical or wellness | Medical or Treatment Information | None | |
| Medical or wellness | Health or Wellness Topics | None | It's entertainment, not therapy, and the app says so. If you'd rather be cautious about "relationship wellness", Infrequent (9+) doesn't change the 16+ result. |
| Sexuality or nudity | Mature or Suggestive Themes | **Frequent** | Romantic and lightly suggestive prompts (kisses, "what makes you want to kiss me", slow dancing) appear across several games. |
| Sexuality or nudity | Sexual Content or Nudity | None | No sexual acts, nudity or explicit descriptions. Bold dares stay at kissing and affection, always with consent. |
| Sexuality or nudity | Graphic Sexual Content and Nudity | None | |
| Violence | All four items | None | |
| Chance-based | Gambling / Simulated Gambling / Loot Boxes | None | Date Night Roulette picks a random date idea. There are no stakes, currency or prizes. |
| Chance-based | Contests | None | No scores or winners. |

## App Review notes (paste into "Notes" in App Review Information)

> Hinova LoveQuest is a set of conversation and activity games for two adults who both choose to play together, usually on one phone passed back and forth. It is designed for couples, and for two people early on who both want to get to know each other. It never matches, introduces or connects strangers, and it does not claim to make anyone fall in love.
>
> Content: 650 original, curated prompts, all bundled in the app. Content is romantic and sometimes lightly suggestive (for example, kissing or affectionate dares), but never sexual or explicit. Before first play, a consent screen asks both players to agree that they both chose to play; either can skip, pause or stop at any time, there are no scores, and the app says it is entertainment, not therapy. Comfort levels (gentle to bold) let players choose intensity, and "Skip, no problem" is on every card.
>
> No account, no backend, no analytics, no ads, no third-party SDKs. All data stays on the device; the app works fully offline.
>
> Game Center (optional "Play from different places"): two people who know each other can play the same game live on two iPhones. The inviter picks their partner with the standard Game Center invite UI (GKMatchmakerViewController). Match data travels device to device over Game Center: display name, card IDs, button taps, and in Know Your Partner a typed answer, only after both players tap Reveal. Nothing reaches our servers (we have none), and typed answers are never saved. There is no matchmaking with strangers and no open chat. To test it you need two devices signed in to different Game Center accounts; everything else can be reviewed on one device.
>
> In-app purchases: five non-consumables (no subscriptions). Every game has free cards, so the whole app can be reviewed without buying. Restore Purchases is on the Premium screen. Sandbox purchases unlock content right away.
>
> Suggested path: Start Playing › pick "Already in love" or "Getting closer" › accept the consent screen › open any game from the library › Premium tab for purchases.

**App Review contact:** the owner's name, phone and email (required).
**Sign-in required:** No (choose "Sign-in not required").
**Demo account:** none needed.

## Also review before submitting

- **App Privacy:** "Data Not Collected", Tracking: No (see APP_STORE_LISTING.md on the remote-play branch). Re-check if anything changes.
- **Guideline 1.1 / 1.2:** there's no user-generated content to moderate. Remote play only reaches someone you invite. Keep it that way, or add report/block features before adding any open sharing.
- **Guideline 2.3.4 (previews):** an App Preview video must show real screen recordings of the app. The teaser video made from mock-ups is for social media only (see SCREENSHOTS_AND_PREVIEW.md).
- **Guideline 2.3.7 / metadata:** don't promise outcomes. Marketing copy says the app helps two people who both opt in feel closer, never that it makes someone fall in love.
- **Game Center:** enable the capability for the App ID and turn on Game Center in App Store Connect, or remote play fails in review.
