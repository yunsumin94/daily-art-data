# 하루 한 점 — iOS 앱 + WidgetKit (Track B)

Scriptable 프로토타입(`DailyMasterpiece_v3.js`)을 **App Store 출시용 네이티브 앱**으로 옮기는 프로젝트입니다.
SwiftUI 앱 + 홈 화면 WidgetKit 위젯, App Group 데이터 공유, 07:30 KST 로컬 알림, 종이접기 리빌 인터랙션까지 들어 있습니다.

```
ios/
├── project.yml                      XcodeGen 정의 (앱 + 위젯, iOS 17.0, App Group)
├── Shared/                          앱·위젯 공용 (두 타깃 모두 컴파일)
│   ├── Models.swift                 daily-art.json schema 1.0 Codable 모델 + KST 날짜
│   ├── ArtworkStore.swift           App Group 캐시·내 서랍·열어본 날짜·번들 폴백·resolveEntry
│   ├── RemoteFetcher.swift          원격 JSON fetch + 스키마 검증 + 원자적 캐시 저장
│   ├── DailyArtTheme.swift          팔레트·글꼴·종이 난수·찢긴 테이프 모양
│   └── daily-art.json               번들 폴백 (시즌 1 30점, 148,927 bytes)
├── DailyMasterpieceApp/
│   ├── DailyMasterpieceApp.swift    @main · 딥링크(dailyart://) · 07:30 알림 예약
│   ├── DailyArtModel.swift          화면 상태(데이터·원격 실패·내 서랍·열어본 날짜)
│   ├── ContentView.swift            마스트헤드·액자·명판·에디토리얼·지난 전시실·라이트박스
│   ├── PaperRevealView.swift        종이접기 리빌(4면 플랩 rotation3DEffect + spring)
│   └── ArtworkImageView.swift       캐시 이미지·2차 폴백·확대 라이트박스
├── DailyMasterpieceWidget/
│   └── DailyMasterpieceWidget.swift TimelineProvider + 1안 오리지널 Canvas 위젯
├── tools/validate_project.py        Linux 정적 검증(괄호·타깃 경계·JSON·YAML·카피)
└── README.md
```

