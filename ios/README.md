# 하루 한 점 — iOS 앱 + WidgetKit (Track B)

Scriptable 프로토타입(`DailyMasterpiece_v3.js`)을 **App Store 출시용 네이티브 앱**으로 옮기는 프로젝트입니다.
SwiftUI 앱 + 홈 화면 WidgetKit 위젯, App Group 데이터 공유, 07:30 KST 로컬 알림, 그리고 **한 장 뽑기 카드 스택(앱의 메인 인터랙션)**까지 들어 있습니다.

```
ios/
├── project.yml                      XcodeGen 정의 (앱 + 위젯, iOS 17.0, App Group)
├── Shared/                          앱·위젯 공용 (두 타깃 모두 컴파일)
│   ├── Models.swift                 daily-art.json schema 1.0 Codable 모델 + KST 날짜
│   ├── ArtworkStore.swift           App Group 캐시·내 서랍·뽑은 카드 날짜·번들 폴백·resolveEntry
│   ├── RemoteFetcher.swift          원격 JSON fetch + 서명·스키마 검증 + 롤백 방어 + 원자적 캐시 저장
│   ├── DatasetSignature.swift       Ed25519(CryptoKit) 원격 데이터셋 서명 검증 + 내장 공개키
│   ├── DailyArtTheme.swift          팔레트·글꼴·종이 난수·찢긴 테이프 모양
│   ├── ArtworkShareText.swift       공유문 순수 함수 — 문학(원문·옮김·출처)·비문학 메타 요약
│   ├── WidgetAccessibility.swift    위젯 VoiceOver 라벨·힌트 순수 함수 (봉투 톤 + 열린 상태 제목·장르)
│   ├── WidgetPreviewStore.swift     위젯 미니멀 프리뷰 — 열림 판정·App Group widget_previews/{day}.jpg 저장·축소·정리
│   ├── WidgetExcerpt.swift          위젯 문학 발췌 앞 1~2줄 추출(줄마다 120자 상한 + …)
│   ├── WidgetTimeline.swift         위젯 타임라인 계획 순수 함수 — 오늘+다음 이틀 엔트리 시각·작품 선택(주입한 now)
│   └── daily-art.json               번들 폴백 (60점 = 시즌 1 30 + 시즌 2 30, 288,319 bytes)
├── DailyMasterpieceApp/
│   ├── DailyMasterpieceApp.swift    @main · 딥링크(dailyart://) · 07:30 알림 예약
│   ├── NotificationPermission.swift 알림 권한 실제 상태(authorizationStatus) · 요청 · 설정 이동
│   ├── NotificationPromptCard.swift 첫 카드 공개 직후 알림 제안 카드 (알림 받기/나중에/설정 안내) + 순수 함수 `NotificationPromptPolicy`·`NotificationPromptCopy`
│   ├── DailyArtModel.swift          화면 상태(데이터·원격 실패·내 서랍·뽑은 카드 날짜)
│   ├── ContentView.swift            마스트헤드·오늘의 카드·액자·명판·문학 지면(원문|옮김·공유)·에디토리얼·지난 전시실·라이트박스
│   ├── CardDrawView.swift           한 장 뽑기 카드 스택 — 오늘의 카드(페이지 안) + 지난 작품 시트
│   ├── InfoSheetView.swift          정보 · 출처 원칙 시트 (작품 권리·출처 보는 법·오류/권리 문의·홈 화면 위젯)
│   ├── WidgetGuide.swift            홈 화면 위젯 조회·1회 안내 규칙 (`getCurrentConfigurations`)
│   ├── WidgetGuidePrompt.swift      첫 카드 뒤 위젯 안내 한 줄 (선택형·1회성)
│   ├── ArtworkImageView.swift       캐시 이미지·2차 폴백·실패 다시 시도·확대 라이트박스
│   ├── WidgetPreviewSync.swift      위젯 프리뷰 저장·타임라인 새로 고침(`WidgetCenter.reloadAllTimelines`) — 카드 뽑기·그림 도착 훅
│   ├── Assets.xcassets/             AppIcon (1024×1024, 알파 없는 RGB) + 카탈로그
│   └── PrivacyInfo.xcprivacy        개인정보 수집 없음 · UserDefaults 사유 CA92.1
├── DailyMasterpieceWidget/
│   ├── DailyMasterpieceWidget.swift TimelineProvider + 1안 오리지널 Canvas 위젯
│   └── PrivacyInfo.xcprivacy        위젯용 개인정보 매니페스트
├── DailyMasterpieceTests/           xcodebuild test 단위 테스트 (앱을 호스트로 쓰는 로직 테스트)
│   ├── DatasetSignatureTests.swift  Ed25519 서명 — 커밋된 서명 실검증·1바이트 변조·형식 오류 거부
│   ├── RemotePolicyTests.swift      https/호스트 정책 · 링크·이미지 URL · 롤백(generated_at) · 스키마·날짜 순서/연속/range 검증
│   ├── ArtworkStoreTests.swift      번들 폴백·resolveEntry(exact/before/gap/after)·지난 전시실·내 서랍
│   ├── ArtworkShareTextTests.swift  공유문 — 제목·작가·연도·번호·원문·옮김·출처, text_note 제외, 비문학 메타
│   ├── WidgetAccessibilityTests.swift 위젯 VoiceOver 라벨 — 장르별 도착 문구·번호·날짜·준비 중·힌트, 열린 상태 제목·장르
│   ├── WidgetPreviewStoreTests.swift 위젯 열린 상태 — 열림 판정(뽑기 전·같은 날·다음 날 자정 KST)·프리뷰 저장·축소·용량·정리·봉투 폴백
│   ├── WidgetExcerptTests.swift     위젯 문학 발췌 — 앞 1~2줄·빈 줄 건너뜀·120자 상한 + …·번들 문학 전 항목
│   ├── FooterCopyTests.swift        마지막 날 푸터 문구 — 시즌 번호 없는 중립 문구(시즌 2 이어 붙이기 대비)
│   ├── SeasonOpeningTests.swift     시즌 2 개막(2027-01-02) 경계 리허설 — 실제 60점 번들 + 고정 KST 시각(알림·타임라인·프리뷰·지난 전시실·푸터·마지막 날 알림 제안 카드 숨김)
│   ├── ArtworkImageFailureTests.swift 이미지 실패 복구 — 실패 이유 두 갈래·다시 시도 `.task(id:)` 키
│   ├── TestSupport.swift            손으로 만드는 픽스처·번들 접근·검증 단언
│   └── Fixtures/daily-art.json.sig  루트 서명 파일의 사본(앱 공개키로 실제 검증)
├── tools/
│   ├── validate_project.py          Linux 정적 검증(괄호·타깃 경계·JSON·YAML·카피·아이콘·서명·테스트)
│   ├── season1_guard.py             시즌 1·2 무변경 가드(정규화 SHA-256 앵커 2개·레코드별 해시·핵심 필드·날짜·변이 검사)
│   ├── build_season2.py             시즌 2 60점 후보 빌드·검증·드라이런(sign→verify→fixture→validate, 라이브 무변경)
│   ├── build_season.py              범용 시즌 빌더 — 시즌 3(2027-02-01~) 이후 이어붙이기(--season·--start·--end/--days 28일·30일·--out·--dry-run)
│   ├── test_season2_guard.py        위 가드·빌더 단위 테스트 (python3 -m unittest discover -s ios/tools -p "test_*.py")
│   ├── test_build_season.py         범용 빌더 단위 테스트(28일·30일 창·변이·드라이런)
│   ├── ci_destination.py            CI 용 시뮬레이터 자동 선택(가용 iPhone 을 UDID 로)
│   ├── sign_dataset.py              daily-art.json.sig 생성·검증 (오프라인, Ed25519)
│   ├── make_appicon.py              AppIcon 1024 PNG 생성기 (Pillow + numpy)
│   └── compose_screenshots.py       App Store 스크린샷 6장 합성기 — 헤드라인 밴드 합성·알파 없는 RGB PNG·§7.6 자동 점검(`--verify`·`--self-test`)
├── docs/                            개발자 문서 (아래 「문서」)
│   ├── ARCHITECTURE.md              타깃 구조·데이터 흐름·이미지·딥링크·알림 경로
│   ├── BUSINESS_LOGIC.md            날짜 해석·카드 뽑기·내 서랍·알림 온보딩·폴백 규칙
│   ├── DESIGN_SYSTEM.md             팔레트·타이포·컴포넌트·위젯 Canvas 사양
│   ├── POLICIES_AND_SECURITY.md     보안 경계·서명 절차·저작권·개인정보·출시
│   └── CURATION_GUIDE.md            작품 선정·저작권 검증·스토리 톤·데이터 주입 절차
├── APP_STORE.md                     App Store Connect 등록용 메타데이터 초안
├── PRIVACY.md                       개인정보 처리방침 (App Store URL 로 사용)
└── README.md
```

