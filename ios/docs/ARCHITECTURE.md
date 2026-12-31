# 하루 한 점 — 시스템 아키텍처

이 문서는 `ios/` 의 실제 구현 코드(`DailyMasterpieceApp`, `DailyMasterpieceWidget`, `Shared`)를 기준으로
앱·위젯·데이터 파이프라인의 구조와 경계를 설명합니다. 함수·상수 이름과 값은 모두 현재 `main` 의 코드에서
그대로 가져왔습니다. 코드가 바뀌면 이 문서도 함께 고칩니다.

| 문서 | 내용 |
| --- | --- |
| [ARCHITECTURE.md](ARCHITECTURE.md) | 타깃 구조, 데이터 흐름, 이미지·딥링크·알림 경로 |
| [BUSINESS_LOGIC.md](BUSINESS_LOGIC.md) | 날짜 해석, 카드 뽑기, 내 서랍, 알림 온보딩, 폴백 규칙 |
| [DESIGN_SYSTEM.md](DESIGN_SYSTEM.md) | 팔레트·타이포·컴포넌트·위젯 Canvas 사양 |
| [POLICIES_AND_SECURITY.md](POLICIES_AND_SECURITY.md) | 보안 경계, 서명·시즌 절차, 저작권·개인정보, 출시 체크 |

---

## 1. 저장소에서 앱이 차지하는 위치

```
daily-art-data/                     공개 저장소 (GitHub Pages + 데이터 + iOS 앱)
├── daily-art.json                  앱이 원격으로 읽는 데이터셋 (schema 1.0, 60점 = 시즌 1 30 + 시즌 2 30, 2026-12-03~2027-01-31)
├── daily-art.json.sig              위 파일 원문 바이트의 Ed25519 detached 서명 (base64 한 줄)
├── docs/                           GitHub Pages — App Store 지원·개인정보 처리방침 (앱 코드 아님)
└── ios/
    ├── project.yml                 XcodeGen 정의 (앱 + 위젯, iOS 17.0, App Group)
    ├── Shared/                     두 타깃이 함께 컴파일하는 공용 모듈
    ├── DailyMasterpieceApp/        SwiftUI 앱 타깃
    ├── DailyMasterpieceWidget/     WidgetKit 익스텐션 타깃
    ├── tools/                      validate_project.py · sign_dataset.py · make_appicon.py
    ├── docs/                       이 문서 묶음 (앱 코드·Pages 와 무관)
    ├── APP_STORE.md · PRIVACY.md · README.md
    └── (생성물) DailyMasterpiece.xcodeproj, Config/*.plist, Config/*.entitlements — 커밋하지 않음
```

`docs/`(저장소 루트)와 `ios/docs/`(이 폴더)는 역할이 다릅니다. 전자는 GitHub Pages 가 그대로 서빙하는
HTML/CSS 이고, 후자는 개발자용 마크다운입니다. Pages 쪽 파일은 건드리지 않습니다.

---

## 2. 타깃 구조와 의존성 경계

### 2.1 세 타깃

| 타깃 | 종류 | Bundle ID | 소스 | 산출물 |
| --- | --- | --- | --- | --- |
| `DailyMasterpiece` | application | `com.dailyart.masterpiece` | `DailyMasterpieceApp/` + `Shared/` | 앱 본체 (위젯 익스텐션을 내장) |
| `DailyMasterpieceWidget` | app-extension (WidgetKit) | `com.dailyart.masterpiece.widget` | `DailyMasterpieceWidget/` + `Shared/` | 홈 화면 위젯 |
| `Shared` | 폴더 (별도 타깃 아님) | — | `Shared/` | 위 두 타깃에 각각 컴파일되어 들어감 |

`Shared` 는 라이브러리 타깃이 아니라 **폴더 단위 소스 공유**입니다. 그래서 공용 코드는 앱에도 위젯에도
들어가고, 양쪽에서 컴파일되는 것이 전제입니다.

