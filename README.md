# daily-art-data

Public-domain artwork dataset for a small personal daily-art widget.

- `daily-art.json` — one artwork per day, 2026-12-03 through 2027-01-01 (30 entries).
- `daily-art.json.sig` — detached Ed25519 signature (base64) of the exact bytes of `daily-art.json`.
  The app refuses any dataset whose signature does not verify with its built-in public key. The
  signing key lives outside this repository; re-sign with `python3 ios/tools/sign_dataset.py sign`
  after any data change (see [`ios/README.md`](ios/README.md#원격-데이터-서명-p2)).
- Every entry carries its own source, license and rights URLs (The Met, Art Institute of Chicago,
  Wikidata, Wikisource, and other public-domain collections).
- No accounts, tokens or personal data live in this repository. It hosts the JSON dataset plus the
  Track B iOS app (SwiftUI + WidgetKit) under [`ios/`](ios/), which reads this file at launch.
- `docs/` — the app's App Store support and privacy pages, served by GitHub Pages:
  - Support: https://yunsumin94.github.io/daily-art-data/
  - Privacy policy: https://yunsumin94.github.io/daily-art-data/privacy.html

Raw file: `https://raw.githubusercontent.com/yunsumin94/daily-art-data/main/daily-art.json`
