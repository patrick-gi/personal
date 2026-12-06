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

## Hosting the site (not enabled yet)

Option A, GitHub Pages from this repo (free). Note that Pages needs the repository to be **public**, or a paid GitHub plan for private repos.
1. On github.com: repo **Settings › Pages**, Source "Deploy from a branch", branch `main`, folder `/ (root)`.
2. The pages are then at `https://patrick-gi.github.io/personal/lovequest/site/` and `.../lovequest/site/privacy.html`.
3. Put those in App Store Connect as the **Support URL** and **Privacy Policy URL**.

Option B, your own domain (looks more professional, e.g. `hinovaiq.com/lovequest`): upload the six files in `site/` to any static host. No build step, and the pages load nothing from third parties (no web fonts, no analytics).