의존 방향은 한쪽입니다.

```
DailyMasterpiece (앱)
   ├── Shared (Models · ArtworkStore · RemoteFetcher · DatasetSignature · DailyArtTheme)
   └── embeds DailyMasterpieceWidget (익스텐션)

DailyMasterpieceWidget (위젯)
   └── Shared (Models · ArtworkStore · DatasetSignature · DailyArtTheme)
        · RemoteFetcher 는 컴파일되지만 위젯 코드가 호출하지 않음
```

앱만 쓰는 것: `DailyArtModel`, `AppRouter`, `NotificationPermission`, `NotificationScheduler`,
`NotificationDelegate`, `ContentView` 계열 뷰, `CardDrawView` 계열, `ArtworkImageView`·`ArtworkLightbox`,
`InfoSheetView`, `WidgetPreviewSync`(위젯 프리뷰 저장·`WidgetCenter` 새로 고침). 위젯만 쓰는 것: `DailyArtProvider`,
`DailyArtWidgetView`, `HoyAdaptiveWidget`, `HoyFullColorCard`, `HoyOpenedCard`, `HoyTintedCard`,
`HoyWidgetCard`, `HoyPainter` 등. 공용(`Shared/`)에 추가한 것: `WidgetPreviewStore`(프리뷰 저장소·열림 판정),
`WidgetExcerpt`(문학 발췌 추출).

### 2.2 경계를 지키는 규칙 (정적 검증으로 강제)

`ios/tools/validate_project.py` 의 `check_target_boundaries()` 와 `check_main()` 이 다음을 검사합니다.
새 코드를 넣을 때 이 규칙을 깨면 검증이 실패합니다.

- `Shared/` 와 `DailyMasterpieceWidget/` 안에는 앱 전용 심볼이 있으면 안 됩니다:
  `DailyArtModel`, `AppRouter`, `NotificationScheduler`, `NotificationDelegate`, `ContentView`, `MuseumPage`,
  `CardDeckReveal`, `CardDrawSheet`, `CardDrawEntry`, `ArtworkLightbox`, `ArtworkImageView`, `InfoSheetView`,
  `UNUserNotificationCenter`, `import UserNotifications`.
- 위젯 타깃은 `RemoteFetcher.fetchAndCache` 를 호출하면 안 됩니다 (네트워크 0회 원칙).
- `@main` 은 타깃당 정확히 하나: 앱은 `DailyMasterpieceApp`, 위젯은 `DailyMasterpieceWidgetBundle`
  (`WidgetBundle`). `Shared` 에는 없습니다.
- `import` 는 선언보다 위에, 중복 없이.
- 위젯의 **봉투**(`HoyWidgetCard`, 1안 오리지널 Canvas)는 예전처럼 작품 제목·이미지를 쓰지 않습니다 —
  `HoyWidgetCard` 본문에 `entry.title`·`previewImage` 가 들어가면 실패합니다.
- 위젯은 `entry.title`·프리뷰 이미지·발췌를 **오늘의 카드를 뽑은 열린 상태에서만** 쓰고(`HoyOpenedCard`·색조
  `HoyTintedCard`), 그림이 없거나 발췌가 비면 `showsOpenedPreview` 가 봉투로 되돌립니다(2026-12-26).
- 위젯 소스에 이미지 로더(`ArtworkImageView`)나 `URLSession` 이 들어가면 실패합니다 (프리뷰는 App Group 파일만 읽음).

즉 “공용 모듈은 순수하게, 위젯은 읽기만” 이라는 경계가 리뷰 규칙이 아니라 빌드 전 검사로 붙어 있습니다.

### 2.3 빌드 설정 (`project.yml`)

- XcodeGen 2.38+ 기준. `xcodegen generate` 한 번으로 프로젝트와
  `Config/DailyMasterpiece-Info.plist`(URL Scheme `dailyart`), `Config/DailyMasterpieceWidget-Info.plist`
  (`com.apple.widgetkit-extension`), 두 타깃의 `.entitlements` 가 생성됩니다. 생성물은 `.gitignore` 대상.
