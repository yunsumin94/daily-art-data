# daily-art-data

Public-domain artwork dataset for a small personal daily-art widget.

- `daily-art.json` — one artwork per day, 2026-12-03 through 2027-01-31 (60 entries: season 1 of 30 + season 2 of 30).
- `daily-art.json.sig` — detached Ed25519 signature (base64) of the exact bytes of `daily-art.json`.
  The app refuses any dataset whose signature does not verify with its built-in public key. The
  signing key lives outside this repository; re-sign with `python3 ios/tools/sign_dataset.py sign`
  after any data change (see [`ios/README.md`](ios/README.md#원격-데이터-서명-p2)).
- Every entry carries its own source, license and rights URLs (The Met, Cleveland Museum of Art,
  Art Institute of Chicago, Wikidata, Wikisource, 한국저작권위원회 공유마당, and other public-domain collections).
- No accounts, tokens or personal data live in this repository. It hosts the JSON dataset plus the
  Track B iOS app (SwiftUI + WidgetKit) under [`ios/`](ios/), which reads this file at launch.
- `docs/` — the app's App Store support and privacy pages, served by GitHub Pages:
  - Support: https://yunsumin94.github.io/daily-art-data/
  - Privacy policy: https://yunsumin94.github.io/daily-art-data/privacy.html

Raw file: `https://raw.githubusercontent.com/yunsumin94/daily-art-data/main/daily-art.json`

## Documentation

- [`ios/docs/ARCHITECTURE.md`](ios/docs/ARCHITECTURE.md) — app, widget and shared module structure: targets, data flow, image/deep-link/notification paths.
- [`ios/docs/BUSINESS_LOGIC.md`](ios/docs/BUSINESS_LOGIC.md) — what the app shows and when: KST day keys, card draw, 내 서랍 (saved works), notification onboarding, fallback rules.
- [`ios/docs/DESIGN_SYSTEM.md`](ios/docs/DESIGN_SYSTEM.md) — palette, typography, components and the widget canvas spec.
- [`ios/docs/CURATION_GUIDE.md`](ios/docs/CURATION_GUIDE.md) — adding a season end to end: artwork selection, rights check, story writing, signing and deployment.
- [`ios/docs/POLICIES_AND_SECURITY.md`](ios/docs/POLICIES_AND_SECURITY.md) — threat model, network and signature policy, copyright/privacy, release checklist.
- [`ios/README.md`](ios/README.md) — iOS project layout, XcodeGen build, XCTest and CI, dataset signing.
- [`ios/APP_STORE.md`](ios/APP_STORE.md) — App Store listing metadata: name, description, keywords, support and privacy URLs.
- [`ios/PRIVACY.md`](ios/PRIVACY.md) — privacy policy source; the app collects no personal data.
- [`CHANGELOG.md`](CHANGELOG.md) — app and dataset changes, Keep a Changelog format, KST dates.
- [`SECURITY.md`](SECURITY.md) — supported versions and how to report a vulnerability privately.
