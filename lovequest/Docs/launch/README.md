# Launch kit

Everything needed around the app for an App Store launch. Nothing here has been submitted to Apple.

| What | Where |
|---|---|
| Privacy policy and support pages (static HTML) | `site/` (`index.html` = support, `privacy.html`). Hosting steps below. |
| App icon (1024 master in the asset catalog, every legacy size, rounded preview) | `LoveQuest/Resources/Assets.xcassets/AppIcon.appiconset/`, `Marketing/icon/`; made by `Tools/generate_icon.py` |
| Screenshots, 4 sizes × 8 | `Marketing/screenshots/`; see [SCREENSHOTS_AND_PREVIEW.md](SCREENSHOTS_AND_PREVIEW.md) |
| Preview video storyboard (and a social teaser kept in project files) | [SCREENSHOTS_AND_PREVIEW.md](SCREENSHOTS_AND_PREVIEW.md) |
| Age rating answers and App Review notes | [AGE_RATING_AND_REVIEW_NOTES.md](AGE_RATING_AND_REVIEW_NOTES.md) |
| Launch pricing | [LAUNCH_PRICING.md](LAUNCH_PRICING.md) |

## Fill in before publishing the site

Search `site/` for `[support email]` and `[mailing address]` and replace them with real HinovaIQ LLC contact details. Apple requires a working contact method on the support page. Then have someone review the privacy policy wording (it matches the app as built with remote play).

## Hosting the site

GitHub Pages is **already turned on** for this public repo (it serves the other HTML pages here). If it serves `main` from the root, merging this PR publishes the pages at:

- Support: `https://patrick-gi.github.io/personal/lovequest/site/`
- Privacy: `https://patrick-gi.github.io/personal/lovequest/site/privacy.html`

So fill in the contact placeholders before merging, or merge and fix them right after. Check the Pages source under repo **Settings › Pages**, then use those two URLs as the **Support URL** and **Privacy Policy URL** in App Store Connect.

Option B, your own domain (looks more professional, e.g. `hinovaiq.com/lovequest`): upload the six files in `site/` to any static host. No build step, and the pages load nothing from third parties (no web fonts, no analytics).