- 배포 타깃 iOS 17.0, Swift 5.9, `SWIFT_STRICT_CONCURRENCY: minimal`.
- iPhone 전용(`TARGETED_DEVICE_FAMILY: "1"`), 세로 고정(`UISupportedInterfaceOrientations: Portrait`).
  라이트박스의 “가로 보기”는 기기 회전이 아니라 이미지를 90° 돌리는 화면 동작입니다.
- App Group `group.com.dailyart.masterpiece` 가 **두 타깃 모두**에 들어갑니다. 여기가 앱↔위젯 데이터 통로입니다.
- 위젯은 `APPLICATION_EXTENSION_API_ONLY: YES`, `SKIP_INSTALL: YES`.
- `ITSAppUsesNonExemptEncryption: false` (자체 암호화는 CryptoKit 서명 검증뿐, 면제 대상).

---

## 3. 데이터 흐름

### 3.1 한눈에

```
[GitHub raw]                                  [앱 프로세스]                    [위젯 프로세스]
daily-art.json  ─┐
daily-art.json.sig ┴─→ RemoteFetcher.fetchAndCache
                       ① URL 정책(https·호스트 고정)
                       ② 다운로드(1 MiB 상한, 8 s)
                       ③ Ed25519 서명 검증 (원문 바이트)
                       ④ 스키마·길이·중복 검증
                       ⑤ 롤백(generated_at) 검사
                       ⑥ 원자적 캐시 교체 ──────────→ App Group
                                                     Library/Caches/dailyart/
                                                     daily-art.cache.json
                                                            │
                            ArtworkStore.loadDataset()  ←──┘
                              캐시 → 번들 폴백 → 빈 데이터
                                    │                       │
                              DailyArtModel            TimelineProvider
                              (화면 상태)               (동기 읽기, 네트워크 0회)
```

### 3.2 원격 수집 — `Shared/RemoteFetcher.swift`

`RemoteFetcher.fetchAndCache(url:)` 는 앱이 실행·복귀할 때 **한 번** 시도합니다. 위젯은 이 함수를 부르지 않습니다.

| 단계 | 코드 | 실패 시 결과 |
| --- | --- | --- |
| URL 정책 | `RemoteFetchPolicy.validated` — `https`, 호스트 `raw.githubusercontent.com` 고정, 사용자·비밀번호·비표준 포트·프래그먼트 거부 | `.skipped` / `url_policy` |
| 서명 URL | 데이터 URL + `.sig` 확장자, 같은 정책으로 재검증 | `.skipped` / `signature_url_policy` |
| 세션 | `URLSessionConfiguration.ephemeral`, 요청·리소스 타임아웃 8 s, `waitsForConnectivity = false`, `urlCache = nil` | — |
| 데이터 다운로드 | `Accept: application/json`, `Content-Length` 선확인 + 스트리밍 누적 **1 MiB**(`maxDatasetBytes`) 초과 시 즉시 중단 | `.failed`(http/전송) 또는 `.invalid` / `too_large` |
| 서명 다운로드 | `Accept: text/plain`, 상한 **512 B**(`DatasetSignature.maxSignatureFileBytes`) | 404·410 → `.invalid` / `signature_missing` (서명 없는 데이터셋은 받지 않음) |
| 서명 검증 | `DatasetSignature.verify(payload:signatureFile:)` — JSON **원문 바이트**에 대한 Ed25519(`Curve25519.Signing`) | `.invalid` / `signature` · `signature_format` · `public_key` |
| 구조 검증 | `DatasetValidator.decodeAndValidate` (아래 3.3) | `.invalid` / `validation` |
| 롤백 검사 | `ArtworkStore.generatedAtBaseline()` 의 최댓값과 비교 | 과거 → `.invalid` / `rollback`, 동일 → `.ok` / `unchanged`(쓰기 생략) |
| 캐시 교체 | `ArtworkStore.saveCache` — 임시 파일 → 교체 | `false` 면 기존 캐시 유지 |

