# App Store screenshots and preview video

## What's ready

`Marketing/screenshots/` has 8 screenshots for each size App Store Connect accepts (JPEG, RGB, no transparency):

| Folder | Pixels | Use in App Store Connect |
|---|---|---|
| `iphone-6.9in_1320x2868` | 1320 × 2868 | iPhone 6.9" (Pro Max). Upload this set first. |
| `iphone-6.5in_1284x2778` | 1284 × 2778 | iPhone 6.5". Optional when 6.9" is provided. |
| `iphone-6.3in_1206x2622` | 1206 × 2622 | iPhone 6.3" (Dynamic Island, medium). Upload it, because Apple's current page lists this group as required. |
| `ipad-13in_2064x2752` | 2064 × 2752 | iPad 13". Required, because the app runs on iPad (`TARGETED_DEVICE_FAMILY: 1,2`). |

Sizes checked against [Apple's screenshot specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications) on 2026-12-06. Up to 10 per size are allowed.

### Order and captions

| # | Screen | Caption | Subline |
|---|---|---|---|
| 1 | Welcome | Games for two who want to grow closer | Talk, laugh and play together, offline |
| 2 | Where are you together? | For new sparks and long-time loves | Cards that fit where you are together |
| 3 | Game library | Eleven games, 650 original prompts | From gentle questions to playful dares |
| 4 | Prompt card | Real conversations, made easy | Pass the phone. Skip anything, anytime. |
| 5 | Know Your Partner reveal | Guess, then reveal together | Answers stay hidden until you both tap Reveal |
| 6 | Remote play | Play together from anywhere | Invite your partner through Game Center |
| 7 | 30 Days of Love | One small moment a day | 30 Days of Love, at your own pace |
| 8 | Premium | Private by design | No account, no ads, no subscriptions |

Captions follow the wording rule: they describe two people who both choose to play, and never claim the app makes anyone fall in love.

### How they were made, and what to check

The screens are drawn in HTML from the app's real copy, colors, fonts (Playfair Display, Inter) and layout, matching the clickable prototype, because there's no Mac to capture the simulator yet. Apple requires screenshots to show the app accurately, so **once the first build runs on TestFlight, compare each screen with the real app** and fix any differences in `Tools/marketing/screens.html` (or replace them with real captures inside the same frames).

Known details to confirm on a real build:
- The Know Your Partner reveal and remote-play screens are composites of the real states, with sample names (Alex, Sam, Riley).
- The 30 Days screen shows 7 days done and day 8 next, as sample progress.
- Tab bar is Play, Journey, Premium, Settings, as in the app.

To regenerate after edits (from `lovequest/`, needs Node and Playwright):

```
node Tools/marketing/render_screenshots.js
```

## Preview video

**Teaser for social media (ready):** `LoveQuest-teaser-886x1920.mp4` in the project files (24.5 s, 886 × 1920, 30 fps, H.264 with a silent AAC track). It cross-fades through the 8 screenshots. It's too big for the repo, so it lives in project files.

**Don't upload the teaser as the App Store App Preview.** Apple's rule (Guideline 2.3.4) is that previews may only use screen recordings of the app itself. Record the real preview on an iPhone once TestFlight works, following this storyboard (15 to 30 s, 886 × 1920 portrait, 30 fps max, from [Apple's preview specs](https://developer.apple.com/help/app-store-connect/reference/app-information/app-preview-specifications)):

| Time | Show (screen recording) | On-screen text overlay (optional, short) |
|---|---|---|
| 0 to 3 s | Welcome screen, tap Start Playing | Games for two |
| 3 to 6 s | Pick "Already in love", then the consent screen, tap "I understand, let's play" | You both choose to play |
| 6 to 10 s | Scroll the game library, open Reignite the Spark | Eleven games |
| 10 to 15 s | Card flips in, tap Next, then tap "Skip, no problem" on the next card | Skip anything, anytime |
| 15 to 20 s | Know Your Partner: type an answer, hand off, both tap Reveal | Guess, then reveal |
| 20 to 24 s | Date Night Roulette: tap Spin, show the result | Date ideas, offline |
| 24 to 28 s | 30 Days grid, tap the next day | One small moment a day |
| 28 to 30 s | Back to the library, with the app name | Hinova LoveQuest |

How to record on iPhone: Settings › Control Center › add Screen Recording. Turn on Do Not Disturb and set the clock to 9:41 if you can. Record, trim in Photos, and export. iMovie's "App Preview" project, or any editor, can add the text and music (use music you own or royalty-free). Set the poster frame to the library or a prompt card.
