# Launch pricing recommendation

## Recommendation in one line

Launch the All-Access Bundle at **$19.99 for the first 3 weeks** using a Temporary Price Change, then move it to a regular **$24.99**. Leave the other four packs at their current prices.

## Why change the bundle at all: it costs more than the parts

Current prices (from `LoveQuest.storekit`):

| Pack | Price |
|---|---|
| Full Core Game Library | $14.99 |
| Romantic Expansion | $2.99 |
| Marriage Reconnection | $4.99 |
| Full 30 Days of Love | $4.99 |
| **Sum of all four** | **$27.96** |
| All-Access Bundle (today) | **$29.99** |

The bundle costs **$2.03 more** than buying everything separately. Buyers notice, reviewers mention it, and the "Best value" idea falls apart. At $24.99 the bundle saves about $3 (11%) and is clearly the best deal. At $19.99 for launch it saves about $8 (28%), which is a strong reason to buy in week one.

## Launch plan

| When | Bundle price | What to do |
|---|---|---|
| Release day to day 21 | $19.99 launch price | In App Store Connect › In-App Purchases › All-Access Bundle › Price Schedule › **+ › Temporary Price Change**. Set the start and end dates and all countries, with the US at $19.99 as the base. Apple fills in local prices. |
| Day 22 onward | $24.99 regular | Set the bundle's regular price to $24.99. When the temporary change ends, the price returns to it on its own. |
| After 6 to 8 weeks | Review | Compare bundle vs single-pack sales. If most people buy only the Core Library, try $12.99 for Core or a short sale before Valentine's Day (Feb 14), the biggest moment for a couples app. |

A temporary price change can last up to one year, apply to chosen countries only, and start any time up to the end of next year ([Apple: schedule price changes](https://developer.apple.com/help/app-store-connect/manage-in-app-purchases/schedule-price-changes-for-in-app-purchases)). Non-consumables have no "introductory offer" like subscriptions do, so a temporary price is the right tool.

## How to describe it honestly

- Say "**Launch price: $19.99 for a limited time**". Don't say "33% off $29.99": the bundle was never sold at $29.99, and US and EU rules on former-price claims frown on that.
- After launch you can say "save over 10% vs buying packs separately", which is true at $24.99.
- Put the launch price in the **Promotional Text** (it can change without a new app review), for example: *"Launch price: All-Access Bundle $19.99 for a limited time. Eleven games for two, 650 original prompts, no subscriptions."* Remove it when the period ends.
- The app shows the live App Store price (`product.displayPrice`), so no app update is needed for either change.

## Small follow-ups (repo, optional)

- Update `displayPrice` for `com.hinovaiq.lovequest.lifetime` in `LoveQuest/Resources/LoveQuest.storekit` to `24.99` so local testing matches. This file only affects Xcode testing, not real prices.
- Don't call the bundle "best value" anywhere (store copy, screenshots) until it is cheaper than the parts.

## Getting early reviews (free, built-in)

- The app has no review prompt yet. Consider `requestReview` after a finished session (for example, the 3rd completed session), never mid-game and never tied to a purchase. Apple limits how often it appears.
- Ask friends and family to use TestFlight first. Their notes help, but App Store reviews must come from real buyers. Never offer anything in return for a review (Guideline 5.6.4).