`RemoteFetchResult` 는 `status`(`ok`·`skipped`·`invalid`·`failed`)와 디버깅용 `detail` 을 돌려주고,
`isRemoteFailure` 는 `invalid`·`failed` 일 때만 `true` 입니다. 화면 안내 한 줄은 이 값으로만 켜집니다
(§3.6).

### 3.3 데이터 검증 — `DatasetValidator`

서명을 통과한 바이트에만 적용합니다.

- `schema_version == "1.0"`, 작품 수 1~`maxArtworks`(400), `generated_at` ISO 8601,
  `range.start ≤ range.end` 이고 둘 다 `YYYY-MM-DD`, `range.start`/`range.end` 는 첫·마지막 `day` 와 정확히 일치(`range_mismatch`).
- 각 작품: `day` 형식·중복 없음·입력 순서대로 엄격 오름차순(`day_order_…`)·하루씩 연속(빈 날 없음, `day_gap_…`),
  `artwork_id` 1~80자·중복 없음, 제목 1~200자, 작가·연도표기·재료 각 200자 이내,
  `story.body` **20자 이상**~10,000자, `headline`/`teaser_hint` 400자, `facts` 4,000자,
  `references` 12개 이하(라벨 120자·빈 라벨 금지·URL 2,048자 이내), `extras` 텍스트 4,000자,
  색상 `#RRGGBB`, `focal_point` 정확히 2개 값·0~1.
- 이미지: `full`/`thumbnail` 중 최소 하나, 세 주소 모두 `https` 여야 하며(스킴만 검사, 호스트는 표시 단계에서 제한),
  길이 2,048자 이내.

`ArtworkStore.cachedDataset()` 은 **캐시를 읽을 때도 같은 검증**을 겁니다. 통과하지 못하면 그 파일을 지우고
번들 폴백으로 내려갑니다. 즉 손상되거나 잘린 캐시가 화면에 닿지 않습니다.

### 3.4 캐시 — `Shared/ArtworkStore.swift`

| 항목 | 값 |
| --- | --- |
| 컨테이너 | `FileManager.containerURL(forSecurityApplicationGroupIdentifier: "group.com.dailyart.masterpiece")` |
| 경로 | `<container>/Library/Caches/dailyart/daily-art.cache.json` |
| 쓰기 | 임시 파일(`.tmp`)에 `.atomic` + `.completeFileProtectionUntilFirstUserAuthentication` 로 쓴 뒤 `replaceItemAt`(없으면 `moveItem`) |
| 제외 | 디렉터리·파일에 `isExcludedFromBackup = true` (iCloud·iTunes 백업 제외) |
| 정리 | 레거시 위치(컨테이너 루트의 `daily-art.cache.json`)는 읽기 시 삭제 |
| 상한 | 쓴 바이트가 `maxDatasetBytes`(1 MiB) 를 넘으면 저장 실패 |

`loadDataset()` 은 **캐시 → 번들 → `Dataset.empty`** 순서입니다. 번들은 `Bundle.main` 과
`Bundle(for:)` 양쪽을 확인하므로 위젯 컨텍스트에서도 찾습니다.

`Library/Caches` 를 고른 이유는 두 가지입니다: 백업 대상이 아니고, iOS 가 저장 공간이 부족하면 스스로 비울 수
있습니다. 비워져도 다음 실행에서 원격(또는 번들)으로 복구되므로 사용자는 빈 화면을 보지 않습니다.

### 3.5 롤백 기준선

`generatedAtBaseline(now:)` 은 **캐시와 번들 중 가장 최근 `generated_at`** 을 돌려줍니다.
기기 시계보다 1일을 초과해 미래인 값은 기준선에서 제외합니다 — 그런 값이 기준선이 되면 정상 갱신이 영원히
거부되기 때문입니다. 캐시 존재 여부(`hasCache`)도 함께 돌려주어 “같은 시각 + 캐시 있음”을 쓰기 생략으로 처리합니다.

