# Launch pricing

Decided by Patrick on 2026-12-07. One-time purchases only, no subscriptions.

| Product ID | Pack | Price (US) |
|---|---|---|
| `com.hinovaiq.lovequest.romance_pack` | Romantic Expansion | $2.99 |
| `com.hinovaiq.lovequest.reconnect_pack` | Marriage Reconnection | $3.99 |
| `com.hinovaiq.lovequest.thirty_days` | Full 30 Days of Love | $3.99 |
| `com.hinovaiq.lovequest.core_library` | Full Core Game Library | $9.99 |
| `com.hinovaiq.lovequest.lifetime` | All-Access Bundle | **$12.99** |

Buying the four packs separately costs $20.96, so the bundle saves $7.97 (about 38%). That makes it the clear best deal, which it wasn't at the old $29.99.

## Where prices live

- Real prices are set in App Store Connect › In-App Purchases › each product › Price Schedule, with the US as the base country. Apple fills in local prices for other countries.
- The app always shows the live App Store price (`product.displayPrice`), so changing a price later needs no app update.
- `LoveQuest/Resources/LoveQuest.storekit` holds the same prices for Xcode testing only.

## How to describe it honestly

- "Save over 35% with the All-Access Bundle" is true against buying the four packs separately.
- Don't present $12.99 as a discount from an earlier price: it was never sold higher, and US and EU rules on former-price claims frown on that.
- Promotional Text can change without a new review, for example: *"Eleven games for two, 650 original prompts, one-time purchases, no subscriptions."*

## Later

- Non-consumables have no introductory offer, so a sale (for example before Valentine's Day, Feb 14) is a Temporary Price Change in the price schedule.
- After 6 to 8 weeks, compare bundle vs single-pack sales before changing anything.

## Getting early reviews

- Consider `requestReview` after a finished session (for example the 3rd), never mid-game and never tied to a purchase.
- Never offer anything in return for a review (Guideline 5.6.4).
