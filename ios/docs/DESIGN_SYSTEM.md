# 하루 한 점 — 디자인 시스템

앱·위젯이 공유하는 시각 언어의 실제 값입니다. 모든 색은 `Shared/DailyArtTheme.swift` 의 `Palette`,
글꼴은 `Typography`, 모양은 `TornTapeShape`·`FrameMark`·`CardBackView`·`HoyPainter` 에서 가져왔고,
컴포넌트별 예외 색은 해당 뷰 안의 리터럴 값을 그대로 적었습니다.

---

## 1. 원칙

1. **라이트 고정.** 앱의 세 화면(`ContentView`, `CardDrawSheet`, `InfoSheetView`)은 모두
   `.preferredColorScheme(.light)` 입니다. 다크 모드는 지원하지 않고, 어두운 액자·라이트박스만 의도적으로 어둡습니다.
2. **뮤지엄 페이퍼.** 바탕은 종이, 작품은 액자, 정보는 명판. 순수 흰색이나 시스템 회색 배경을 쓰지 않습니다.
3. **폰트를 번들하지 않는다.** iOS 기본 글꼴(AppleMyungjo, Georgia, SnellRoundhand, 시스템 산세리프)만 쓰고,
   없으면 세리프/이탤릭으로 자동 폴백합니다. 용량·라이선스 부담 0.
4. **손으로 만든 느낌은 결정적(deterministic)으로.** 종이 얼룩·섬유·손그림 선은 `PaperRandom(seed:)` 로
   같은 날 같은 그림이 나오도록 고정합니다.
5. **위젯은 봉투 — 뽑은 뒤에만 작품을 보여 준다.** 오늘의 카드를 뽑기 전에는 위젯에 작품 이미지·제목·작가명을
   넣지 않습니다. “한 점이 도착했다”만 알리고, 내용은 앱에서 카드를 뽑아 확인합니다.
   한 번 뽑은 뒤(`drawnDay == dayKey`)에는 그날 하루 동안 작품을 최소한으로만 보여 줍니다 —
   그림은 자르지 않고 비율대로 맞추고(`scaledToFit`) + 아래에 작게 제목만(미니멀), 문학은 발췌 1~2줄 + 아래에 작게 제목만 (2026-12-26 사용자 선택 → 2차: 잘림 제거).

---

## 2. 팔레트

### 2.1 앱 (종이·잉크)

| 이름 | Hex | 쓰임 |
| --- | --- | --- |
| `ink` | `#1C1B18` | 제목·본문 강조 |
| `inkSoft` | `#4E4A42` | 보조 본문, 태그라인 |
| `inkMuted` | `#7E7869` | 캡션, 안내 |
| `bronze` | `#8C734B` | 구분선·장식, 별 아이콘 |
| `bronzeDeep` | `#6E5A3B` | 링크, 영문 섹션 라벨 |
| `paper` | `#EEEAE2` | 카드 앞면 이미지 바탕 |
| `paperLight` | `#FBF8F1` | 명판·카드·시트 바탕 |
| `wall` | `#E7E2D8` | 벽 톤 — 정의만 되어 있고 현재 뷰에서는 쓰지 않음 |
| `rule` | `#1C1B18` @ 16% | 1px 구분선 |
| `metaGray` | `#6F695C` | 명판 메타, 장르 캡스 |
| `footnoteGray` | `#8A8375` | 각주, `NO.` |

화면 바탕은 단색이 아니라 방사형 그라데이션입니다(`PaperBackground`):
`#F5F2EA → #EDE8DE → #E2DDD2`, 중심 `(0.5, -0.12)`, `endRadius 780`.

### 2.2 위젯 1안 (2026-12-06 확정)

| 이름 | Hex | 쓰임 |
| --- | --- | --- |
| `hoyCream` | `#E4DBCD` | 바탕(크림) |
| `hoyBlue` | `#A2B4C3` | 세로 스트라이프(더스티 블루) |
| `hoyCard` | `#F6F0E7` | 코튼지 카드 |
| `hoyCardRule` | `#7A6456` | 카드 테두리·미니 액자 |
| `hoyTape` | `#74313B` | 버건디 마스킹 테이프 |
| `hoyTapeFold` | `#3A1218` | 테이프 접힘·그림자 |
| `hoyInk` | `#5E2B31` | 위젯 본문 글자 |
| `hoyInkSoft` | `#6E2D37` | 위젯 라벨 |
| `hoyMark` | `#8A5A60` | `haru han jeom` 필기 |