### 3.6 화면으로 이어지는 경로

- `DailyArtModel.load()` — 최초 1회(`hasLoaded`) 데이터·즐겨찾기·뽑은 날짜를 읽고 `refresh()`.
- `refreshIfNeeded()` — `scenePhase == .active` 마다 호출되지만 마지막 성공에서 **1시간**이 지나지 않으면 건너뜁니다.
- `refresh()` 결과 처리: `.ok` → 데이터 교체·`remoteFailed = false`, `.skipped` → 안내 없음,
  `.invalid`/`.failed` → `remoteFailed = true` (마스트헤드 아래 한 줄).
- 원격이 실패해도 화면에는 캐시·번들 작품이 그대로 남습니다.

### 3.7 위젯 — `DailyMasterpieceWidget/DailyMasterpieceWidget.swift`

- `ArtworkStore.loadDataset()` 만 동기로 읽습니다. 네트워크 요청이 0회이고, 그래서 위젯이 오프라인·기내 모드에서도
  같은 그림을 그립니다.
- 타임라인은 **오늘 + 다음 이틀** 3개 엔트리, 갱신은 `.after(KST.nextMidnight(after: now))`
  (다음 날 00:01 KST). 자정 갱신이 지연돼도 카드가 하루 늦게 바뀌지 않도록 여유를 둡니다.
- 엔트리는 `dayKey`, `genre`, `artworkNumber`, `total`, `pending` 과, **열린 상태에서만 쓰는**
  `title`·`excerpt`·`isOpened`·`previewImage` 를 함께 담습니다. 봉투(안 뽑음·준비 중·보여 줄 것 없음)는
  예전처럼 작품 제목·작가·이미지를 그리지 않습니다(봉투 톤). `pending` 은 `resolveEntry` 의 `exact == false`,
  즉 “오늘 작품 준비 중” 상태입니다.
- **열린 상태(미니멀 프리뷰, 2026-12-26)** — `WidgetPreviewStore.isOpened(drawnDay:dayKey:pending:now:)` 가
  `drawnDay == dayKey` 이고 준비 중이 아니며 그 날짜가 오늘(KST)일 때만 참입니다. `HoyFullColorCard` 가
  `entry.showsOpenedPreview` 로 봉투(`HoyWidgetCard`)와 `HoyOpenedCard` 를 가릅니다.
  - 회화·사진·조각 — `WidgetPreviewStore.loadPreview(for:)` 로 App Group 의 `widget_previews/{day}.jpg` 를
    ImageIO 썸네일(긴 변 900px 이하)로 읽어 자르지 않고 `scaledToFit` 으로 비율 그대로 맞춥니다(가로로 긴 작품은
    가로가, 세로로 긴 작품은 세로가 fit). 남는 자리는 코튼지(`Palette.hoyCard`, 컨테이너 배경도 `hoyCard`)이고,
    작품 아래 코튼지 위에 `Palette.hoyInkSoft` 제목만 한 줄(… 말줄임). 어두운 그라데이션·사진 위 글씨 없음.
  - 문학 — `WidgetExcerpt.snippet(from:)` 으로 `text_excerpt` 앞 1~2줄(빈 줄 건너뜀·줄당 120자 상한 + …)을
    코튼지 위 가운데에 두고 아래에 제목만. 위젯 `Text` 는 `lineLimit` + `.truncationMode(.tail)` 로 말줄임.
  - 그림·발췌가 없으면 `openedPreviewKind` 가 `.sealed` → 봉투로 그대로 되돌아갑니다(빈 화면 없음).
  - 자정(KST)이 지나면 새 날짜의 `dayKey` 와 `drawnDay` 가 어긋나 저절로 봉투로 돌아갑니다.