이 폴더는 [`yunsumin94/daily-art-data`](https://github.com/yunsumin94/daily-art-data) 저장소의 `ios/` 입니다.
루트의 `daily-art.json` 은 앱이 읽어 오는 데이터셋이고, `ios/Shared/daily-art.json` 은 네트워크가 없을 때 쓰는 같은 내용의 번들 폴백입니다.

---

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
- **위젯 추가**: 홈 화면 길게 누르기 → 좌상단 `+` → “하루 한 점” → Small / Medium / Large 선택

---

## 2. 구현된 기능

### 데이터

| 동작 | 구현 |
| --- | --- |
| 원격 JSON | 앱 실행·복귀 시 `https://raw.githubusercontent.com/yunsumin94/daily-art-data/main/daily-art.json` 1회 시도 (8초 타임아웃) |
| 검증 | `schema_version == 1.0`, 작품 배열, 날짜 형식·중복, id/title, story.body ≥ 20자, image.full/thumbnail |
| 캐시 | App Group 컨테이너 `daily-art.cache.json` — 임시 파일 → 검증 → 교체(원자적). 실패 시 기존 캐시 유지 |
| 폴백 | 캐시 → 번들 `daily-art.json` → 빈 데이터 |
| 위젯 | **네트워크 0회.** App Group 캐시(없으면 번들)만 동기로 읽음 |
| 실패 안내 | 원격이 실제로 실패(invalid/failed)했을 때만 마스트헤드 아래 `최신 작품을 불러오지 못해 저장된 내용을 보여드립니다.` |
| 날짜 | 기기 시간대와 무관하게 Asia/Seoul(KST) 기준 `resolveEntry` — 오늘 없으면 순환 위장 없이 `오늘 작품 준비 중` + 최근 작품 |

### 화면 (Scriptable v3 대응)

- **마스트헤드**: `하루 한 점` / `DAILY MASTERPIECE` / 태그라인 `매일 한 점. 회화도 사진도, 문학도.` / 장르 캡스 · 날짜
- **종이접기 리빌**: 처음 여는 날은 뮤지엄 팔레트 4면 플랩 봉투(크림·더스티 블루·버건디·먹색) + 라벨 카드. 탭하면 `rotation3DEffect` + `spring` 으로 플랩이 바깥으로 접혀 열리며 액자/문학 페이지가 드러남. 열어본 날은 바로 열리고, 우상단 **다시 접기**로 되접기 가능. `openedDays` 는 App Group UserDefaults
- **액자**: 다크 월넛 그라데이션 테 + 리프 + 매트보드, 탭하면 라이트박스(핀치 확대 5배·이동·가로 보기·원래 크기·닫기)
- **문학**: 액자 대신 시집 한 페이지(원문 · 옮김 · 저본), 고유의 여백과 세리프
- **명판**: 제목 · 작가 · 날짜/재료 · 크기 · 소장처
- **내 서랍**: 별 버튼으로 담기/빼기, 지난 전시실 `전체 / ★ 내 서랍` 탭
- **지난 전시실**: 최근 30점, `?day=` 없이 앱 내 즉시 이동, 앞뒤 날짜(`← 12·09` / `12·11 →`), 미래 날짜 제외
- **푸터**: `내일 00:00, 새 작품이 도착해요` / 시즌 마지막 날은 `시즌 1의 마지막 작품이에요 · 지난 전시실에서 다시 만나요`

### 위젯 (1안 오리지널 그대로)

- 크림 `#E4DBCD` 바탕 + 더스티 블루 `#A2B4C3` 세로 스트라이프 + 실밥/위사 결
- 코튼지 카드 `#F6F0E7`, 반투명 겹침 그림자, 종이 얼룩·섬유, 1px 테
- 버건디 `#74313B` 찢긴 테이프 + 접힘 + 그림자
- 손그림: 소용돌이 · 액자 · 반짝 별 · 물결 · 김이 오르는 찻잔 (2회 긋기 지터)
- 타이포: `A new piece has arrived`(SnellRoundhand) · `오늘의 그림 한 점이 / 도착했어요.`(AppleMyungjo) · `NO. 07  ·  DEC 09` · `haru han jeom`
- Small 155×155 / Medium 329×155 / Large 329×345 기준 비율을 위젯 실폭에 맞춰 스케일
- 갱신: 오늘 + 다음 이틀 엔트리, `.after(다음 날 00:01 KST)` — 자정에 새 작품으로 교체
- 탭 → `dailyart://day/YYYY-MM-DD`

### 알림

- 매일 **07:30 KST**, 제목 `오늘의 작품이 도착했어요`, 본문은 장르별 티저(작품명·작가명 없음)
- 앱 실행·복귀 때 남은 날짜를 일괄 예약(`dailyart-YYYY-MM-DD`), 계획 밖·지난 알림은 삭제
- iOS 대기 한도(약 64건)를 고려해 다른 앱 알림 수를 뺀 예산 안에서 최대 60건
- 알림 탭 → 그 날짜 작품으로 이동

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
```

검사 항목: Swift 10개 파일 괄호 균형(문자열 보간 인식 렉서) · import 위치 · 타깃 경계(공용/위젯이 앱 전용 타입·`UNUserNotificationCenter`·원격 fetch 를 쓰지 않는지) · `@main` 개수 · `daily-art.json` 스키마/중복 날짜 · `project.yml` YAML·App Group·URL Scheme · 확정 카피/팔레트 상수 · 위젯 구성요소 · 화면 구성요소.

Mac에서 추가로:

```bash
xcodebuild -project DailyMasterpiece.xcodeproj -scheme DailyMasterpiece \
  -destination 'platform=iOS Simulator,name=iPhone 15' build
```

---

## 4. App Store 출시 전 체크리스트

- [ ] **AppIcon**: 1024×1024 PNG 를 `Assets.xcassets/AppIcon.appiconset` 에 추가 (현재 카탈로그 없음 → 빌드는 되지만 출시 불가)
- [ ] **개인정보 처리방침 URL**: 수집 항목 없음(계정·광고·추적 없음) — 앱스토어 Connect 에 기재
- [ ] **연령 등급**: 전체 이용가(누드·폭력 작품 설명 주의, 「우골리노」 등)
- [ ] **스크린샷**: 6.7"·6.1" — 1번은 위젯 실기(홈 화면), 2번은 종이 봉투, 3번은 액자/명판
- [ ] **부제**: `매일 아침, 한 점짜리 작은 전시실`
- [ ] **심사 메모**: 07:30 알림은 선택(권한), 계정 없음, 원격 JSON은 공개 데이터셋(작품은 전부 PD/CC0)
- [ ] **데이터 갱신 실패 UX**: 네트워크를 끄고 실행해 `최신 작품을 불러오지 못해…` 한 줄 + 번들 작품 표시 확인
- [ ] **App Group 서명**: 두 타깃 모두 동일 App Group. 서명이 어긋나면 위젯이 캐시를 못 읽고 번들 데이터로만 동작
- [ ] **시즌 2**: 2027-01-02 이후 데이터. 12/26 큐레이션 → 12/28~31 주입 → 원격 JSON push
- [ ] **알림 권한 거부 상태**에서도 앱이 정상 동작하는지

---

## 5. 알려진 제약 / 다음 단계

- AppleMyungjo·SnellRoundhand 는 iOS 기본 글꼴이라 번들하지 않았습니다. 없으면 시스템 세리프로 자동 폴백합니다.
- 위젯 미리보기(`#Preview`)는 넣지 않았습니다. Xcode 캔버스에서 보려면 `DailyMasterpieceWidget.swift` 아래에 `#Preview(as:)` 를 추가하세요.
- `project.yml` 은 XcodeGen 2.38+ 기준입니다. `xcodegen --version` 확인.
- Linux에서는 타입 체크를 할 수 없어 문법 파싱(tree-sitter)과 정적 검사까지만 수행했습니다. Mac 첫 빌드에서 나오는 경고(주로 Swift 6 동시성)는 `SWIFT_STRICT_CONCURRENCY: minimal` 로 억제해 두었습니다.
- 다음 이터레이션: ① 시즌 2 데이터·원격 파이프라인 ② 낭독(화면 내 TTS) ③ 위젯 탭 → 종이 봉투 열기 딥링크 세분화(`dailyart://day/...?reveal=1`) ④ iPad/가로 화면.