`hoyTape` 는 앱에서도 내 서랍 활성 색·카드 테이프·주 버튼 바탕으로 재사용합니다.

### 2.3 컴포넌트 전용 색 (리터럴)

| 위치 | 값 | 쓰임 |
| --- | --- | --- |
| 액자 테두리 | `#463C2E → #332A1E → #403628` 대각 그라데이션 | 다크 월넛 |
| 액자 안쪽 | `#221C13` | 매트 뒤 그림자 판 |
| 액자 베벨 | `#C4A46C` @ 50% | 골드 1px |
| 매트보드 | `#FBF8F1 → #F3EEE3` 세로 | 매트 |
| 액자 그림자 | `#1C1B18` @ 28%, radius 22, y 16 | |
| 문학 페이지 본문 | `#241F19` | 시·옮김 |
| 옮긴이 | `#7A6444` | |
| 작품 정보 값 | `#3F3B33` | 도록·마스트헤드 날짜 |
| 1분 스토리 본문 | `#2C2822` | |
| 내 서랍 활성 바탕 | `#FAF2E8` | |
| 카드 뒷면 | `#F6F0E7 → #EFE6D6` 대각 | 코튼지 |
| 카드 그림자 | `#2A1D16` @ 22%, radius 22, y 16 | |
| 테이프 그림자 | `#2A1216` @ 18~25% | |
| 미니 액자 안 | `#F8EEDC → #EBD8B8`, 지면 `#E7D5B4` | 해·수평선 도안 |
| 라이트박스 | `#000000` @ 97% | 바탕 |
| 라이트박스 컨트롤 | `#1C1B18` @ 82%, 글자 `#F2EDE2` | 캡슐 바 |

---

## 3. 타이포그래피

`Typography` 는 네 갈래만 제공합니다. 크기는 뷰마다 고정값(px 상당 pt)이고 Dynamic Type 스케일링은 하지 않습니다.

| 함수 | 서체 | 폴백 |
| --- | --- | --- |
| `serif(size)` | AppleMyungjo | 시스템 세리프(`design: .serif`) |
| `serifLatin(size)` | Georgia | 시스템 세리프 |
| `script(size)` | SnellRoundhand-Bold → SnellRoundhand | Georgia-Italic → 시스템 세리프 이탤릭 |
| `sans(size, weight:)` | 시스템 (Apple SD Gothic Neo) | — |

### 3.1 앱 계층

| 요소 | 서체 | 크기 / 자간 |
| --- | --- | --- |
| `하루 한 점` (마스트헤드) | Myungjo | 15 / 3.9 |
| `DAILY MASTERPIECE` | Myungjo | 7.5 / 1.6 |
| 태그라인 | Myungjo | 11.5, 줄간 4 |
| 장르 캡스 · 날짜 | sans / Myungjo | 9 / 1.3 · 10.5 / 0.6 |
| 1분 스토리 헤드라인 | Myungjo | 27 |
| 1분 스토리 본문 | Myungjo | 15.5, 줄간 13 |
| `글 · 저자` | Myungjo | 9.5 / 1.0 |
| 섹션 라벨(영) · (한) | Myungjo / sans | 9.5 / 1.7 · 9 / 1.1 |
| 명판 제목 · 작가 · 메타 | Myungjo · Myungjo · sans | 15.5 · 11.5 · 9.5 |
| 문학 본문 | Myungjo | 16, 줄간 18 |
| 버튼·링크 | sans / Myungjo | 10.5 / 0.5 |
| 푸터 안내 · `NO. n — m` | Myungjo | 11 / 0.9 · 8.5 / 1.8 |
| 지난 전시실 행(날짜·장르·제목) | sans · sans · Myungjo | 9.5 · 9 · 13 |