- **프리뷰 저장·타임라인 새로 고침(앱 타깃 `WidgetPreviewSync`)** — 위젯은 네트워크를 쓰지 않으므로 앱이
  이미 받아 둔 그림을 `WidgetPreviewStore.savePreview` 로 줄여 저장(긴 변 900px·JPEG 0.82→필요하면 낮춤·300KB 상한,
  새 날짜를 저장할 때 지난 날짜 `.jpg` 정리)하고 `WidgetCenter.shared.reloadAllTimelines()` 를 부릅니다.
  - `DailyArtModel.markDrawn(day)` → `WidgetPreviewSync.markOpened` — 카드를 뽑은 순간. 이미 받아 둔 이미지
    (메모리 → 디스크, `ArtworkImageLoader.cachedImage(for:)` — 네트워크 0회)가 있으면 바로 저장, 문학은 글만으로 열림.
  - `ArtworkImageView.onLoaded` → `WidgetPreviewSync.cacheIfOpened` — 그림이 화면에 도착한 순간. 카드를 뽑기 전에
    그림이 먼저 도착해 있던 경우에도 한 번 저장·새로 고침. 이미 프리뷰가 있으면 아무것도 안 함(중복 새로 고침 없음).
- 탭하면 `dailyart://day/{dayKey}` 로 앱을 엽니다 (`widgetURL`).
- 지원 크기: `.systemSmall`, `.systemMedium`, `.systemLarge`. `contentMarginsDisabled()` 로 여백을 직접 그립니다.
- iOS 18 색조 모드는 `HoyAdaptiveWidget` 이 `@Environment(\.widgetRenderingMode)` 로 갈라집니다
  (자세한 사양은 [DESIGN_SYSTEM.md](DESIGN_SYSTEM.md) §6).

### 3.8 이미지 파이프라인 — `DailyMasterpieceApp/ArtworkImageView.swift`

앱 타깃에만 있습니다(위젯은 네트워크를 쓰지 않고, 열린 상태에서 App Group 프리뷰 파일만 읽음).

```
ArtworkImageView(image:title:onOpen:)
  └─ ArtworkImageLoader.shared.loadImage(for:)  → Result<UIImage, ImageLoadFailureReason>
       ├─ 메모리 NSCache (24장 / 64 MiB)
       ├─ 디스크 (App Group <container>/Caches/Artworks/<SHA256(URL)>.img, 200 MiB 상한)
       └─ 다운로드 (ephemeral, 15 s/20 s, 호스트당 연결 2)
            → 12 MiB · 40 MP 검사 → ImageIO 썸네일 2048px
```

- 주소는 `URLLinkPolicy.safeImageURL` 통과분만: `https` + `imageHosts` 8곳
  (`images.metmuseum.org`·`images2.metmuseum.org`·`www.artic.edu`·`commons.wikimedia.org`·`upload.wikimedia.org`·`thumb.wikimedia.org`·
  `openaccess-cdn.clevelandart.org`·`raw.githubusercontent.com`). `raw.githubusercontent.com` 은 자체 저장소 경로,
  `thumb.wikimedia.org` 는 `/wikipedia/commons/thumb/` 경로만, Met 이미지 두 호스트(`images`·`images2`)는 `/CRDImages/` 경로만 통과합니다(2026-12-23).
- 리다이렉트 홉마다 다음 주소를 `URLLinkPolicy.safeImageURL` 로 다시 검사합니다(`ImageRedirectPolicy`·
  `ImageRedirectGuard` = `URLSessionTaskDelegate` `willPerformHTTPRedirection`). 허용 밖이면 `completionHandler(nil)`
  로 리다이렉트를 따르지 않고(task 취소) 차단합니다 — 시작 주소 통과만으로 허용목록 밖 호스트에 닿지 않게 합니다.
