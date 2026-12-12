# daily-art-data

Public-domain artwork dataset for a small personal daily-art widget.

- `daily-art.json` — one artwork per day, 2026-12-03 through 2027-01-01 (30 entries).
- Every entry carries its own source, license and rights URLs (The Met, Art Institute of Chicago,
  Wikidata, Wikisource, and other public-domain collections).
- No accounts, tokens or personal data live in this repository. It hosts the JSON dataset plus the
  Track B iOS app (SwiftUI + WidgetKit) under [`ios/`](ios/), which reads this file at launch.
- `docs/` — the app's App Store support and privacy pages, served by GitHub Pages:
  - Support: https://yunsumin94.github.io/daily-art-data/
  - Privacy policy: https://yunsumin94.github.io/daily-art-data/privacy.html

Raw file: `https://raw.githubusercontent.com/yunsumin94/daily-art-data/main/daily-art.json`