### 3.2 위젯 계층 (`HoySpec`)

| 요소 | 서체 | Small | Medium | Large |
| --- | --- | --- | --- | --- |
| `A new piece has arrived` | script | 11 | 16 | 20 |
| 본문 2줄 | Myungjo | 12 (줄간 17) | 16 (23) | 21 (30) |
| `NO. 07 · DEC 09` | sans | 5.5 | 6 | 7 |
| `haru han jeom` | script | 7 | 9 | 14 |

색조 모드(`HoyTintSpec`)는 크기만 다릅니다: script 9/12/17, 본문 13/15/21, 라벨 6/7/8.

**VoiceOver (2026-12-18)** — 1안은 글자까지 Canvas 로 그려 접근성 요소가 없습니다. `HoyWidgetCard`·
`HoyTintedCard`·`HoyOpenedCard` 가 `.accessibilityElement(children: .ignore)` + 라벨 +
`.accessibilityHint("탭하면 오늘의 작품을 엽니다") 로 한 요소만 읽힙니다. 봉투는 `WidgetAccessibility.label`
(제목·작가 없이 도착 안내·번호·날짜), 열린 상태는 `WidgetAccessibility.openedLabel`
(`하루 한 점. 회화 「별이 빛나는 밤」.` — 제목·장르만).

---

## 4. 핵심 컴포넌트

### 4.1 액자 · 매트 · 명판

```
┌─ 다크 월넛 테 (#463C2E→#332A1E→#403628), 안쪽 #221C13, 골드 베벨 1px, 바깥 흰선 6%
│  ┌─ 매트보드 (#FBF8F1→#F3EEE3) padding 20/20/22/20
│  │  ┌─ 작품 이미지 (scaledToFit, 탭 → 라이트박스)
│  └─ 매트 안쪽 헤어라인 1px (#1C1B18 @16%)
└─ 그림자 radius 22, y 16
    ┌─ 명판 (paperLight, 1px rule, radius 10, y 10, maxWidth 320)
    │  제목 / 작가 / 날짜·재료 / 크기 / 소장처
```

- 매트 최소 높이 240 pt.
- 명판의 메타 줄은 `placardMetaRows` 가 만듭니다: `date_display · media` → `dimensions` → `museum`
  (문학은 소장처 생략). 빈 값은 줄 자체를 만들지 않습니다.
- 문학 작품은 액자 대신 `LiteraturePageView` — 안쪽 여백 50/32/44/32, 이중 헤어라인(9 pt 인셋).
  옮김이 있는 작품은 `원문 | 한국어 옮김` 세그먼트로 한 벌씩 펼치고(기본 원문, 옮김 없는 3점은 선택지 숨김),
  본문은 `.textSelection(.enabled)` 로 복사할 수 있습니다. 명판 아래 `공유`(`ShareLink`)가
  `ArtworkShareText` 의 글을 그대로 내보냅니다.
- 비문학 액자(`FramedPlateView`)도 명판(`PlacardView`) 바로 아래에 같은 `ArtworkShareRow`(`공유`, 같은 16 pt 위 여백·
  `paperLight` 바탕·`bronze` 0.32 테두리·접근성 라벨 `이 작품의 글과 출처 공유`)를 둡니다(12/19).
- 지난 전시실 ‘전체’ 목록은 30점씩 펼치고, 남은 작품이 있을 때만 하단에 `이전 N점 더 보기`(bronzeDeep 밑줄 링크)와
  `30 / 45점`(footnoteGray 캡션)을 보여 줍니다. 다 펼치면 사라집니다(12/19).

### 4.2 찢긴 테이프 — `TornTapeShape`

- 앱: `teeth = 7`, `tooth = min(1.6, height × 0.12)`. 위·아래 변을 살짝 어긋나게(±0.3~0.5 pt) 그어
  손으로 뜯은 느낌을 냅니다.
- 위젯: 같은 형태를 `HoyPainter.drawTape` 가 점 목록으로 그립니다(`teeth = 8`, `tooth = min(1.6, h × 0.1)`),
  그림자(0.8, 2.2 오프셋), 접힘면(폭 46% 지점, 기울기 `h × 0.16`), 광택·결 선을 덧그립니다.
- 카드 뒷면의 테이프는 76×17 pt, −2° 회전, 위로 8 pt 걸쳐 붙습니다.

### 4.3 카드 스택

| 요소 | 값 |
| --- | --- |
| 뒤 카드 2장 | −3.2° / +2.4°, x −9 / +8, y +10 / +5, scale 0.95 / 0.976, opacity 0.6 / 0.82 |
| 맨 위 카드 | 크림 코튼지, 상단 `장르 · 날짜` 캡스, 하단 도착 문구 + `탭하거나 좌우로 밀어 한 장 뽑기` |
| 뒷면 공통 | 상단 `haru han jeom`(script) · 캡션(`오늘의 카드` / `지난 전시실`) · 액자 도안 · 짧은 괘선 |
| 미니 액자 `FrameMark` | 해(버건디 원, 폭 42%) + 수평선 + 골드 헤어라인, 앱 아이콘과 같은 도안 |
| 앞면 `CardFaceView` | 장르·날짜 / 이미지 또는 문학 발췌(7줄) / 제목(2줄)·작가·`NO.` / 내 서랍 |
| 뽑기 입구 `CardDrawEntry` | 3장 겹친 카드 글리프(회전 −0/−5/−10°), 버건디 테이프 조각 |

### 4.4 정보 시트

`InfoSection`(영문 라벨 + 한글 라벨 + 1px rule + 리드 문단) 과 `InfoPoint`(대시 + 라벨 + 본문)의 반복입니다.
섹션 순서: 작품의 권리 → 출처·라이선스 확인 → 오류·권리 문의 → 알림 → 콜로폰(지원·개인정보 링크, 버전).
시트는 `.presentationDetents([.large, .medium])`, 드래그 인디케이터 표시.

### 4.5 알림 제안 카드

`NOTIFICATION / 알림` 머리말 + 1px rule, 15 pt 세리프 머리말, 11.5 pt 설명, 버건디(`hoyTape`) 채움 버튼,
`나중에` 밑줄 링크. paperLight 바탕 · 1px rule · 그림자(radius 12, y 8). 12/13 합의 ① ⓑ 의 모습입니다.

---

## 5. 모션 · 햅틱 · 제스처

| 동작 | 값 |
| --- | --- |
| 카드 뽑기 | 밀림 0.16 s → 이탈 0.3 s(easeIn) → 0.26 s 뒤 스프링 `response 0.62, damping 0.84` |
| 드래그 임계 | 64 pt(오늘 카드) / 70 pt(시트) — 미만이면 `response 0.4, damping 0.7` 로 복귀 |
| 햅틱 | 뽑기 `.soft`, 다시 뽑기 `.light` |
| 동작 줄이기 | 애니메이션 없이 즉시 작품 표시 (햅틱 유지) |
| 라이트박스 | 핀치 1~5배, 더블탭 2.4배(스프링 `0.35/0.8`), 확대 중에만 이동, 가로 보기 90° |
| 라우트 전환 | `easeInOut 0.28` 스크롤 |
| 알림 제안 등장 | `easeOut 0.32`, 사라짐 `0.28~0.35` |
| 로딩 문구 | `easeInOut 2.4` 반복(숨 쉬는 투명도 0.45↔0.85) |

---

## 6. 위젯 1안 오리지널 사양 (WidgetKit)

### 6.1 캔버스 좌표 (기준 크기, 실폭에 맞춰 비례 스케일)

`HoyWidgetCard` 는 `scale = proxy.size.width / spec.width` 로 전체를 확대·축소합니다.

| 항목 | Small (155×155) | Medium (329×155) | Large (329×345) |
| --- | --- | --- | --- |
| 카드 사각형 | (16, 20, 123, 115) | (35, 22, 259, 113) | (52, 65, 225, 226) |
| 스트라이프 주기 | 12 | 14 | 16.5 |
| 테이프 폭×높이 / y | 62×16 / 9 | 84×20 / 13 | 98×25 / 55 |
| 손그림 장식 | 찻잔·서명만 | 소용돌이·별·찻잔·서명 | 전부(액자·물결 포함) |
| 선 굵기(`inkWidth`) | 0.75 | 0.95 | 1.15 |
| 스크립트 y / 본문 y / 줄간 | 27 / 46 / 17 | 28 / 54 / 23 | 112 / 157 / 30 |
| 구분선 y / 반폭 | 86 / 26 | 103 / 34 | 226 / 42 |
| `NO.` y | 91 | 109 | 233 |
| 찻잔 중심·폭 | (117, 114) 14 | (254, 123) 20 | (244, 262) 29 |

스트라이프는 주기의 46%를 채우고 세로로 반복, 경계에 `#55677A` @16% 0.5 pt 선, 2 pt 간격으로
흰색 5% 위사(weft)를 그립니다.

### 6.2 그리기 순서 (`HoyPainter.draw`)

1. `drawFabric` — 크림 바탕 + 더스티 블루 세로 스트라이프 + 경계·위사
2. `drawCard` — 3겹 그림자(0.04/0.07/0.10) → 코튼지 채움 → 얼룩 10개(seed 11, 3%) → 섬유 `min(max(면적/900,12),400)`개(seed 23, 10%) → 1px 테
3. `drawInkArt` — 소용돌이·액자·별·물결·찻잔을 `sketch` 로 2회 긋기(지터는 pass 마다 1.6배, 두 번째는 50% 투명도)
4. `drawText` — 스크립트(중앙) → 본문 2줄(중앙) → 물결 구분선(`sin(t·6.2)` × 0.7) → `NO.` → `haru han jeom`(좌측 정렬)
5. `drawTape` — 그림자 → 테이프 → 접힘면 → 광택·결·가장자리 선

`PaperRandom` 은 `mulberry32` 계열로 seed 를 고정해, 같은 날 같은 크기에서는 픽셀이 매번 같은 결과를 냅니다.

### 6.3 네트워크 0회 동기 렌더

- `TimelineProvider` 는 `ArtworkStore.loadDataset()` 만 호출합니다(캐시 → 번들). 네트워크·이미지 로더를 쓰지 않습니다.
- 엔트리는 3개(오늘·+1·+2), 갱신 `.after(다음 날 00:01 KST)`.
- 카드 배경은 `containerBackground(for: .widget)` 로 `hoyCream` 을 지정하고 `contentMarginsDisabled()` 로
  여백을 캔버스 안에서 직접 잡습니다.
- 탭 → `dailyart://day/{dayKey}`.

### 6.4 iOS 18 색조 모드 (`HoyAdaptiveWidget`)

| 렌더링 모드 | 구성 | 배경 |
| --- | --- | --- |
| `.fullColor` (기본) | `HoyFullColorCard` — 봉투면 `HoyWidgetCard` 1안 오리지널 그대로(색·Canvas·테이프·글꼴 불변), 열렸으면 `HoyOpenedCard` 미니멀 프리뷰 | 봉투 `hoyCream` · 열린 프리뷰(그림·문학) `hoyCard` |
| `.accented` (색조) | `HoyTintedCard` — Canvas 없이 글자·얇은 선 심볼만 | `Color.clear` |

`HoyTintedCard` 규칙:

- 배경·테이프·종이 질감을 그리지 않습니다. 불투명 덩어리로 뭉개지지 않게 하기 위해서입니다.
- 색을 입혀야 하는 요소(`haru han jeom`, 구분선, 찻잔)는 `.widgetAccentable()`, 나머지는 `.primary`/`.secondary`.
- 봉투는 본문 최대 2줄, `lineLimit(1)`·`minimumScaleFactor(0.6)`. **열린 상태**는 도착 문구 대신 작품 제목만 Canvas 없이
  `lineLimit(2)` + `.truncationMode(.tail)` 로 깔끔하게 보여 줍니다(글자를 억지로 줄이지 않음).
- Small 은 구분선·찻잔을 생략합니다.
- iOS 26 의 `.vibrant` 등 앞으로의 모드는 `default` 로 같은 단순 구성에 들어갑니다.
- iOS 17 에서는 `if #available(iOS 18.0, *)` 로 `HoyFullColorCard` 쪽 코드만 남습니다.

### 6.5 열린 상태 미니멀 프리뷰 (`HoyOpenedCard` — 2026-12-26)

오늘의 카드를 한 번 뽑으면(`drawnDay == dayKey`, `WidgetPreviewStore.isOpened`) 봉투를 걷어 내고 오늘 작품만
최소한으로 보여 줍니다. 스트라이프·마스킹 테이프·코튼지 테두리·손그림·NO./날짜는 모두 없습니다.

| 항목 | Small | Medium | Large |
| --- | --- | --- | --- |
| 제목 크기 (`Typography.serif`) | 12.5 | 14 | 18 |
| 발췌 크기 / 줄 간격 (`literature`) | 11.5 / 4 | 14 / 5 | 16 / 8 |
| 발췌 `lineLimit` | 3 | 3 | 5 |
| 좌우 여백 / 아래 여백 / 위 여백 | 12 / 12 / 14 | 20 / 14 / 18 | 26 / 24 / 28 |
| 발췌–제목 간격 (`quoteTitleSpacing`) | 5 | 8 | 12 |
| 그림 둘레 여백 (`artworkInset`) | 8 | 12 | 14 |
| 그림–제목 간격 (`artworkTitleSpacing`) | 4 | 7 | 10 |

- **회화·사진·조각 (`artwork`)** — App Group `Library/Caches/dailyart/widget_previews/{day}.jpg`(앱이 이미 받은 그림을
  긴 변 900px 이하·JPEG 0.82·300KB 이하로 줄여 저장)을 **`scaledToFit`** 으로 자르지 않고 비율 그대로 위젯 안에
  맞춥니다 — 가로로 긴 작품은 가로 너비가, 세로로 긴 작품은 세로 높이가 fit 되고 남는 자리는 코튼지 바탕입니다.
  그림은 코튼지 한 장(`Palette.hoyCard`, 위젯 컨테이너 배경도 `hoyCard`) 안에 작은 여백(`artworkInset`)만 두고
  들어가며, 제목은 사진 위가 아니라 그림 아래 코튼지 위에 `Palette.hoyInkSoft` 세리프 · `lineLimit(1)` ·
  `.truncationMode(.tail)` 로만 둡니다. 어두운 그라데이션·사진 위 흰 글씨·`clipped` 는 없습니다
  (2026-12-26 「보름달」 입체사진 좌우 잘림 제보 → 2차 수정).
- **문학 (`literature`)** — 코튼지 한 장(`Palette.hoyCard`) 위에 `WidgetExcerpt.snippet` 으로 꺼낸 `text_excerpt` 앞 1~2줄을
  가운데 두고(세리프 · `Palette.hoyInk` · 가운데 정렬), 맨 아래에 작게 제목만(`Palette.hoyInkSoft`).
  발췌가 길면 `lineLimit` + `.truncationMode(.tail)` 로 … 말줄임 — 글자를 줄이지 않아 시의 호흡이 유지됩니다.
- **봉투 폴백** — 아직 안 뽑음 · 준비 중 · 그림이 아직 캐시되지 않음 · 문학 발췌가 비어 있음 중 하나라도 해당하면
  `openedPreviewKind` 가 `.sealed` → 봉투(`HoyWidgetCard`)를 그대로 그립니다(빈 화면·깨진 이미지 없음).
- **자정 리셋** — `drawnDay` 는 날짜 키 하나라 다음 날 KST 00:00 이 지나면 새 `dayKey` 와 어긋나 저절로 봉투로 돌아갑니다.
- 프리뷰 JPEG 은 흰 바탕(`opaque`) 위에 그려 투명 영역이 검게 나오지 않게 하고, 긴 변이 900px 보다 작은 그림은
  확대하지 않습니다. 새 날짜를 저장할 때 지난 날짜 `.jpg` 는 지웁니다(하루치만 유지).

정적 검증은 이 분기(환경값·`case .fullColor`·`HoyTintedCard`·`.widgetAccentable()`·`Color.clear`)와
1안 요소(`drawFabric`·`drawCard`·`drawTape`·`sketch`)의 존재를 함께 검사합니다. 색조 대응이 기본 모드를
건드리지 않았는지 확인하는 장치입니다.

---

## 7. 접근성

### 7.1 Dynamic Type (12/17 데일리 디벨롭 · 접근성 ②)

- `Typography` 의 네 함수가 모두 Dynamic Type 을 따릅니다. 이름 있는 글꼴(AppleMyungjo·Georgia·
  SnellRoundhand)은 `Font.custom(_, size:, relativeTo:)`, 시스템 글꼴(산세리프·글꼴 폴백)은
  `UIFontMetrics` 로 지급 글자 크기에 맞춘 값을 씁니다. 기본 `relativeTo` 는 `.body` 라
  **기본 글자 크기에서는 이전과 같은 크기**이고, 설정을 키울 때만 함께 커집니다.
- 읽는 화면은 접근성 크기까지 그대로 커집니다 — 1분 스토리·사실·작품 정보·출처(`ContentView` 를 감싸는
  `ScrollView`)·정보 시트(`ScrollView`).
- 넘춤 방지 장치:
  - 마스트헤드의 장르 캡스·날짜는 `ViewThatFits` — 한 줄에 안 들어가면 두 줄로 내려앉고,
    `.lineLimit(1)` 로 잘리지 않습니다. 섹션 헤더의 한국어 라벨도 줄바꿈을 합니다.
  - 작품 정보 표의 라벨 열(84pt)·지난 전시실 날짜/장르 열(74/40pt)은 `@ScaledMetric` 로 함께 넓어집니다.
  - 카드 앞면·뒷면·한 장 뽑기 시트는 폭·높이가 고정된 인쇄물/무대 레이아웃이라, 그 안에서만
    `.dynamicTypeSize(...DynamicTypeSize.xxxLarge)` 상한과 `lineLimit`·`minimumScaleFactor` 로 넘침을 막습니다.
    카드 밖 화면(스토리·정보 시트)은 상한 없이 그대로 커집니다.
- 위젯(Canvas)은 1안 오리지널 사양이라 그림 텍스트에 Dynamic Type 을 적용하지 않습니다. 위젯 글자는 위젯 폭에
  맞춰 스케일되는 별개 사양입니다(§6).

### 7.2 그 밖의 접근성

- 카드 스택: “겹친 카드 N장. 오늘의 카드” 라벨, `.isButton`, `accessibilityAction { draw() }`.
- 내 서랍 버튼: 상태에 따라 “내 서랍에 담기 / 내 서랍에서 빼기”.
- 라이트박스: `.isModal`, 가로 보기·원래 크기·닫기 버튼에 텍스트 라벨, 이미지에는 작품 제목 `accessibilityLabel`·`.isImage`(12/20).
- 정보 시트·한 장 뽑기 닫기 버튼에 “정보 · 출처 원칙 닫기”, “한 장 뽑기 닫기” 라벨.
- 위젯 안내(`WidgetGuidePrompt`): “위젯 추가하는 방법 보기” · “위젯 안내 접기” 라벨, 장식 기호는 `.accessibilityHidden(true)`.
- **동작 줄이기(`accessibilityReduceMotion`)** — 오늘의 카드(`CardDeckReveal`)와 **한 장 뽑기 시트
  (`CardDrawSheet`)** 모두. 켜져 있으면 카드가 날거나 뒤집히지 않고 작품 앞면을 바로 보여 주며,
  드래그를 놓을 때 돌아오는 스프링·버튼 페이드도 생략합니다(12/17 데일리 디벨롭 · 접근성 ①).
  12/20 부터는 `CardDeckReveal` 드래그 복귀와 `PlateLoadingView` 의 숨 쉬는 호흡 반복도 따릅니다.
- 이미지가 없을 때도 스토리 본문은 읽을 수 있고, 실패 자리에는 “이미지를 불러오지 못했어요” 제목 아래
  이유 두 갈래(오프라인 / 그 외) 안내와 `다시 시도` 버튼(캡슐 테 테두리, `Palette.bronze` 45%)이 옵니다(12/20).