- 후보는 `full → thumbnail → fallback` (`candidateURLs`, 중복 제거). 모두 실패하면 `ImageFailureView` 로
  자리만 바꾸고 이야기 본문은 계속 읽을 수 있게 둡니다. 실패 화면에는 **`다시 시도` 버튼**이 있고
  (재시도 횟수를 `.task(id:)` 키 `loadTaskKey(image:retryCount:)` 에 합쳐 같은 작품을 다시 불러옴),
  안내 문구는 이유 두 갈래(`ImageLoadFailureReason` — `URLError` 오프라인 코드 / 그 외)로 갈립니다(12/20).
  실패는 캐시에 남기지 않으므로(성공 시에만 기록) 재시도는 실제 요청을 다시 보냅니다.
- 원본 전체 디코드를 피하려고 `CGImageSourceCopyPropertiesAtIndex` 로 픽셀 수를 먼저 보고,
  `CGImageSourceCreateThumbnailAtIndex`(+`kCGImageSourceCreateThumbnailWithTransform`)로 줄여서 디코드합니다.
- 디스크 파일은 `SHA256(URL 문자열)` 이름이라 URL 이 바뀌면 다른 파일이 됩니다. 200 MiB 를 넘으면 수정일이
  오래된 파일부터 지웁니다.
- 라이트박스(`ArtworkLightbox`)는 이미 받아 둔 `UIImage` 를 그대로 씁니다: 핀치 최대 5배, 더블탭 2.4배,
  이동은 확대 상태에서만, “가로 보기”는 90° 회전, “원래 크기”는 리셋. 이미지에는 작품 제목
  `accessibilityLabel` 과 `.isImage` 가 붙습니다(12/20).
- `PlateLoadingView` 의 숨 쉬는 호흡 애니메이션은 `accessibilityReduceMotion` 이 켜져 있으면 반복하지 않습니다(12/20).

### 3.9 딥링크 — `DailyMasterpieceApp.swift` 의 `AppRouter`

| URL | 결과 |
| --- | --- |
| `dailyart://today` | 오늘 작품 |
| `dailyart://past` · `dailyart://past?filter=favorites` | 지난 전시실 (전체 / 내 서랍) |
| `dailyart://day/2026-12-05` · `?filter=favorites` | 그 날짜 작품 (없는·미래 날짜는 오늘 화면으로 폴백) |

스킴이 `dailyart` 가 아니면 무시하고, `day` 경로는 `KST.isValidDayKey` 를 통과해야 이동합니다.
위젯 탭과 알림 탭이 같은 라우터를 씁니다. 라우트가 바뀌면 `ContentView` 가 `page-top` 또는 `past-room`
앵커로 스크롤합니다.

### 3.10 알림 — `DailyMasterpieceApp.swift` 의 `NotificationScheduler`

- 매일 **07:30 KST** (`hour 7`, `minute 30`), 식별자 `dailyart-YYYY-MM-DD`, 제목 `오늘의 작품이 도착했어요`,
  본문은 장르 티저(`Genre.notificationTeaser`) — 작품명·작가명 없음.
- iOS 예약 한도(약 64건)를 고려해 `maxPending = 60` 에서 **다른 앱이 잡아 둔 대기 건수를 뺀** 만큼만 예약합니다.
- 오늘 07:30 이 이미 지났으면 오늘은 건너뛰고, 남은 날짜를 가까운 순으로 `prefix(limit)`.
- 계획에 없는 우리 알림(`dailyart-` 접두사)은 삭제하고, 이미 있는 식별자는 다시 add 하지 않습니다.
- 권한이 `authorized`·`provisional`·`ephemeral` 일 때만 예약합니다. 미결정·거부면 조용히 돌아갑니다.
- 알림 탭 → `userInfo["day"]` 로 `.day(day, .all)` 라우팅. 포그라운드 수신은 배너+소리.
- 알림 문구·예약 시점의 제품 규칙은 [BUSINESS_LOGIC.md](BUSINESS_LOGIC.md) §6.

---

## 4. 동시성과 생명주기