이 폴더는 [`yunsumin94/daily-art-data`](https://github.com/yunsumin94/daily-art-data) 저장소의 `ios/` 입니다.
루트의 `daily-art.json` 은 앱이 읽어 오는 데이터셋이고, `ios/Shared/daily-art.json` 은 네트워크가 없을 때 쓰는 같은 내용의 번들 폴백입니다.
루트의 `daily-art.json.sig` 는 그 데이터셋의 Ed25519 detached 서명입니다 — **앱은 서명이 맞는 데이터만 받습니다**(아래 「서명된 데이터셋」).

저장소 루트의 `docs/` 는 App Store 필수 URL(지원 · 개인정보 처리방침)을 위한 GitHub Pages 페이지입니다. (12/12 합의 ①)

| 주소 | 파일 |
| --- | --- |
| https://yunsumin94.github.io/daily-art-data/ (지원) | `docs/index.html` |
| https://yunsumin94.github.io/daily-art-data/privacy.html (개인정보 처리방침) | `docs/privacy.html` |
| 공통 스타일 | `docs/style.css` |

두 페이지는 외부 폰트·스크립트·이미지를 쓰지 않고(요청 0건), 지원 페이지는 GitHub 이슈와 공개 연락 이메일을 함께 적습니다.
앱 안(`InfoSheetView`)의 링크도 같은 GitHub Pages 주소를 씁니다. `ios/PRIVACY.md` 는 같은 내용의 마크다운 원본입니다.

---

## 문서

코드를 고치기 전에 읽을 문서입니다. 모두 **현재 `main` 의 구현 코드**를 기준으로 쓰였습니다.

| 문서 | 다루는 것 |
| --- | --- |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | 세 타깃 구조와 의존성 경계, 원격 JSON → `RemoteFetcher` → `ArtworkStore` → 위젯의 데이터 흐름, 이미지 파이프라인, 딥링크·07:30 알림 아키텍처 |
| [docs/BUSINESS_LOGIC.md](docs/BUSINESS_LOGIC.md) | KST 날짜 해석(`resolveEntry` 의 exact/before/gap/after), 한 장 뽑기 하루 1회 전이, 내 서랍·지난 전시실, 알림 온보딩(PR #3), 오프라인 폴백 사다리, App Group 저장 키 |
| [docs/DESIGN_SYSTEM.md](docs/DESIGN_SYSTEM.md) | `Palette`·`Typography` 실제 값, 액자·명판·찢긴 테이프·카드 스택, 위젯 1안 Canvas 좌표, iOS 18 색조 모드, 접근성 |
| [docs/POLICIES_AND_SECURITY.md](docs/POLICIES_AND_SECURITY.md) | P0~P2 보안 경계, 데이터셋 서명·시즌 업데이트·키 교체 절차, 저작권·공공누리 표기, 개인정보, 로컬 빌드 vs 출시, 사고 대응 |
| [docs/CURATION_GUIDE.md](docs/CURATION_GUIDE.md) | 작품 선정과 권리 확인(1962-12-31 기준 · 소장처별 창구), 스토리 톤·사실 검증, 이미지·JSON 규칙(`day` 오름차순, `generated_at` 상향), 서명·배포 절차, 배포 전 체크리스트 |
| [docs/SEASON2_LINEUP.md](docs/SEASON2_LINEUP.md) | 시즌 2(2027-01-02~01-31) 확정 30점 라인업(NO. 31~60)과 작품별 권리 확인표, 공유마당 5점 1,600px 파생본 경로·바이트·해상도·SHA-256·출처 표기 문구 |

`docs/`(저장소 루트)는 GitHub Pages 가 서빙하는 지원·개인정보 HTML 이고, 이 폴더의 `ios/docs/` 는 개발자용
마크다운입니다. 서로 다른 문서이며, Pages 쪽은 건드리지 않습니다.

## 1. Mac 에서 30분 안에 실행

```bash
# 1) 받기
git clone https://github.com/yunsumin94/daily-art-data.git
cd daily-art-data/ios

# 2) XcodeGen (한 번만)
brew install xcodegen

# 3) 프로젝트 생성
xcodegen generate
open DailyMasterpiece.xcodeproj
```

Xcode에서:

1. **DailyMasterpiece 타깃 → Signing & Capabilities**
   - Team 을 본인 팀으로 선택 (또는 `project.yml` 의 `DEVELOPMENT_TEAM` 에 팀 ID 입력 후 `xcodegen generate` 다시)
   - Bundle Identifier 기본값 `com.dailyart.masterpiece`
   - **App Groups**: `group.com.dailyart.masterpiece` 가 체크되어 있는지 확인
2. **DailyMasterpieceWidget 타깃 → Signing & Capabilities**
   - 같은 Team, 같은 App Group 체크
3. 시뮬레이터 선택 → **Run (⌘R)**

> `xcodegen generate` 는 `DailyMasterpieceApp/Info.plist`(딥링크 `dailyart`),
> `DailyMasterpieceWidget/Info.plist`(WidgetKit extension), 두 타깃의 `.entitlements`(App Group)를
> `project.yml` 내용으로 자동 생성합니다. 이 파일들은 커밋하지 않아도 됩니다.

### 아이폰 실기

- 아이폰을 USB(또는 같은 Wi-Fi)로 연결 → 대상 기기 선택 → Run
- 무료 프로비저닝은 7일마다 다시 설치해야 합니다. App Store 배포에는 유료 개발자 프로그램($99/년)이 필요합니다.
- **6일째 되는 날 미리 갱신하세요** — 만료를 기다리면 프로파일이 풀려 앱이 열리지 않습니다.
  Mac 에서 `cd ios && git pull origin main && xcodegen generate` 로 최신 `main` 을 받은 뒤 Xcode 에서 **⌘R** 로 다시 설치합니다.
  (같은 절차가 §4 실기 체클리스트 3번과 `docs/POLICIES_AND_SECURITY.md` §7.1 에도 있습니다 — 12/17 데일리 디벨롭 제안 1)
- **위젯 추가**: 홈 화면 길게 누르기 → 좌상단 `+` → “하루 한 점” → Small / Medium / Large 선택
  (앱 안에서도 같은 안내를 찾을 수 있습니다 — `정보 · 출처 원칙` › `홈 화면 위젯`)

---

## 2. 구현된 기능

### 데이터

| 동작 | 구현 |
| --- | --- |
| 원격 JSON | 앱 실행·복귀 시 `https://raw.githubusercontent.com/yunsumin94/daily-art-data/main/daily-art.json` 1회 시도 (8초 타임아웃) |
| 무결성(서명) | 같은 경로의 `daily-art.json.sig`(base64 한 줄, Ed25519)를 같은 정책·크기 상한(512 B)으로 함께 받아 **JSON 원문 바이트**에 대한 서명을 `CryptoKit.Curve25519.Signing` 으로 검증. 서명 파일이 없거나(404) 틀리면 `.invalid` 로 거부하고 캐시·번들 유지 — **서명 필수** |
| 롤백 방지 | 새 데이터셋의 `generated_at` 이 현재 **캐시·번들의 최대 `generated_at`**(기준선)보다 과거면 다운그레이드로 보고 거부. 같으면 쓰기 생략. 기준선이 기기 시계보다 1일 이상 미래면 손상으로 보고 제외 |
| 수집 경계 | `RemoteFetchPolicy` — `https` 만, 호스트 `raw.githubusercontent.com` 고정(자격증명·비표준 포트 거부), Content-Length 선확인 + 스트리밍 누적 **1 MiB** 상한 |
| 검증 | `schema_version == 1.0`, 작품 수 1~400, `day` 형식·중복, `artwork_id` 중복 금지, 제목·작가·본문(≤10,000자)·`references`(≤12개) 길이 상한, 색상 `#RRGGBB`, `focal_point` 2값·0~1, `generated_at` ISO 8601 |
| 캐시 | App Group `Library/Caches/dailyart/daily-art.cache.json` — 임시 파일 → 교체(원자적), `.completeFileProtection…`, `isExcludedFromBackup`. 읽을 때도 같은 검증을 통과해야 쓰고, 실패하면 지우고 번들 폴백 |
| 위젯 프리뷰 | App Group `Library/Caches/dailyart/widget_previews/{day}.jpg` — 오늘 카드를 뽑은 날에만(그림이 도착했을 때) 긴 변 900px·JPEG 0.82·300KB 이하로 저장(하루치 1개, 백업 제외). 위젯은 이 파일만 읽어 열린 상태를 그립니다(문학은 이미지 없이 발췌 글) |
| 이미지 | `URLLinkPolicy.safeImageURL`( https + 이미지 호스트 허용목록 8곳, `raw.githubusercontent.com` 은 `/yunsumin94/daily-art-data/` 경로만, `thumb.wikimedia.org` 는 `/wikipedia/commons/thumb/` 경로만, Met 이미지 호스트 `images.metmuseum.org`·`images2.metmuseum.org` 는 `/CRDImages/` 경로만 )만 받고, 리다이렉트는 홉마다 같은 정책으로 다음 주소를 다시 검사(허용 밖이면 차단), 한 장 **12 MB·40 MP** 상한 + ImageIO 다운샘플(**2048px**). 디스크 캐시 200 MB 상한·오래된 순 정리, 백업 제외 |
| 폴백 | 캐시 → 번들 `daily-art.json` → 빈 데이터 |
| 원격 실패 사유 | `RemoteFetchResult.detail` — `signature`(서명 불일치)·`signature_missing`·`signature_format`·`rollback`·`validation`·`too_large` 등. 화면에는 기존과 같이 안내 한 줄만 |
| 위젯 | **네트워크 0회.** App Group 캐시(없으면 번들)만 동기로 읽음 |
| 실패 안내 | 원격이 실제로 실패(invalid/failed)했을 때만 마스트헤드 아래 `최신 작품을 불러오지 못해 저장된 내용을 보여드립니다.` |
| 날짜 | 기기 시간대와 무관하게 Asia/Seoul(KST) 기준 `resolveEntry` — 오늘 없으면 순환 위장 없이 `오늘 작품 준비 중` + 최근 작품 |

**데이터를 넣을 때 (수집 정책 유지)**

> 데이터 경로와 검증 순서는 [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) §3, 날짜 해석과 폴백 사다리는
> [docs/BUSINESS_LOGIC.md](docs/BUSINESS_LOGIC.md) §1~2·§7, 필드 상한과 서명 절차는
> [docs/POLICIES_AND_SECURITY.md](docs/POLICIES_AND_SECURITY.md) §3 에 정리되어 있습니다.

- 데이터를 **고치면 루트 `daily-art.json` 과 `ios/Shared/daily-art.json` 을 같은 바이트로** 두고, `daily-art.json.sig` 를 다시 만들어 함께 커밋합니다. `python3 ios/tools/validate_project.py` 가 둘의 일치와 서명 일치를 검사합니다.
- `generated_at` 은 **데이터를 바꿀 때마다 올립니다**(내림 없음). 롤백 방지는 이 값의 단조 증가에 기대므로, 값이 같으면 앱은 "이미 가진 데이터"로 보고 캐시를 쓰지 않습니다.
- 작품 이미지 호스트는 `ios/Shared/Models.swift` 의 `URLLinkPolicy.imageHosts` 에 있는 것만 받습니다 — 현재 `images.metmuseum.org`·`images2.metmuseum.org`(Met 이미지 CDN — 아래 두 호스트 모두 `/CRDImages/` 경로만)·`www.artic.edu`·`commons.wikimedia.org`·`upload.wikimedia.org`·`thumb.wikimedia.org`(Wikimedia Commons 축소판 — `/wikipedia/commons/thumb/` 경로만) 와 시즌 2 용 `openaccess-cdn.clevelandart.org`(클리블랜드 미술관 Open Access CDN)·`raw.githubusercontent.com`(공유마당·국립중앙박물관 자료의 1,600px 리사이즈본 자체 호스팅)입니다. 새 소장처를 추가하면 이 목록에 호스트를 더해야 이미지가 보입니다. `python3 ios/tools/validate_project.py` 가 데이터셋(루트·번들 사본)의 모든 이미지 URL 호스트를 **이 목록에서 직접 읽어** 대조하므로, 목록에 없는 호스트로 데이터를 넣으면 커밋 전에 정적 검증이 실패합니다.
- 이미지 **리다이렉트도 홉마다** 검사합니다 — `ArtworkImageLoader` 의 `URLSession` 에 `ImageRedirectGuard`(`URLSessionTaskDelegate` `willPerformHTTPRedirection`)를 붙여, 다음 주소를 `URLLinkPolicy.safeImageURL` 로 다시 검증하고 허용 밖이면 `completionHandler(nil)` 로 차단합니다. `commons.wikimedia.org/wiki/Special:FilePath/…` 처럼 리다이렉트가 일어나는 주소(2026-12-22 Wikimedia Commons 축소판)도, Met 이미지 `images.metmuseum.org` → 302 → `images2.metmuseum.org/CRDImages/…`(2026-12-23)도 시작 주소만 통과하는 것으로 끝나지 않습니다.
- 이미지를 끝내 받지 못하면 실패 자리에 **`다시 시도` 버튼**과 이유 두 갈래(오프라인 / 그 외) 안내를 보여 줍니다. 버튼은 재시도 횟수를 `.task(id:)` 키(`loadTaskKey(image:retryCount:)`)에 합쳐 같은 작품을 다시 불러옵니다(12/20). `PlateLoadingView` 의 숨 쉬는 애니메이션과 `CardDeckReveal` 드래그 복귀는 `동작 줄이기` 를 따릅니다.
- `raw.githubusercontent.com` 은 GitHub 전체 저장소를 내주는 호스트라 **경로까지** 묶습니다 — 앱도 이 저장소 경로(`/yunsumin94/daily-art-data/`) 아래만 이미지로 받고, 데이터셋 이미지 URL 은 `/yunsumin94/daily-art-data/<40자리 커밋 SHA>/…` 처럼 **커밋 SHA 로 고정**해야 합니다(`/main/` 같은 브랜치 경로는 정적 검증 실패).
- `story.references[].url` 은 화면에서 `URLLinkPolicy.safeHTTPS` 를 통과할 때만 링크가 되고(그 밖에는 라벨만), 이미지 URL 은 데이터 검증 단계에서 `https` 가 아니면 데이터셋 전체가 거부됩니다.
- `python3 ios/tools/validate_project.py` 가 위 상한·중복·스킴과 함께, Swift 소스의 `http://`·ATS 예외·토큰 패턴, `docs` 의 `<script>`·CSP 메타, **`daily-art.json.sig` 의 실제 서명 검증·개인키 0건**까지 검사합니다.

### 원격 데이터 서명 (P2)

앱은 원격 `daily-art.json` 을 **서명이 맞을 때만** 받습니다. 저장소가 탈취되거나 잘못된 커밋이 올라가도 기존 캐시·번들 데이터로 계속 동작합니다.

| 항목 | 내용 |
| --- | --- |
| 서명 대상 | 루트 `daily-art.json` **파일의 원문 바이트 그대로** (재직렬화·정규화 없음) |
| 서명 형식 | Ed25519 detached 64바이트 → base64 한 줄 → `daily-art.json.sig` (앞뒤 공백·개행 허용, 상한 512 B) |
| 앱 공개키 | `ios/Shared/DatasetSignature.swift` 의 `publicKeyBase64` (32바이트 raw/base64). 공개 정보라 저장소에 있어도 안전 |
| 개인키 | **저장소·앱·PR 에 없음.** 저장소 바깥 파일(기본 예: `~/.dailyart/keys/dailyart-ed25519.key`, mode `0600`)에만 |
| 검증 위치 | `RemoteFetcher.fetchAndCache` — JSON·서명 다운로드 → 서명 검증 → 구조 검증 → 롤백 검사 → 원자적 캐시 교체 |
| 실패 시 | `.invalid` + 기존 캐시·번들 유지(화면 안내 한 줄). 서명 파일 404 는 "서명 없는 데이터셋"이라 수용하지 않음 |

**데이터를 갱신하는 순서** (수집·서명 파이프라인의 정본)

> 키 보관·키 교체·시즌 운영·사고 대응까지 묶은 절차는
> [docs/POLICIES_AND_SECURITY.md](docs/POLICIES_AND_SECURITY.md) §3 에 있습니다.

```bash
# 0) 한 번만 — 개인키 생성 (저장소 바깥 경로, 0600). 공개키는 Swift 파일에 넣습니다.
python3 ios/tools/sign_dataset.py keygen --key ~/.dailyart/keys/dailyart-ed25519.key
#    → 출력된 공개키(base64)를 ios/Shared/DatasetSignature.swift 의 publicKeyBase64 에 붙입니다.
export DAILYART_SIGNING_KEY=~/.dailyart/keys/dailyart-ed25519.key

# 1) 데이터 수정 (generated_at 을 반드시 올립니다) → 번들 사본도 같은 바이트로
# 2) 서명 → 3) 검증 → 4) 커밋
python3 ios/tools/sign_dataset.py sign          # daily-art.json.sig (저장소 루트)
python3 ios/tools/sign_dataset.py verify        # 앱에 박힌 공개키로 검증
python3 ios/tools/validate_project.py           # 루트/번들 동일성 + 서명 + 개인키 0건

git add daily-art.json ios/Shared/daily-art.json daily-art.json.sig
git commit -m "data: season 2 ... (signed)"
```

서명 대상은 파일 바이트이므로 **편집기·도구가 개행이나 공백을 바꾸면 서명이 깨집니다.** 데이터를 고친 뒤에는 항상 `sign` 을 다시 돌리고 `verify` 로 확인합니다. 서명 파일만 먼저 올리거나 데이터만 올리면 그 사이 실행에서는 갱신이 거부되고 캐시가 유지됩니다(안전한 실패).

**음성 테스트** — 변조가 실제로 거부되는지:

```bash
python3 ios/tools/sign_dataset.py selftest
#  JSON 1바이트 변조·빈 JSON·서명 1바이트 변조·잘린 서명(63B)·다른 키·
#  31바이트 공개키·상한 초과 서명 파일 → 모두 거부되어야 통과
```

**키 보관·백업**

- 개인키 파일은 저장소 바깥(`~/.dailyart/keys/…`, mode 0600)에 두고, 암호화된 백업(1Password 등)에 한 부 더 보관합니다. 잃으면 기존 서명을 갱신할 수 없어 키 교체가 필요합니다.
- 키 교체: 새 키 생성 → `public-key` 로 공개키 확인 → `DatasetSignature.swift` 값 교체 → 새 키로 `sign` → 앱 릴리스. 이전 릴리스 앱은 예전 공개키로 검증하므로, **공개키 교체는 앱 업데이트와 데이터 서명을 같은 시점에** 맞춥니다(그 전까지는 예전 키로 계속 서명).
- 키를 저장소에 올릴 일은 없습니다. `validate_project.py` 가 `*.key`·PEM·`private_key` 필드를 발견하면 실패합니다.

### 화면 (Scriptable v3 대응)

> 인터랙션 상태·전이 규칙은 [docs/BUSINESS_LOGIC.md](docs/BUSINESS_LOGIC.md) §3~5,
> 색·글꼴·컴포넌트 값은 [docs/DESIGN_SYSTEM.md](docs/DESIGN_SYSTEM.md) §2~5 에 있습니다.

- **마스트헤드**: `하루 한 점` / `DAILY MASTERPIECE` / 태그라인 `매일 한 점. 회화도 사진도, 문학도.` / 장르 캡스 · 날짜
- **오늘의 카드 뽑기 (메인 인터랙션)**: 오늘 작품 자리에 겹친 카드 스택(뒤 카드 2장 + 맨 위 크림 카드 · 버건디 찢긴 테이프 · 해·수평선 미니 액자)이 놓입니다. 맨 위 카드를 탭하거나 좌우로 밀면 카드가 날아가고, 아래에 있던 액자/문학 페이지가 스프링으로 드러납니다(햅틱 · `동작 줄이기`를 켜면 바로 드러남). 글자 크기는 iOS 텍스트 크기 설정(Dynamic Type)을 따르고, 카드 안에서만 상한을 두어 넘치지 않습니다(12/17). 카드는 하루 한 번 — 뽑은 날짜를 App Group UserDefaults(`dailyart.drawnDay`)에 두어 같은 날 다시 열면 바로 작품이 보입니다.
- **액자**: 다크 월넛 그라데이션 테 + 리프 + 매트보드, 탭하면 라이트박스(핀치 확대 5배·이동·가로 보기·원래 크기·닫기)
- **문학**: 액자 대신 시집 한 페이지(원문 · 옮김 · 저본), 고유의 여백과 세리프
- **명판**: 제목 · 작가 · 날짜/재료 · 크기 · 소장처 · 명판 아래 `공유`(문학 지면과 공통 — 회화·사진·조각도 `ShareLink` 로 메타 요약을 보냄, 12/19)
- **내 서랍**: 별 버튼으로 담기/빼기, 지난 전시실 `전체 / ★ 내 서랍` 탭
- **한 장 뽑기 (지난 작품)**: 액자 아래 `한 장 뽑기` 카드 더미 줄과 지난 전시실 상단에서 열립니다. 겹친 카드가 좌우 스와이프·탭으로 날아가고, 다음 카드가 88°에서 돌아오며 작품 앞면이 드러납니다. 앞면에서 바로 내 서랍 담기·그 날짜 열기. 한 바퀴를 돌기 전에는 같은 카드가 다시 나오지 않습니다. `동작 줄이기` 를 켜면 카드가 날거나 뒤집히지 않고 바로 앞면을 봅니다(12/17).
- **지난 전시실**: 최근 30점부터 보여 주고, 지난 작품이 30점을 넘으면 하단 `이전 N점 더 보기`로 30점씩 펼침(한 장 뽑기 풀은 최근 30점 그대로), `?day=` 없이 앱 내 즉시 이동, 앞뒤 날짜(`← 12·09` / `12·11 →`), 미래 날짜 제외
- **푸터**: `내일 00:00, 새 작품이 도착해요` / 시즌 마지막 날은 `이번 시즌의 마지막 작품이에요 · 지난 전시실에서 다시 만나요`(시즌 번호 없음 — 시즌 2를 이어 붙여도 1/31 에 '시즌 1'이 남지 않도록 2026-12-23 중립화)
- **정보 · 출처 원칙**: 푸터 콜로폰의 `정보 · 출처 원칙`에서 여는 시트(`InfoSheetView`). ① 작품의 권리 — 원본 작품(보호기간·PD)과 이미지 파일 권리를 따로 확인, PD·CC0·CC BY 4.0(출처 표시·변경 시 함께 표시)·공공누리 제1유형만, 변경 금지(ND) 자료는 원본 그대로 ② 출처·라이선스 확인 — 작품 상세 `출처 · 라이선스`, 명판 대조, `daily-art.json`의 source/image 기록 ③ 오류·권리 문의 — 공개 저장소 이슈(개인 연락처 없음) ④ **홈 화면 위젯** — 홈 화면 길게 누르기 → `＋` → “하루 한 점” → Small/Medium/Large, 옮기기·지우기, 알림 권한과 별개, iOS 18 색조 모드 (12/17) ⑤ 개인정보 처리방침 링크(`PRIVACY.md`). 작품별 `출처 · 라이선스` 표기는 그대로 둡니다.
- **홈 화면 위젯 안내 (12/17 데일리 디벨롭 제안 2)**: 첫 카드를 뽑아 작품이 드러난 자리에서, 홈 화면 위젯이 **확인되지 않았고 안내한 적이 없을 때만** 한 번 부드럽게 묻습니다 — `설치된 위젯을 확인하지 못했어요.` · `[위젯 추가하는 방법]`(정보 시트의 `홈 화면 위젯` 절로 이동) / `[괜찮아요]`. 빈 배열을 '미설치'로 단정하지 않고, 조회 실패에는 아무것도 띄우지 않으며, 닫으면 `dailyart.widgetGuideShown` 플래그로 다시 뜨지 않습니다. 위젯 1안 디자인·데이터·타임라인은 그대로입니다.

### 위젯 (봉투 1안 오리지널 + 열린 상태 미니멀 프리뷰)

> Canvas 좌표와 그리기 순서, 색조 모드·열린 상태 사양은 [docs/DESIGN_SYSTEM.md](docs/DESIGN_SYSTEM.md) §6,
> 타임라인·캐시 경로는 [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) §3.7 에 있습니다.

- **봉투(기본)** — 아직 오늘의 카드를 뽑지 않았거나 준비 중이거나 보여 줄 그림·발췌가 없을 때 1안 오리지널 그대로:
  - 크림 `#E4DBCD` 바탕 + 더스티 블루 `#A2B4C3` 세로 스트라이프 + 실밥/위사 결
  - 코튼지 카드 `#F6F0E7`, 반투명 겹침 그림자, 종이 얼룩·섬유, 1px 테
  - 버건디 `#74313B` 찢긴 테이프 + 접힘 + 그림자
  - 손그림: 소용돌이 · 액자 · 반짝 별 · 물결 · 김이 오르는 찻잔 (2회 긋기 지터)
  - 타이포: `A new piece has arrived`(SnellRoundhand) · `오늘의 그림 한 점이 / 도착했어요.`(AppleMyungjo) · `NO. 07  ·  DEC 09` · `haru han jeom`
  - Small 155×155 / Medium 329×155 / Large 329×345 기준 비율을 위젯 실폭에 맞춰 스케일
- **열린 상태 미니멀 프리뷰 (2026-12-26, 사용자 선택 `✨ 미니멀`)** — 오늘의 카드를 한 번 뽑으면(`drawnDay == dayKey`) 봉투 없이 오늘 작품만 최소한으로:
  - 회화·사진·조각 — 앱이 받아 둔 그림을 줄여 App Group `Library/Caches/dailyart/widget_previews/{day}.jpg` 에 저장한 프리뷰(긴 변 900px·JPEG 0.82·300KB 이하)를 자르지 않고 `scaledToFit` 으로 비율 그대로 위젯 안에 맞춥니다(가로로 긴 작품은 가로 너비가, 세로로 긴 작품은 세로 높이가 fit). 남는 자리는 코튼지 한 장(`Palette.hoyCard`)이고, 그림 둘레에만 작은 여백을 둔 뒤 작품 아래 코튼지 위에 작게 제목만(`Palette.hoyInkSoft` · 한 줄 · … 말줄임). 스트라이프·테이프·손그림·어두운 그라데이션·사진 위 글씨 없음
  - 문학 — 코튼지 한 장(`Palette.hoyCard`)에 `text_excerpt` 앞 1~2줄을 가운데 두고, 아래에 작게 제목만. 글자를 줄이지 않고 `lineLimit`(Small 3·Medium 3·Large 5) + `.truncationMode(.tail)` 로 … 말줄임
  - 프리뷰 파일은 새 날짜를 저장할 때 지난 날짜 파일을 지워 하루치만 남깁니다. 자정(KST)이 지나면 새 날짜의 작품은 아직 뽑지 않은 상태라 저절로 봉투로 돌아갑니다
  - 탭 → `dailyart://day/YYYY-MM-DD`
- 갱신: 오늘 + 다음 이틀 엔트리, `.after(다음 날 00:01 KST)` — 자정에 새 작품으로 교체
- **iOS 18 홈 화면 색조(Tinted) 모드** (12/12 합의 ②): `@Environment(\.widgetRenderingMode)` 로만 분기합니다. `.fullColor`(기본)는 위 1안 오리지널 봉투(열렸으면 미니멀 프리뷰)를 그대로 그리고(색·Canvas·테이프·글꼴 불변), `.accented` 일 때만 배경을 투명하게 두고 글자·얇은 선·찻잔 선 심볼만 남긴 단순 구성(`HoyTintedCard`, `.widgetAccentable()`)으로 바뀌어 불투명 덩어리로 뭉개지지 않습니다. 색조 모드에서도 카드를 뽑은 뒤에는 Canvas 없이 작품 제목을 깔끔하게 보여 줍니다. iOS 26 의 `.vibrant` 등 새 모드는 `default` 로 같은 단순 구성에 들어갑니다. iOS 17 이하에는 `if #available(iOS 18.0, *)` 로 1안 코드만 남습니다.

### 알림

> 권한 상태 판정·제안 카드 노출 조건·예약 예산은
> [docs/BUSINESS_LOGIC.md](docs/BUSINESS_LOGIC.md) §6 에 있습니다.
- 매일 **07:30 KST**, 제목 `오늘의 작품이 도착했어요`, 본문은 장르별 티저(작품명·작가명 없음)
- 앱 실행·복귀 때 남은 날짜를 일괄 예약(`dailyart-YYYY-MM-DD`), 계획 밖·지난 알림은 삭제
- iOS 대기 한도(약 64건)를 고려해 다른 앱 알림 수를 뺀 예산 안에서 최대 60건
- 알림 탭 → 그 날짜 작품으로 이동
- **첫 실행 권한 온보딩 (12/13 합의 ① ⓑ, 맥락 요청)**
  - 앱을 켜자마자 시스템 권한 다이얼로그를 띄우지 않습니다. 예전 `didRequest` 불리언 대신 `NotificationPermission` 이 매번 `notificationSettings().authorizationStatus` 로 상태를 읽습니다.
  - 오늘의 카드를 뽑아 작품이 드러난 자리(액자 아래)에서 한 줄로 제안합니다 — `내일 아침 7시 30분, 새 작품이 도착하면 알려드릴까요?` · `알림 받기` / `나중에`.
  - 시스템 다이얼로그는 **`알림 받기`를 누른 순간에만** 뜹니다. 허용되면 07:30 예약을 맞추고 "알림을 켰어요"를 잠깐 보여 준 뒤 닫힙니다.
  - 거부(`.denied`)되면 같은 자리가 `설정에서 알림 켜기`(앱 설정 화면으로)로 바뀌고, `정보 · 출처 원칙` 시트에도 현재 상태와 켜기·설정 열기 줄이 있습니다.
  - `나중에`는 이번 세션 안내만 접습니다. 이미 허용된 기기에서는 앱 시작·복귀 때 조용히 예약만 갱신합니다.

### 앱 아이콘

- `Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png` — 1024×1024, 알파 없는 RGB PNG
- 크림 종이 바탕 + 다크 월넛·버건디 액자 + 골드 베벨, 액자 안은 버건디 해와 수평선(텍스트 없음)
- `project.yml` 의 `ASSETCATALOG_COMPILER_APPICON_NAME: AppIcon`
- 다시 그리기: `python3 tools/make_appicon.py --preview` (4× 슈퍼샘플링 → LANCZOS, 미리보기는 `.icon-preview/` 에 생성·미커밋)

### 딥링크

```
dailyart://day/2026-12-05
dailyart://day/2026-12-05?filter=favorites
dailyart://past
dailyart://today
```

---

## 3. 검증 (Linux에서 이미 수행)

```bash
python3 ios/tools/validate_project.py   # 저장소 루트에서 (또는 ios/ 안에서 python3 tools/validate_project.py)
python3 -m unittest discover -s ios/tools -p "test_*.py"   # 시즌 1·2 보존 가드·시즌 2 빌더·범용 build_season 단위 테스트 (41건)
```

`validate_project.py` 는 매 실행마다 `season1_guard.py` 의 **시즌 1·2 무변경 가드**를 함께 돕니다 — 정규화 직렬화(UTF-8 · `sort_keys=True` · `separators=(',', ':')` · `ensure_ascii=False`) 규칙으로 시즌 1 30점 배열 전체 SHA-256 (`bb0eea24…d735`)과 시즌 2 30점 배열 전체 SHA-256 (`dd6a4426…4f61`, `artworks[30:60]`, 2027-01-02 ~ 2027-01-31)을 각각 레코드별 해시 30개·핵심 필드·날짜 연속과 함께 앵커와 대조하고, 제목 1글자 변형(시즌 1 NO.01 · 시즌 2 NO.31) 같은 변이 자기 검사를 매번 확인합니다(시즌 3 를 이어 붙여도 `artworks[30:60]` 구간만 검사). 시즌 3 이후 후보는 `build_season.py --season 3 --start 2027-02-01 --days 28|30`(또는 `--end`)으로 만들고 `--dry-run` 으로 확인합니다 — 28일(2027-02-28까지, NO. 61~88)과 30일(2027-03-02까지, NO. 61~90)을 모두 지원합니다. 데이터 커버리지는 현재 날짜가 아니라 고정 기준일 `DATA_COVERAGE_END = "2027-01-31"` 과 `range.end` 의 일치로만 확인합니다(`2027-02-01` 만료 — 갱신 절차는 `docs/CURATION_GUIDE.md` §3.4).

검사 항목: Swift 22개 파일(앱·위젯·공용) + 테스트 13개 파일의 괄호 균형(문자열 보간 인식 렉서)·tree-sitter 문법 트리 · import 위치 · 타깃 경계(공용/위젯이 앱 전용 타입·`UNUserNotificationCenter`·원격 fetch 를 쓰지 않는지) · `@main` 개수 · `daily-art.json` 스키마/중복 날짜·`day` 엄격 오름차순·하루씩 연속(빈 날 없음)·`range` 일치 · **P2 서명**(`daily-art.json.sig` 를 앱 공개키로 실제 검증, 루트/번들 바이트 일치, Swift 의 `Curve25519` 검증·롤백 방어 배선, 저장소 내 개인키·PEM·`*.key` 0건) · `project.yml` YAML·App Group·URL Scheme · 확정 카피/팔레트 상수 · 위젯 구성요소 · 화면 구성요소(오늘의 카드 스택·한 장 뽑기) · **정보 · 출처 원칙 시트**(필수 문구·이슈/개인정보 링크·전화번호/이메일 0건·ContentView 진입점) · **위젯 색조 모드**(`widgetRenderingMode` 분기·1안 요소 보존) · **`docs/` GitHub Pages 2장**(지원·개인정보 페이지의 이메일·이슈·Pages URL·전화번호 0건, `APP_STORE.md`·`InfoSheetView`·`PRIVACY.md` 의 URL 일관성, 위젯 FAQ 카드 뽑기 안내·방침의 위젯 프리뷰 저장·`APP_STORE.md` 열린 프리뷰·스크린샷 6장 가드) · **AppIcon**(1024×1024·알파 없음·Contents.json·빌드 설정) · **PrivacyInfo.xcprivacy**(앱·위젯, CA92.1) · 제거된 `PaperReveal` 흔적·`openedDays` 잔존 여부 · **접근성·위젯 안내**(`check_accessibility`: 한 장 뽑기 시트의 `accessibilityReduceMotion`·`Typography` 의 Dynamic Type 배선·정보 시트 `홈 화면 위젯` 절·위젯 안내 문구·`getCurrentConfigurations`·1회 플래그 키) · **테스트 타깃**(`DailyMasterpieceTests`·`bundle.unit-test`·앱 의존·공유 스킴, 픽스처 `Fixtures/daily-art.json.sig` 가 루트 서명과 같은 바이트, `.github/workflows/ios-ci.yml`·`tools/ci_destination.py` 존재) · **문학 공유·위젯 VoiceOver**(`check_sharing_and_widget_voiceover`: 원문|옮김 세그먼트·`.textSelection(.enabled)`·`ShareLink`·`ArtworkShareText` 의 `text_note` 0건·`WidgetAccessibility` 라벨이 1안 카드와 색조 카드 두 곳에·`.widgetURL` 유지) · **비문학 공유·지난 전시실 더 보기**(`check_nonlit_share_and_past_room_paging`: `FramedPlateView` 번호·전체 전달·`ArtworkShareRow`·`limit: nil` 전체 목록·30점 단위 페이지네이션 함수·한 장 뽑기 풀 30점 보존) · **이미지 리다이렉트 홉 가드**(`check_image_redirect_guard`: `thumb.wikimedia.org`·Commons 축소판 경로 `thumbImagePathPrefix`·Met 이미지 호스트 `images2.metmuseum.org`·`metImagePathPrefix`(`/CRDImages/`)·`willPerformHTTPRedirection` 홉마다 `safeImageURL` 재검사·`completionHandler(nil)` 차단·세션 delegate 배선) · **마지막 날 푸터 중립 문구**(`check_constants` — `이번 시즌의 마지막 작품이에요 · 지난 전시실에서 다시 만나요`, `시즌 1의 마지막` 0건) · **스크린샷 합성 도구·스토어 카피 정합성**(`check_screenshots_and_store_copy`: `compose_screenshots.py` §7.5 상수·`--verify`·`--self-test`·문법, APP_STORE `매일 00:00` 시각 보장 문구 0건·Cleveland Museum of Art 출처, ARCHITECTURE 60점 범위, README §6 GitHub Pages·URL 200 체크) · **이미지 실패 복구·문학 발췌 표기**(`check_image_recovery_and_literature_copy`: `ImageLoadFailureReason`·`ImageFailureCopy`·`다시 시도`·`onRetry`·`loadTaskKey`·`retryCount`·`accessibilityReduceMotion`·라이트박스 라벨, `CardDeckReveal` 드래그 복귀 분기, `Genre.arrivalMain` `오늘의 글 한 편이`·`excerpt_label`·`excerptHeading`·중립 `본문`, 「동백꽃」 괄호 복원·중략 `…`·`text_note` 발췌, 옛 문구 `시 전문`·`시 한 편` 0건) · **열린 상태 위젯 미니멀 프리뷰**(`check_opened_widget_preview`: `WidgetPreviewStore` 의 `widget_previews`·긴 변 900px·JPEG 0.82·300KB·`isOpened`·`openedPreviewKind`·`prunePreviews`·ImageIO 썸네일·`UIApplication` 0건, `WidgetExcerpt` 2줄·120자·…, `WidgetAccessibility.openedLabel`, `WidgetPreviewSync` 의 `WidgetCenter.shared.reloadAllTimelines()`·`markOpened`·`cacheIfOpened`, `DailyArtModel.markDrawn`·`ArtworkImageView.onLoaded`·`ContentView` 관통, 위젯의 `HoyFullColorCard`·`HoyOpenedCard`·봉투 폴백·`truncationMode(.tail)` 3곳 이상, 봉투 `HoyWidgetCard` 제목·이미지 0건·위젯 `URLSession` 0건).

### 단위 테스트 (`xcodebuild test`)

`DailyMasterpieceTests` 는 네트워크·App Group 캐시를 쓰지 않는 결정적 테스트입니다.
앱 타깃을 테스트 호스트로 쓰므로(XcodeGen 이 `TEST_HOST` 자동 설정) `@testable import DailyMasterpiece` 로
내부 타입을 직접 검사합니다.

```bash
cd ios
xcodegen generate

# ① CI 와 같은 방식 — 설치된 시뮬레이터를 골라 UDID 로 실행
DESTINATION="$(python3 tools/ci_destination.py)"
xcodebuild test -project DailyMasterpiece.xcodeproj -scheme DailyMasterpiece \
  -destination "$DESTINATION" CODE_SIGNING_ALLOWED=NO

# ② 이름으로 지정하려면 (설치된 기기: xcrun simctl list devices available)
xcodebuild test -project DailyMasterpiece.xcodeproj -scheme DailyMasterpiece \
  -destination 'platform=iOS Simulator,name=iPhone 16' CODE_SIGNING_ALLOWED=NO
```

| 테스트 | 확인하는 불변식 |
| --- | --- |
| `DatasetSignatureTests` | 저장소에 커밋된 `daily-art.json.sig` 가 **앱에 박힌 공개키**로 번들 데이터셋 원문 바이트를 통과 / 1비트·1바이트 변조, 내용을 고쳐 다시 쓴 JSON, 빈·손상 base64, 63바이트·64바이트 오서명, 상한 초과 서명 파일은 모두 거부 |
| `RemoteFetchPolicyTests` | 데이터셋·서명 URL 은 `https` + `raw.githubusercontent.com` 만(자격증명·비표준 포트·프래그먼트·유사 호스트 거부), 링크는 `URLLinkPolicy.safeHTTPS`, 이미지는 호스트 허용목록 8곳(`raw.githubusercontent.com` 은 자체 호스팅 저장소 경로만, `thumb.wikimedia.org` 는 Commons 축소판 경로만, Met `images`·`images2` 는 `/CRDImages/` 경로만 — Met 외 소장처는 경로 제한 없음) |
| `ImageRedirectPolicyTests` | 이미지 리다이렉트 홉마다 다음 주소를 `safeImageURL` 로 검사 — 허용된 Wikimedia 축소판 홉·Met 홉(`images.metmuseum.org` → `images2.metmuseum.org/CRDImages/…`)은 따라가고, 허용목록 밖 호스트·http·잘못된 경로(Met `/CRDImages/` 밖 포함)·다른 raw 저장소는 차단, 상대 `Location` 은 응답 주소 기준으로 풀고 다른 호스트로 가는 상대 주소도 차단. `ImageRedirectGuard` delegate 가 결정을 한 번에 내림 |
| `RollbackGuardTests` | `generated_at` 이 기준선보다 과거면 롤백으로 거부, 같으면 캐시가 있을 때 쓰기 생략, 파싱 불가 값 거부, 표기(Z/오프셋)와 무관한 시각 비교 |
| `DatasetValidationTests` | `schema_version`·작품 수·`day`/`artwork_id` 중복·길이·이미지 `https`·색상 표기·`focal_point` 검증, `day` 역순(`day_order_…`)·빈 날(`day_gap_…`)·`range` 불일치(`range_mismatch`) 거부, 60점 연속 시즌 통과 |
| `ArtworkResolutionTests` | 번들 데이터셋이 실제로 앱 번들에 실려 검증을 통과 / KST 기준 `resolveEntry` 의 exact·before·gap·after, 과거·미래 날짜 규칙, 지난 전시실·내 서랍·앞뒤 날짜, 45·65점에서 기본 30점 대비 `limit: nil` 전체 조회와 30점 단위 더 보기(확장·남은 개수·안내 문구) |
| `WidgetGuideTests` | 첫 카드 뒤 위젯 안내가 **위젯이 확인되지 않았고 안내한 적이 없을 때만** 뜨는지, 이미 설치·조회 실패·1회 안내 뒤에는 조용한지, 안내 판단의 `kind` 가 위젯 타깃과 같은지 |
| `ArtworkShareTextTests` | 공유문이 제목·작가·연도·`NO. X — Y`·원문·옮김·출처/번역자를 담고, 감상·해설인 `text_note` 와 스토리 본문은 빼는지, 번역 없는 작품에서 옮김 절이 사라지는지, 비문학은 메타만 요약하는지, 번들 비문학·호쿠사이 회화가 작품 번호와 출처를 담아 공유되는지, **발췌본은 `excerpt_label`(「동백꽃 발췌」)을 달고 원제·발췌 라벨이 없으면 중립 `본문`으로 내려가는지, 번들 「동백꽃」이 괄호 복원·중략 표시와 함께 발췌 제목으로 공유되는지** |
| `WidgetAccessibilityTests` | 위젯 VoiceOver 라벨이 장르별 도착 문구·번호·날짜를 담고 작품 제목·작가를 넣지 않는지(문학은 `오늘의 글 한 편이 도착했어요.`), 준비 중에는 번호 없이 날짜만 읽는지, 힌트가 탭 동작을 안내하는지. **열린 상태**에서는 도착 안내 대신 장르와 제목(`하루 한 점. 회화 「별이 빛나는 밤」.`)을 읽고, 제목이 비면 도착 안내로 되돌아가는지 |
| `WidgetOpenedStateTests` | 위젯 열림 판정 — 뽑기 전·다른 날 기록·준비 중이면 봉투, 같은 날 뽑았으면 열림, 다음 날 00:01 KST(`KST.nextMidnight`)가 지나면 다시 봉투, 잘못된 날짜 키는 열지 않음. 시각 장르만 프리뷰 이미지를 쓰고, 그림이 없거나 문학 발췌가 비면 `.sealed`(봉투)로 되돌아가는지 |
| `WidgetPreviewStoreTests` | 임시 폴더 격리 — 프리뷰 저장이 `widget_previews/{day}.jpg`(JPEG)로 긴 변 900px 이하·300KB 이하로 줄어드는지, 비율 유지·확대 금지, 같은 날 덮어쓰기, 다른 날을 저장하면 지난 프리뷰 정리(하루치만), 잘못된 날짜 키 거부, 없는·상한 초과·디코드 불가 파일은 nil(봉투 폴백) |
| `WidgetExcerptTests` | 문학 발췌 — 빈 값·공백만 있으면 빈 결과, 앞의 1~2줄만(빈 줄 건너뛰고 줄바꿈 유지), 긴 줄은 120자에서 … 로 끊김, 번들 데이터의 모든 문학 항목이 위젯에 올릴 짧은 발췌를 만드는지 |
| `FooterCopyTests` | 마지막 날 푸터가 시즌 번호 없는 중립 문구(`이번 시즌의 마지막 작품이에요 · 지난 전시실에서 다시 만나요`)이고 `시즌 1` 이 박히지 않는지 |
| `ArtworkImageFailureTests` | `URLError` 코드가 오프라인(`.notConnectedToInternet` 등 4종)과 그 외(타임아웃·취소·모양 모를 오류)로 갈리는지, 후보 주소 실패 중 하나라도 오프라인이면 대표 이유가 `.offline` 인지, 실패 문구가 이유 두 갈래로 갈리고 `다시 시도` 라벨이 하나인지, 재시도 횟수가 `.task(id:)` 키(`loadTaskKey`)를 바꾸는지 |

### GitHub Actions — `.github/workflows/ios-ci.yml`

`main` 대상 PR 과 `main` 푸시에서 두 잡이 돕니다.

| 잡 | 러너 | 하는 일 |
| --- | --- | --- |
| `정적 검증` | `ubuntu-latest` | `pyyaml`·`cryptography`(서명 실검증)·`tree-sitter` 설치 후 `python3 ios/tools/validate_project.py` |
| `xcodebuild test` | `macos-15` | `brew install xcodegen` → `xcodegen generate` → `tools/ci_destination.py` 로 **설치된 최신 iOS 런타임의 iPhone** 을 골라 `xcodebuild test` (`CODE_SIGNING_ALLOWED=NO`) |

- 시뮬레이터를 이름(`iPhone 16`)으로 고정하지 않습니다. Xcode 가 올라가 기기 이름이 바뀌어도 목적지 선택이 깨지지 않습니다.
- 실패하면 `xcodebuild-test.log` 와 `TestResults.xcresult` 를 아티팩트(7일)로 남깁니다.
- 서명·배포 인증서가 없어도 도는 구성이라 **PR 마다** 앱 빌드 + 단위 테스트가 검증됩니다.
- 액션은 태그 대신 **커밋 SHA** 로 고정합니다(`actions/checkout` v4.4.0, `actions/setup-python` v5.6.0, `actions/upload-artifact` v4.6.2). 체크아웃 두 곳 모두 `persist-credentials: false` 라 토큰이 작업 공간에 남지 않습니다.
- 파이썬 의존성은 버전을 고정하고 바이너리 휠만 설치합니다(`pip==26.3.1`, `pyyaml==6.0.3`, `cryptography==50.0.2` + 전이 의존 `cffi==2.1.1`·`pycparser==3.12`, `tree-sitter==0.27.0`, `tree-sitter-swift==0.7.4`).
- `.github/dependabot.yml` 이 GitHub Actions 를 주간으로 점검해 SHA 갱신 PR 을 제안합니다.

Mac에서 빌드만 확인하려면:

```bash
xcodebuild -project DailyMasterpiece.xcodeproj -scheme DailyMasterpiece \
  -destination 'platform=iOS Simulator,name=iPhone 16' build
```

---

## 4. 아이폰 실기 검증 체크리스트 (10항)

Mac 앞에 앉아 위에서부터 차례로 확인합니다. Linux 정적 검증(3장)은 빌드·서명·실기 동작을 보증하지 않습니다.
통과한 항목은 `☐` → `☑` 로 바꾸고, 옆에 날짜와 기기(iOS 버전)를 적습니다. 실패한 항목은 이 저장소 이슈로 남깁니다.

| # | 확인 항목 | 방법 | 통과 기준 | 상태 |
| --- | --- | --- | --- | --- |
| 1 | `xcodegen generate` | `cd ios && xcodegen generate` | `DailyMasterpiece.xcodeproj` 가 생성되고, `DailyMasterpieceApp/Info.plist`(URL Scheme `dailyart`)·`DailyMasterpieceWidget/Info.plist`·두 타깃 `.entitlements` 가 함께 만들어진다 | ☐ |
| 2 | Team · App Group | 두 타깃 `Signing & Capabilities` | 앱·위젯이 **같은 Team**, `group.com.dailyart.masterpiece` 가 **둘 다** 체크되어 있고 서명 오류가 없다 | ☐ |
| 3 | 무료 프로비저닝 7일 | 6일째 되는 날 Mac 에서 `cd ios && git pull origin main && xcodegen generate` → Xcode 에서 Run(⌘R) 로 재설치 | 기기에 설치·실행된다. 무료 계정이면 7일 뒤 재설치가 필요하고(만료를 기다리면 앱이 열리지 않음), 유료 개발자 프로그램에서는 해당 없음 | ☐ |
| 4 | 위젯 Small/Medium/Large 배치 | 홈 화면 길게 누르기 → 좌상단 `+` → “하루 한 점” → 세 크기 각각 배치 | 세 크기 모두 코튼지 바탕·더스티 블루 스트라이프·버건디 찢긴 테이프·미니 액자가 그려지고, `오늘의 그림 한 점이 / 도착했어요.`·`A new piece has arrived`·`NO. 07 · DEC 09` 가 잘리거나 겹치지 않는다 | ☐ |
| 5 | 07:30 알림 권한·온보딩·첫 배달 | 새로 설치(권한 미결정)로 앱 실행 → 첫 화면에 다이얼로그가 **뜨지 않는지** 확인 → 오늘의 카드를 뽑아 액자 아래 제안 카드에서 `알림 받기` → 시스템 다이얼로그 허용 → 다음 날 07:30 배너 확인. 거부 쪽은 다시 설치해 `알림 받기` → `허용 안 함` 후 같은 자리가 `설정에서 알림 켜기`로 바뀌는지, 설정에서 켜고 돌아오면 상태가 `켜짐`으로 바뀌는지 확인 | 제목 `오늘의 작품이 도착했어요`, 본문은 장르 티저(작품명·작가명 없음). 배너를 탭하면 그 날짜 작품이 열린다. **권한을 거부해도 앱·위젯은 정상 동작**하고 안내만 남는다 | ☐ |
| 6 | 딥링크 | Safari 주소창에 `dailyart://day/2026-12-05`, `dailyart://past`, `dailyart://today` | 각각 그 날짜 작품 / 지난 전시실 / 오늘 작품이 열리고, 위젯·알림에서 들어온 경우도 같은 화면으로 이어진다 | ☐ |
| 7 | 카드 뽑기 하루 1회 | 오늘의 카드를 탭 또는 스와이프로 뽑은 뒤 앱을 완전히 종료하고 다시 실행 | 다시 열면 카드가 겹쳐 있지 않고 액자/문학 페이지가 바로 보인다(`dailyart.drawnDay`). 다음 날 00:00 이후에는 다시 카드가 겹쳐 있다 | ☐ |
| 8 | AppIcon 실기 크기 | 홈 화면·앱 전환 화면의 아이콘 | 60/120/180pt 에서 크림 종이·월넛 액자·골드 베벨이 뭉개지지 않고, 알파가 없어 검은 테두리나 모서리 아티팩트가 없다 | ☐ |
| 9 | 홈 화면 색조 모드 위젯 | 홈 화면 길게 누르기 → 편집 → 색조(사용자 설정) 선택 후 Small/Medium/Large 확인 | 세 크기 모두 불투명한 한 덩어리로 뭉개지지 않고 `A new piece has arrived` · `오늘의 그림 한 점이 / 도착했어요.` · `NO. XX · MMM DD` 가 시스템 색 위에서 읽힌다. 화면을 기본(전체 색)으로 돌리면 1안 오리지널이 그대로 보인다 | ☐ |
| 10 | 데이터셋 서명 검증 (P2) | (a) 정상 실행 후 `daily-art.json.sig` 가 있는 `main` 데이터로 갱신되는지 (b) 서명을 바꾸지 않고 `daily-art.json` 만 고친 가짜 파일을 `RemoteFetcher.fetchAndCache(url:)` 로 넣어 보기(디버그 빌드·테스트 코드) | (a) 새 데이터가 뜨고 캐시 파일이 바뀐다 (b) `detail == "signature"`, 기존 캐시가 그대로 남고 안내 한 줄이 뜬다 | ☐ |
| 11 | 위젯 열린 상태 미니멀 프리뷰 | 홈 화면에 위젯 배치 → 앱에서 오늘의 카드 뽑기 → 홈 화면으로 돌아와 Small/Medium/Large 확인. 회화·사진·조각은 그림을 자르지 않고 비율 그대로 코튼지 안에 맞추고 아래에 제목만, 문학은 코튼지에 발췌 + 아래 제목만. 다음 날 00:00 이후 새 작품은 봉투로 돌아온다. 앱을 지우고 다시 설치하지 않아도 되고, 이미 오늘 카드를 뽑아 둔 상태라면 앱을 한 번 열면 프리뷰가 저장된다 | 세 크기 모두 작품 전체(가로로 긴 작품은 좌우, 세로로 긴 작품은 위아래)가 잘리지 않고 보이며, 남는 자리는 코튼지 바탕, 제목이 한 줄(아래)로 보이고 긴 제목·발췌는 … 로 말줄임된다. 색조 모드에서도 열려 있으면 제목이 읽힌다. 봉투(아직 뽑기 전)는 예전 그대로다 | ☐ |

> 이 목록의 1~11번은 Mac 실기용입니다. 시뮬레이터로 대신 확인할 수 있는 항목은 1·2·4·5·6·7·9·10·11번이고, 3·8번은 실제 기기가 필요합니다.

---

## 5. App Store 심사 대비 체크리스트 (12/10~11 합의 4항)

2026-12-10~11 `Claire-GPT-Agent`(`1580718926420254874`)·피클 합의로 정한 **사전 점검 목록**입니다.
네 항목을 통과해도 심사 통과를 보장하지 않으며, 심사자가 물을 때 바로 꺼낼 수 있는 근거를 남기는 것이 목적입니다.

| # | 항목 | 확인 방법 | 남길 증거 | 상태 |
| --- | --- | --- | --- | --- |
| 1 | 오프라인 번들 폴백 | 기내 모드(또는 Wi-Fi·셀룰러 끔)로 앱 실행. 위젯은 네트워크를 쓰지 않으므로 함께 확인 | 오늘 작품이 번들 `Shared/daily-art.json`(스키마 1.0, **60점** = 시즌 1 30 + 시즌 2 30)으로 뜨고 빈 화면이나 잘못된 상태가 없다. 원격이 실제로 실패했을 때만 `최신 작품을 불러오지 못해 저장된 내용을 보여드립니다.` 한 줄이 뜬다 | 스크린샷 2장(정상·오프라인) | ☐ |
| 2 | 작품별 권리·출처 근거 문서화 | 작품마다 **작품 자체의 권리**(작가 사후 50/70년, 1962-12-31 이전 작고자는 종전 50년)와 **이미지 파일의 권리**(소장처 복제물 라이선스)를 따로 확인 | 작가·작품명·소장처·출처 URL·라이선스 유형(PD · CC0 · CC BY 4.0 · 공공누리 제1~4유형)·확인일·근거 링크를 작품별 표로. 변경금지(ND) 자료에는 크롭·색보정·프레임 합성을 하지 않고, 액자·색보정은 제1유형·CC0·CC BY 4.0 자료에만 적용(CC BY 4.0 은 바꾼 내용을 상세에 함께 표시) | 권리 확인 표 — `docs/SEASON2_LINEUP.md` §2(시즌 2 30점) | ☐ |
| 3 | 앱 내 경험 명시(작품 상세·전시실·서랍) | 심사 메모와 스크린샷에 위젯 외 화면을 분명히 적는다 | 오늘의 카드 뽑기 → 액자·명판·1분 스토리, 지난 전시실(최근 30점·앞뒤 날짜 이동), 내 서랍(★) 세 경로를 심사 메모에 한 줄씩. “위젯만 있는 앱”으로 보이지 않게 | 스크린샷 6장(6.9형) | ☐ |
| 4 | 개인정보·네트워크 안내 일치 | `PRIVACY.md`·`PrivacyInfo.xcprivacy`·App Store Connect 개인정보 답변·심사 메모를 나란히 놓고 대조 | 네 곳 모두 “수집 없음·계정 없음·추적 없음·UserDefaults 사유 CA92.1”로 같고, 네트워크는 ① `daily-art.json` 1회 ② 작품 이미지(소장처 서버 또는 공개 GitHub 저장소 `raw.githubusercontent.com`) ③ 이용자가 누른 출처 링크(Safari)뿐이라고 같은 내용으로 적는다 | 문서 4곳 대조 표 | ☐ |

> 체험 미니앱(채팅 탭의 「하루 한 점 · 인터랙션 체험」)은 확정된 카드 뽑기 흐름(겹침 → 선택/스와이프 → 뒤집기 → 내 서랍 저장)만 맞춘 **시제품**입니다. 폰트·여백·햅틱은 재현하지 않으며, Mac Xcode 실기 검증을 대체하지 않습니다.

---

## 6. App Store 출시 전 체크리스트

- [x] **AppIcon**: `Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png` (1024×1024, 알파 없는 RGB) + `ASSETCATALOG_COMPILER_APPICON_NAME: AppIcon`
- [x] **개인정보 매니페스트**: `PrivacyInfo.xcprivacy` 를 앱·위젯 두 타깃에 (수집 없음·UserDefaults CA92.1)
- [x] **개인정보 처리방침**: `docs/privacy.html` — GitHub Pages 주소 `https://yunsumin94.github.io/daily-art-data/privacy.html` 를 App Store Connect 에 등록. 저장소의 `PRIVACY.md` 는 같은 내용의 마크다운 원본
- [x] **지원 URL**: `docs/index.html` — `https://yunsumin94.github.io/daily-art-data/` (GitHub 이슈 + 공개 이메일)
- [x] **GitHub Pages 켜기**: Settings > Pages 의 Source `main` / `/docs`. 토큰 권한으로 자동 활성화가 안 되면 한 번만 직접 켜면 됨 (2026-12-31 기준 활성 · 라이브 200 확인)
- [x] **필수 URL 200 확인**: 지원·개인정보 처리방침 두 주소가 HTTP 200 으로 열리고, 모바일에서 읽힌다 (2026-12-31 라이브 `/`·`/privacy.html` 200 확인)
- [x] **등록용 메타데이터**: `APP_STORE.md` (이름·부제·홍보 문구·설명·키워드·연령 등급·심사 메모)
- [ ] **Xcode 26 (iOS 26 SDK) 아카이브**: 2026-04-28 부터 App Store 업로드는 Xcode 26 이상·iOS 26 SDK 빌드가 필수. 배포 타깃은 iOS 17 그대로 둬도 됨
- [ ] **연령 등급**: **미정** — App Store Connect **현행 연령 등급 설문** 응답 결과로 정한다. 시즌 1·2 에 예술 누드·반누드·폭력 소재 작품이 있어 「민감 작품 목록」과 「연령 등급 설문 검토 상태」를 `APP_STORE.md` §9 에 정리했다(2026-12-28). 예술 누드가 곧바로 13+라는 단정은 하지 않는다
- [ ] **스크린샷**: `APP_STORE.md` §7 — 6.9형(1320×2868) 6장(홈 화면+위젯 봉투 · 오늘의 카드 · 액자/명판/1분 스토리 · 지난 전시실 · 내 서랍 · 홈 화면+위젯 열린 프리뷰) + 6.5형 보조
- [ ] **부제**: `매일 아침, 한 점짜리 작은 전시실`
- [ ] **심사 메모**: 07:30 알림은 선택(권한), 계정 없음, 원격 JSON·일부 이미지는 공개 GitHub 저장소, 작품은 PD · CC0 · CC BY 4.0 · 공공누리 제1유형
- [ ] **데이터 갱신 실패 UX**: 네트워크를 끄고 실행해 `최신 작품을 불러오지 못해…` 한 줄 + 번들 작품 표시 확인
- [ ] **App Group 서명**: 두 타깃 모두 동일 App Group. 서명이 어긋나면 위젯이 캐시를 못 읽고 번들 데이터로만 동작
- [ ] **시즌 3 갱신(데이터 만료 2027-01-31 전)**: 지금 데이터는 2027-01-31(시즌 2 마지막 날, NO. 60)까지 60점으로 끝납니다. 그 뒤 `2027-02-01 00:00 KST`부터는 앱·위젯이 `오늘 작품 준비 중` + 1/31 작품, 알림 0건이 됩니다. 만료 전에 시즌 3 을 이어 붙이고(교체 금지 · 28일이면 NO. 61~88 `2027-02-28`까지, 30일이면 NO. 61~90 `2027-03-02`까지 — 길이 선택은 `docs/CURATION_GUIDE.md` §3.4) 재서명하며, `validate_project.py` 의 `DATA_COVERAGE_END` 와 문서 만료일을 새 마지막 날로 갱신합니다 — 절차 `docs/CURATION_GUIDE.md` §3.4 · `docs/POLICIES_AND_SECURITY.md` §3.5
- [ ] **시즌 2**: 2027-01-02~01-31 30점 이어붙이기(기존 30점 보존 = 총 60점, `NO. 31~60`). 12/27 배분 확정 → 12/28 라인업 확정·권리 확인표(`docs/SEASON2_LINEUP.md`)·공유마당 5점 1,600px 파생본 커밋 → 12/29 스토리 → 12/30 60점 주입·재서명·PR → 12/31 머지 → 1/2 개막
- [ ] **알림 권한 거부 상태**에서도 앱이 정상 동작하는지

---

## 7. 알려진 제약 / 다음 단계

- AppleMyungjo·SnellRoundhand 는 iOS 기본 글꼴이라 번들하지 않았습니다. 없으면 시스템 세리프로 자동 폴백합니다.
- 위젯 미리보기(`#Preview`)는 넣지 않았습니다. Xcode 캔버스에서 보려면 `DailyMasterpieceWidget.swift` 아래에 `#Preview(as:)` 를 추가하세요.
- `project.yml` 은 XcodeGen 2.38+ 기준입니다. `xcodegen --version` 확인.
- 아이콘 생성기(`tools/make_appicon.py`)는 Pillow·numpy 가 필요합니다. 생성 결과 PNG 만 커밋하면 되고, `.icon-preview/` 는 `.gitignore` 로 제외했습니다.
- Linux에서는 타입 체크를 할 수 없어 문법 파싱(tree-sitter)과 정적 검사까지만 수행했습니다. Mac 첫 빌드에서 나오는 경고(주로 Swift 6 동시성)는 `SWIFT_STRICT_CONCURRENCY: minimal` 로 억제해 두었습니다.
- 색조 모드 위젯과 **열린 상태 미니멀 프리뷰**는 **실기·시뮬레이터에서만** 눈으로 확인할 수 있습니다(Linux 빌드 불가). 정적 검증은 분기 구조와 1안 요소 보존, 열린 프리뷰 요소(`HoyOpenedCard`·`truncationMode(.tail)`·`openedPreviewKind`·프리뷰 저장소)의 존재를 함께 검사합니다.
- 위젯 열린 프리뷰는 앱이 저장하는 App Group 파일에서만 읽습니다(위젯 네트워크 0회 유지). 그래서 **앱을 한 번 열어 카드를 뽑아야**(또는 이미 뽑아 둔 날이면 앱을 열어 그림이 도착해야) 위젯에 나타나고, 그림을 아직 못 받았거나 파일이 비워지면 봉투로 돌아갑니다. 프리뷰는 `Library/Caches`(백업 제외·iOS 정리 가능)에 둡니다.
- 글꼴은 iOS 텍스트 크기 설정(Dynamic Type)을 따릅니다(12/17). 다만 카드 앞면·뒷면·한 장 뽑기 무대는 폭·높이가 고정된 인쇄물이라 그 안에서만 `.xxxLarge` 로 상한을 두고, 1안 위젯 Canvas 는 폭에 맞춰 글자 크기를 정하는 그림 사양이라 `.large` 로 고정했습니다. 큰 글자에서의 실제 모습은 시뮬레이터(설정 › 접근성 › 더 큰 텍스트)에서 확인해야 합니다.
- 위젯 안내는 기기 상태에 따라 다르게 보입니다 — **안내를 보려면 홈 화면에 하루 한 점 위젯이 없는 상태**에서 새로 설치해 첫 카드를 뽑아야 하고, 한 번 닫으면 앱을 지우기 전까지 다시 뜨지 않습니다(`dailyart.widgetGuideShown`).
- 다음 이터레이션: ① 시즌 2 데이터·원격 파이프라인 ② 낭독(화면 내 TTS) ③ 위젯 탭 → 오늘의 카드 딥링크 세분화(`dailyart://day/...?draw=1`) ④ iPad/가로 화면.