- `DailyArtModel`, `AppRouter`, `NotificationPermission` 은 `@MainActor` `ObservableObject` 입니다.
  화면 상태 변경은 메인 액터에서만 일어납니다.
- `Shared` 코드는 액터 표기를 하지 않은 순수 함수·구조체 위주입니다. `ArtworkStore` 는 파일 I/O 를 하지만
  호출부가 메인 액터이고, 캐시 교체는 원자적이라 중간 상태가 관찰되지 않습니다.
- 앱 시작(`.task`): 알림 델리게이트 바인딩 → `model.load()` → `notifications.refresh()` →
  `NotificationScheduler.reschedule(for:)`. **권한 요청 다이얼로그는 여기서 띄우지 않습니다.**
- 복귀(`scenePhase == .active`): `refreshIfNeeded()` → 권한 상태 재확인 → 예약 갱신. 설정 앱에서 알림을 켜고
  돌아온 경우가 이 경로로 반영됩니다.
- 이미지 로더는 `@MainActor` 싱글턴이고 `URLSessionConfiguration.ephemeral` 을 씁니다. 쿠키·URLCache 상태가
  프로세스 밖으로 남지 않습니다.

---

## 5. 검증 지점

빌드 없이 Linux/macOS 어디서나 돌릴 수 있는 정적 검증이 있습니다.

```bash
python3 ios/tools/validate_project.py      # 저장소 루트에서
python3 tools/validate_project.py          # ios/ 안에서
```

검사 범위: Swift 22개 파일의 괄호 균형(문자열 보간 인식 렉서)·import 위치·타깃 경계·`@main` 개수,
데이터셋 스키마와 상한, P0 네트워크 경계(평문 `http://`·ATS 예외·토큰 패턴 0건), P2 서명(실제 Ed25519 검증,
루트·번들 바이트 일치, 개인키 0건), `project.yml` YAML·App Group·URL Scheme, 확정 카피·팔레트 상수,
위젯 구성 요소(1안 요소·색조 분기)·열린 상태 미니멀 프리뷰(`check_opened_widget_preview`), 화면 구성 요소,
정보 시트, Pages 2장(CSP·referrer·연락처), AppIcon, `PrivacyInfo.xcprivacy`. 항목별 상세는 `ios/README.md` §3 에 있습니다.

이 검증은 **컴파일·서명·실기 동작을 보증하지 않습니다.** Mac 에서 `xcodebuild` 빌드와
`ios/README.md` §4 의 실기 체크리스트 11항(열린 상태 위젯 프리뷰 포함)이 그 뒤를 맡습니다.

---

## 6. 알려진 제약

- 오프라인 번들(`Shared/daily-art.json`)은 원격 데이터와 같은 **60점**(시즌 1 30 + 시즌 2 30, `2026-12-03 ~ 2027-01-31`, 288,319 B)이고, 원격 데이터와 **바이트가 같아야** 검증을 통과합니다.
  다음 시즌을 넣으면 두 파일을 함께 갱신해야 폴백도 새 시즌을 보여 줍니다.
- `resolveEntry` 의 `lastIndex` 계산과 화면 번호(`NO.`)는 `artworks[]` 가 **day 오름차순**이라는 전제 위에 있습니다.
  정적 검증(`validate_project.py`)과 앱의 원격 검증(`DatasetValidator.validate`)이 역순·빈 날·`range` 불일치를 오류로 거부합니다(2026-12-25).
  앱은 자동 정렬 사본을 만들지 않고 데이터를 거부하며 마지막 정상 캐시를 유지합니다.
- 위젯 열린 상태 미니멀 프리뷰(2026-12-26)는 실기·시뮬레이터에서만 눈으로 확인할 수 있습니다. 정적 검증은
  열림 판정·저장소·봉투 폴백·말줄임 구조의 존재를 봅니다.
- 서명 키를 잃으면 기존 서명을 갱신할 수 없어 키 교체가 필요합니다([POLICIES_AND_SECURITY.md](POLICIES_AND_SECURITY.md) §3).
