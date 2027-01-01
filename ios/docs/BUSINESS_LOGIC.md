# 하루 한 점 — 비즈니스 로직 명세

앱이 “무엇을 언제 보여 주는가”를 결정하는 규칙을 코드 기준으로 정리했습니다. 화면 문구·상수·상태 이름은
실제 소스와 같습니다. 관련 파일: `Shared/Models.swift`, `Shared/ArtworkStore.swift`,
`DailyMasterpieceApp/DailyArtModel.swift`, `ContentView.swift`, `CardDrawView.swift`,
`NotificationPermission.swift`, `NotificationPromptCard.swift`, `InfoSheetView.swift`,
`DailyMasterpieceApp.swift`.

---

## 1. 날짜 모델 — 언제나 KST

하루 한 점은 **기기 시간대와 무관하게 Asia/Seoul 기준**으로 “오늘”을 정합니다. 해외에서 앱을 열어도 같은
작품이 나옵니다.

| 요소 | 구현 |
| --- | --- |
| 시간대 | `KST.timeZone` = `Asia/Seoul` (실패 시 GMT+9, 그다음 시스템) |
| 달력 | 그레고리력, `locale = ko_KR` |
| 날짜 키 | `YYYY-MM-DD` (`KST.dayKey(from:)`) |
| 검증 | `KST.isValidDayKey` — 10자·숫자 4-2-2, 달력 왕복(2026-02-30 같은 값 거부) |
| 계산 | `KST.dayDiff(from:to:)` 일 단위 차이, `KST.nextMidnight(after:)` 다음 날 00:01 |
| 표기 | `shortDateLabel` “12.10 (수)”, `monthDayLabel` “12·10”, `fullDateLabel` “12월 9일 수요일” |

작품의 날짜는 각 항목의 `schedule.day` 입니다. 데이터셋 최상위 `timezone`(`Asia/Seoul`)과 항목별
`schedule.timezone` 은 기록용이며, 앱의 날짜 계산은 위의 고정 KST 달력만 씁니다.

**데이터 불변식**: `artworks[]` 는 **day 엄격 오름차순**이고 하루씩 이어져야 하며 `range` 가 첫·마지막 `day` 와 같아야 합니다. `resolveEntry` 의 “오늘 이전 마지막 작품”
계산과 화면의 `NO.` 번호가 배열 순서를 그대로 쓰기 때문입니다. 정적 검증(`validate_project.py`)과 앱의 원격 검증(`DatasetValidator.validate`)이 역순·빈 날·`range` 불일치를 모두 오류로 거부합니다(2026-12-25).

---

## 2. 오늘의 작품 해석 — `ArtworkStore.resolveEntry`

### 2.1 결과 상태

| `status` | 언제 | `entry` | `exact` | 화면 |
| --- | --- | --- | --- | --- |
| `today` | 오늘 날짜 항목이 있음 | 그 항목 | `true` | 정상 감상 화면 |
| `before` | 데이터의 첫 날이 오늘보다 미래 (전시 시작 전) | 첫 항목 | `false` | `오늘 작품 준비 중` + “전시가 곧 시작됩니다…” |
| `gap` | 오늘 항목은 없지만 데이터가 오늘 이후까지 이어짐 (중간 빈 날) | 오늘 이전 마지막 항목 | `false` | `오늘 작품 준비 중` + “새 작품이 도착하면…” |
| `after` | 데이터의 마지막 날이 오늘보다 과거 (시즌 종료) | 마지막 항목 | `false` | 위와 같음 (`after` 분기) |
| `past` | `dayKey` 로 과거 날짜를 열었을 때 | 그 항목 | `true` | 지난 작품 화면 (`isPast = true`) |

`shownDay` 는 **실제로 그려지는 작품의 날짜**입니다. `today`·`past` 는 요청한 날짜, `before`·`gap`·`after` 는
폴백으로 보여 주는 항목의 날짜입니다. 화면 번호 `NO.` 는 `index + 1`, 분모는 `artworks.count` 입니다.

### 2.2 순환 위장 금지

오늘 작품이 없을 때 **데이터를 순환시켜 마치 오늘의 작품인 것처럼 보여 주지 않습니다.** 대신
`status != .today` 이고 `isPast == false` 인 “준비 중” 상태로 두고, 가장 최근 작품을 함께 보여 주면서
안내 카드(`오늘 작품 준비 중`)를 띄웁니다. 사용자는 “오늘 것은 아직 안 왔다”를 알 수 있고, 화면이 비지도
않습니다.

### 2.3 특정 날짜 열기

`resolveEntry(in:dayKey:now:)` 는 그 날짜 항목이 **정확히 있을 때만** 값을 돌려줍니다.

- 오늘 → `status = .today`
- 과거 → `status = .past`, `isPast = true`
- 미래이거나 없는 날짜 → `nil` (호출부가 오늘 화면으로 폴백)

따라서 딥링크로 미래 날짜를 열려는 시도는 조용히 오늘로 떨어집니다.

---

## 3. 오늘의 카드 뽑기 (앱의 메인 인터랙션)

### 3.1 상태

카드 스택은 `CardDeckReveal` 이 그립니다. 상태는 두 개뿐입니다.

| 상태 | 조건 | 화면 |
| --- | --- | --- |
| 뽑기 전 | `isDrawn == false` | 액자 위에 카드 3장(뒤 2장 + 맨 위 크림 카드·버건디 테이프·해·수평선 미니 액자)이 겹쳐 있고 액자는 `opacity 0`·`hitTesting` 꺼짐 |
| 뽑은 뒤 | `isDrawn == true` | 카드가 날아가고 액자 또는 문학 페이지가 스프링으로 드러남 |

초기값은 `initiallyDrawn = isPast || model.hasDrawn(shownDay)` 입니다. 즉 **지난 작품 화면에서는 항상 뽑힌
상태로 시작**하고, 오늘 화면에서만 카드가 겹쳐 있습니다.

### 3.2 하루 1회 전이

- 뽑으면 `model.markDrawn(shownDay)` → `ArtworkStore.markDrawn` 이 App Group UserDefaults
  `dailyart.drawnDay` 에 **날짜 키 하나**를 저장합니다. 이어서 `WidgetPreviewSync.markOpened` 가 위젯의
  열린 상태를 성하게 합니다 — 이미 받아 둔 그림을 App Group `widget_previews/{day}.jpg` 로 줄여 저장하고
  `WidgetCenter.shared.reloadAllTimelines()` 로 타임라인을 새로 그립니다(2026-12-26). 그림이 아직 없으면
  `ArtworkImageView.onLoaded` → `WidgetPreviewSync.cacheIfOpened` 가 그림 도착 시간에 저장·새로 고침합니다.
  문학은 그림 없이 `text_excerpt` 앞 1~2줄(`WidgetExcerpt`)만으로 열린 상태를 그립니다.
- 판정은 `drawnDay == shownDay` (`hasDrawn`) 단순 비교입니다. 그래서
  - 같은 날 다시 열면 카드가 겹쳐 있지 않고 작품이 바로 보입니다.
  - 날짜가 바뀌면 비교가 어긋나 자동으로 다시 뽑을 수 있습니다(별도 초기화·만료 로직 없음).
- 저장 키가 하나라 오늘 뽑은 기록이 지난 날짜 기록을 덮어씁니다. 과거 날짜의 “뽑음” 상태는 보존되지 않으며
  필요하지도 않습니다(지난 작품은 항상 뽑힌 상태로 시작).

### 3.3 제스처와 타이밍

| 항목 | 값 |
| --- | --- |
| 트리거 | 맨 위 카드 탭, 또는 좌우 드래그 `abs(translation.width) > 64` |
| 드래그 틸트 | `translation.width / 24` 도 |
| 날아가는 거리 | 540 pt (`CardDrawSheet` 는 520 pt) |
| 순서 | 햅틱(`UIImpactFeedbackGenerator .soft`) → 0.16 s 밀림 → 0.3 s 이탈 → 0.26 s 뒤 스프링(`response 0.62, damping 0.84`)으로 액자 등장 + `onDraw()` |
| 동작 줄이기 | `@Environment(\.accessibilityReduceMotion)` 이 켜져 있으면 애니메이션 없이 즉시 `isDrawn = true`, `onDraw()` |
| 접근성 | 카드에 `accessibilityLabel`(“겹친 카드 N장. 오늘의 카드”)·`.isButton`·`accessibilityAction { draw() }` |

### 3.4 “준비 중” 상태의 카드

오늘 작품이 없을 때도 카드는 겹쳐 있고, 메시지가 `오늘의 작품을\n준비하고 있어요` 로 바뀝니다. 이때 뽑으면
`shownDay`(폴백으로 보여 주는, 보통 어제 작품의 날짜)가 `drawnDay` 로 기록됩니다. 결과적으로 그 폴백 작품은
그날 다시 카드로 가려지지 않고, 다음 날이 되면 새 카드가 다시 겹칩니다.

### 3.5 뽑은 뒤의 화면

- 액자(`FramedPlateView`): 다크 월넛 그라데이션 테 + 매트보드 + 작품 이미지. 탭하면 라이트박스.
- 문학(`LiteraturePageView`): 액자 대신 시집 한 페이지 — 본문 발췌(`text_excerpt`)·옮김
  (`translation_excerpt`)·옮긴이·저본 표기. 본문 제목은 `ArtworkEntry.excerptHeading` — `extras.excerpt_label`
  (예: 「동백꽃 발췌」) → `원문 · 원제` → 중립 `본문` 순(12/21 제안 1, 예전 기본값은 모든 글을 시로 단정).
  옮김이 있으면 `원문 | 한국어 옮김` 세그먼트(기본 원문)로 한 벌씩 펼치고, 본문·옮김·메모는
  `.textSelection(.enabled)`, 명판 아래 `공유`(`ShareLink`).
  공유문은 `ArtworkShareText` — 제목·작가·연도·`NO. X — Y`·본문 제목(`excerptHeading`)·원문·옮김·출처/번역자, `text_note` 는 제외.
- 명판(`PlacardView`): 제목 · 작가 · `날짜 · 재료` · 크기 · 소장처(문학은 소장처 생략).
- 순서: 명판 → (해당 시 알림 제안) → 내 서랍 버튼 → `지난 전시실 →` → 한 장 뽑기 입구 →
  1분 스토리 → 사실 → 작품 정보 → 출처 → 푸터 → 지난 전시실 섹션.

### 3.6 푸터 문구 결정

| 조건 | 문구 |
| --- | --- |
| 지난 작품 | `지난 전시 · 12.10 (수)` |
| 준비 중 | `새 작품이 도착하면 다시 열어 주세요` |
| 오늘 항목이 데이터의 마지막 | `이번 시즌의 마지막 작품이에요 · 지난 전시실에서 다시 만나요` |
| 그 외 | `내일 00:00, 새 작품이 도착해요` |

---

## 4. 내 서랍 (즐겨찾기)

- 저장 위치: App Group UserDefaults, 키 `dailyart.favorites`, 값은 **날짜 키 문자열 배열**.
- 정규화(`normalizeFavoriteDays`): 유효하지 않은 키 제거 → 중복 제거 → 오름차순 정렬.
- `toggleFavorite(day)`: 있으면 빼고, 없으면 넣고 정렬. 유효하지 않은 키는 `false` 를 돌려주고 아무것도 하지 않습니다.
- 담는 단위는 **날짜**입니다. 화면에서 별을 누르면 그 화면의 `shownDay` 가 담기므로, “준비 중” 상태에서
  별을 누르면 폴백으로 보이는 지난 작품이 담깁니다.
- 데이터에서 사라진 날짜의 키는 지우지 않습니다(정리 로직 없음). 목록을 만들 때 현재 데이터에 있는 항목만
  보이므로 화면에는 영향이 없습니다.
- 이 값은 서버로 나가지 않습니다([POLICIES_AND_SECURITY.md](POLICIES_AND_SECURITY.md) §6).

---

## 5. 지난 전시실과 한 장 뽑기

### 5.1 목록 규칙 (`ArtworkStore`)

| 목록 | 조건 | 정렬 | 상한 |
| --- | --- | --- | --- |
| `pastEntries` (전체) | `day < 오늘` | 최신순 | 기본 `pastRoomLimit` = **30** · `limit: nil` 이면 없음 |
| `entriesUpToToday` | `day ≤ 오늘` | 최신순 | 없음 |
| `drawerEntries` (내 서랍) | `day ≤ 오늘` **그리고 즐겨찾기** | 최신순 | 없음 |

지난 전시실의 “내 서랍” 탭은 `drawerEntries` 를 그대로 그립니다. 2026-12-16 부터는 **오늘까지 작품을 먼저
즐겨찾기로 거른 뒤 상한을 두지 않습니다**. 그 전에는 `pastRoomLimit`(30)이 즐겨찾기 필터보다 먼저 적용되어
**최근 30점 밖으로 밀려난 날짜의 즐겨찾기가 이 화면과 개수에서 사라졌습니다**(시즌이 길어지면 드러나는 버그).
`pastEntries`(“전체” 탭)의 기본 30점 상한은 설계대로 남아 있습니다.

**2026-12-19 ㉡ — ‘이전 30점 더 보기’** — `pastEntries(..., limit: nil)` 의 상한 없는 전체 목록을 `model.allPastItems`
로 받고(`model.pastItems` 는 뽑기 풀용 최근 30점 그대로), 지난 전시실 ‘전체’ 탭은 30점에서 시작해 전체가 30점을 넘을 때만
목록 하단에 `이전 N점 더 보기` 버튼을 보여 줍니다. 한 번 누를 때마다 30점씩 펼쳐지고 남은 작품이 30점보다 적으면 남은 만큼만
붙이며, 다 펼치면 버튼이 사라집니다. 순수 함수: `pastRoomShownCount(expandedTo:total:)` · `pastRoomLoadMoreCount(total:shown:)` ·
`pastRoomExpandedCount(current:total:)` · `pastRoomSummaryText(total:shown:)`. 안내 문구는 30점 이하면 기존 그대로
(`최근 30점.` / `지금까지 N점.`), 30점 초과는 `지금까지 45점 중 최근 30점.` → 다 펼치면 `지금까지 45점.`.

탭 구성: 지난 작품이 하나라도 있으면 `전체 (n)` + `내 서랍 (n)`, 없으면 내 서랍만. 목록이 비면
`아직 내 서랍이 비어 있어요.` 안내.

### 5.2 앞뒤 날짜 이동

`neighbors(dayKey:)` 는 데이터의 날짜를 정렬해 이전·다음을 돌려주고, **다음이 오늘보다 미래면 `nil`** 로 막습니다.
지난 작품 화면에서만 `← 12·09` / `12·11 →` 링크가 보입니다.

### 5.3 한 장 뽑기 시트 (`CardDrawSheet`)

- 입구: 액자 아래 `CardDrawEntry`(지난 작품 수 표시, 0점이면 비활성)와 지난 전시실 섹션 상단.
- 풀: `model.pastItems`(지난 작품 최근 30점 — 지난 전시실 ‘전체’ 탭의 더 보기와 별개로 유지). 지난 작품이 하나도 없으면 `ArtworkStore.entriesUpToToday`(오늘까지 포함,
  즐겨찾기와 무관)로 대체. 풀은 열 때마다 섞습니다.
- 뽑기: 탭 또는 `abs(translation.width) > 70`. 날아간 뒤 0.26 s 후 카드 앞면이 `88° → 0°` 로 돌아오며
  스프링(`0.62 / 0.82`, 0.06 s 지연)으로 나타납니다.
- **한 바퀴 중복 없음**: `cursor` 가 `pool.count` 에 도달할 때까지 같은 카드가 다시 나오지 않고, 한 바퀴를 돌면
  다시 섞고 `cursor = 0`.
- 카드 앞면: 장르 · 날짜 · 작품 이미지(또는 문학 발췌) · 제목 · 작가 · `NO.` · 내 서랍 토글.
- `이 작품 펼쳐 보기 →` → `.day(day, .all)` 로 이동하고 시트를 닫습니다. `한 장 더 뽑기` 는 같은 자리에서 다시 뽑습니다.

---

## 6. 알림 온보딩 (PR #3, 12/13 합의 ① ⓑ)

원칙: **앱을 켜자마자 시스템 권한 다이얼로그를 띄우지 않습니다.** 작품을 처음 마주한 자리에서 맥락과 함께
한 줄로 묻고, 이용자가 누른 순간에만 다이얼로그가 뜹니다.

### 6.1 권한 상태는 기억하지 않고 매번 읽습니다

`NotificationPermission` 은 `notificationSettings().authorizationStatus` 를 그때그때 읽어 다음으로 옮깁니다.

| `Status` | 의미 | `isOn` | `canAsk` | 표시 문자열(`statusLabel`) |
| --- | --- | --- | --- | --- |
| `unknown` | 아직 읽지 못함 | ✗ | ✗ | 확인 중 |
| `notDetermined` | 한 번도 묻지 않음 | ✗ | ✓ | 아직 묻지 않음 |
| `denied` | 거부 | ✗ | ✗ (재요청해도 다이얼로그 없음) | 꺼짐 |
| `authorized` | 허용 | ✓ | ✗ | 켜짐 |
| `provisional` | 조용한 배달 | ✓ | ✗ | 조용히 켜짐 |
| `ephemeral` | 임시 허용 | ✓ | ✗ | 켜짐 |

이전 버전의 “이미 물었다” 불리언을 없앤 이유는, 사용자가 설정 앱에서 권한을 바꾼 사실을 앱이 알 수 없기
때문입니다. `request()` 는 `.alert`·`.sound` 만 요청하고, 끝나면 상태를 다시 읽습니다.
거부된 뒤에는 `openSettings()` 가 `UIApplication.openSettingsURLString` 으로 앱 설정 화면을 엽니다.

### 6.2 제안 카드가 나타나는 조건

`ContentView` 의 `MuseumPage.notificationPromptMode` — 판정은 순수 함수 `NotificationPromptPolicy.mode(...)`
(`NotificationPromptCard.swift`)가 합니다. 문구도 `NotificationPromptCopy` 순수 함수로 꺼었습니다.

```
isLastDay (index == total - 1) → 카드 없음 (2027-01-01 제안 2 ⓐ — 데이터 마지막 날)
promptConfirmed               → .scheduled (허용 직후 잠깐)
그 외에는 모두 만족해야 함:
  · isPast == false        (지난 작품 화면 아님)
  · isPending == false     (오늘 작품이 실제로 있음)
  · promptRevealed         (카드를 뽑아 작품이 드러난 뒤)
  · promptDismissed == false
  · model.hasDrawn(shownDay)
  · status == .notDetermined → .ask / .denied → .denied / 그 밖 → 카드 없음
```

**마지막 날에는 카드를 띄우지 않습니다** — 데이터 마지막 날(`index == total - 1`, 예: 2027-01-31 NO. 60)은
다음 날 작품이 없어 `NotificationScheduler.plan` 예약이 0건이므로, “내일 아침 7시 30분” 알림을 약속하는 카드가
거짓이 됩니다. 판정 규칙은 마지막 날 푸터(`FooterCopy.lastDay`)와 같습니다. 시즌 1 마지막 날인 2027-01-01(NO. 30)에는
내일(1/2) 작품이 있으므로 기존처럼 카드를 띄웁니다.

노출 시점: 화면 진입 시 380 ms 뒤, 그리고 “방금 카드를 뽑음” 변화가 감지되면 640 ms 뒤에 한 박자 쉬고 스르륵
나타납니다. 이미 허용된 기기에서는 이 카드가 아예 나오지 않고, 앱 시작·복귀 때 예약만 조용히 갱신됩니다.

### 6.3 카드의 세 모드

| 모드 | 머리말 | 주 버튼 | 동작 |
| --- | --- | --- | --- |
| `.ask` | `내일 아침 7시 30분, 새 작품이 도착하면 알려드릴까요?` | `알림 받기` | 이 순간에만 `requestAuthorization` |
| `.denied` | `알림이 꺼져 있어요.` | `설정에서 알림 켜기` | 앱 설정 화면 열기 |
| `.scheduled` | `알림을 켰어요.` | (버튼 없음) | 2.6 s 뒤 스스로 닫힘 |

`.ask`·`.denied` 모드의 보조 버튼은 `나중에` 이고, 이번 화면의 안내만 접습니다(영구 저장 아님). 앱을 다시 켜서 카드를 뽑았다면
아직 묻지 않은 상태에서는 다시 제안이 나올 수 있습니다.

허용되면 즉시 `NotificationScheduler.reschedule(for:)` 를 불러 07:30 예약을 맞춥니다. 거부되면 상태가
`.denied` 로 갱신되어 같은 자리가 `설정에서 알림 켜기` 로 바뀝니다.

### 6.4 언제든 켜는 자리 — `InfoSheetView`

`정보 · 출처 원칙` 시트의 **알림** 섹션은 현재 상태(`statusLabel`)와 상태별 안내 한 줄, 그리고 상태에 맞는
링크를 보여 줍니다.

| 상태 | 링크 | 안내 |
| --- | --- | --- |
| `notDetermined` | 알림 켜기 | “아직 켜지 않았습니다. 여기서 바로 켜거나, 카드를 뽑은 뒤 제안에서 켤 수 있습니다.” |
| `denied` | 설정에서 알림 켜기 | “iPhone 설정 › 하루 한 점 › 알림에서 직접 켤 수 있습니다.” |
| `authorized`/`ephemeral` | 설정에서 관리 | “매일 아침 7시 30분, 새 작품과 이야기를 알려드립니다.” |
| `provisional` | 설정에서 관리 | “조용한 알림으로 도착합니다…” |
| `unknown` | 상태 다시 확인 | “권한 상태를 확인하고 있습니다.” |

시트를 열 때도 `refresh()` 로 실제 상태를 다시 읽습니다.

### 6.5 예약 규칙 (`NotificationScheduler.plan`)

- 대상: `day ≥ 오늘` 이고 그날 07:30 KST 가 **아직 지나지 않은** 항목. 날짜 오름차순.
- 예산: `maxPending`(60) − 다른 앱이 잡아 둔 대기 건수. 음수면 0.
- 실행: 권한이 `authorized`·`provisional`·`ephemeral` 일 때만. `dailyart-` 접두사의 계획 밖 알림은 삭제,
  이미 있는 식별자는 다시 추가하지 않음.
- 알림 본문은 장르 티저 한 줄. 작품 제목·작가명은 넣지 않아 카드를 뽑는 순간까지 작품을 숨깁니다.
- 알림을 눌러 들어오면 `.day(day, .all)`. 포그라운드에서는 배너·소리로도 보여 줍니다.
- **권한이 없어도 앱·위젯의 모든 기능은 그대로 동작합니다.**

---

## 7. 원격 갱신 실패와 오프라인 폴백 사다리

### 7.1 데이터

```
원격 성공(.ok) ─────────────→ 새 데이터 표시, 안내 없음
원격 실패(.invalid/.failed) ─→ 캐시 유지 + 마스트헤드 아래 한 줄 안내
캐시 손상/검증 실패 ────────→ 캐시 파일 삭제 → 번들 폴백
번들 없음/비어 있음 ────────→ Dataset.empty (artworks 0) → "작품 데이터를 불러오는 중이에요."
```

- 안내 문구는 정확히 `최신 작품을 불러오지 못해 저장된 내용을 보여드립니다.` 이고, `remoteFailed` 가 참일 때만
  나옵니다. 주소 정책상 건너뛴 경우(`.skipped`)는 실패가 아니므로 안내하지 않습니다.
- `.ok` + `unchanged`(같은 `generated_at`)는 캐시를 다시 쓰지 않습니다.
- `.failed` 는 네트워크·HTTP 오류, `.invalid` 는 받았지만 서명·구조·크기·롤백 검사에서 거부된 경우입니다.
  둘 다 사용자 경험은 같습니다(기존 데이터 유지).

### 7.2 이미지

```
full → thumbnail → fallback → ImageFailureView
```

`ImageFailureView` 는 “이미지를 불러오지 못했어요” 제목 아래 이유 두 갈래(`ImageLoadFailureReason`)로
안내합니다 — 오프라인 `URLError`(notConnectedToInternet·networkConnectionLost·dataNotAllowed·
internationalRoamingOff)면 “인터넷에 연결돼 있지 않은 것 같아요. 연결을 확인한 뒤 다시 시도해 주세요.”,
그 외(타임아웃·비200·용량·디코드·리다이렉트 차단 등)면 “잠시 뒤 다시 시도해 주세요.” 뒤에
“이야기는 아래에서 이어집니다.” 가 붙습니다. 후보(`full → thumbnail → fallback`) 중 하나라도 오프라인이면
오프라인으로 안내합니다(`ImageLoadFailureReason.combined`). **`다시 시도` 버튼**은 재시도 횟수를 `.task(id:)` 키
(`ArtworkImageView.loadTaskKey(image:retryCount:)`)에 합쳐 같은 작품을 다시 불러오고, 누르는 즉시 로딩 화면으로
돌아가 버튼이 사라지므로 중복 탭이 막힙니다(12/20 제안 1). 그림이 아예 없는 정적 폴백(`ImageFailureView()`)에는
버튼이 없습니다. 스토리 본문은 그대로 읽을 수 있게 둡니다. 로딩 중에는 `PlateLoadingView`
(“작품을 불러오는 중”)가 천천히 숨 쉬듯 깜박이며, `동작 줄이기` 를 켜면 반복 애니메이션 없이 같은 자리에 머뭅니다.

다운로드 세션은 `ImageRedirectGuard`(`URLSessionTaskDelegate`)를 붙여 리다이렉트 홉마다 다음 주소를
`URLLinkPolicy.safeImageURL` 로 다시 검사합니다. 허용목록 밖이면 `completionHandler(nil)` 로 그 홉을 따르지
않고 다음 후보(fallback)로 넘어갑니다. (`commons.wikimedia.org/wiki/Special:FilePath/…` → `thumb.wikimedia.org`
축소판, `images.metmuseum.org` → 302 → `images2.metmuseum.org/CRDImages/…` 처럼 정상 체인도 있는 만큼,
첫 주소가 아니라 홉마다 같은 정책을 적용합니다)

### 7.3 새 데이터가 화면에 닿는 시점

- 앱 실행: `load()` → 즉시 캐시·번들 표시 → `refresh()` 결과로 교체.
- 앱 복귀: 마지막 성공에서 1시간이 지났으면 `refresh()`.
- 위젯: 앱이 캐시를 갱신해 두면 다음 타임라인(자정 00:01)에 반영. 위젯 자체는 절대 네트워크를 쓰지 않습니다.
- 위젯 열린 상태: 카드를 뽑거나 그림이 도착하는 순간, App Group 프리뷰를 저장한 뒤 `WidgetCenter` 로 바로 새로 그립니다(네트워크 0회).

---

## 8. 상태 저장 키 (App Group `group.com.dailyart.masterpiece`)

| 저장소 | 키·경로 | 값 | 지워지는 때 |
| --- | --- | --- | --- |
| UserDefaults | `dailyart.favorites` | 날짜 키 배열 (정렬·중복 없음) | 사용자가 별을 해제할 때 즉시 / 앱 삭제 |
| UserDefaults | `dailyart.drawnDay` | 마지막으로 카드를 뽑은 날짜 키 1개 | 다음 날 다른 날짜로 덮임 / 앱 삭제 |
| UserDefaults (앱 전용, App Group 아님) | `dailyart.widgetGuideShown` | 홈 화면 위젯 안내를 한 번 보여 주었는지(`true`) | 앱 삭제 |
| 파일 | `Library/Caches/dailyart/daily-art.cache.json` | 검증된 데이터셋 | iOS 저장 공간 정리 / 검증 실패 시 / 앱 삭제 |
| 파일 | `Library/Caches/dailyart/widget_previews/{day}.jpg` | 위젯 열린 상태 미니멀 프리뷰(긴 변 900px·300KB 이하, **하루치 하나만**) | 새 날짜 프리뷰를 저장할 때 지난 날짜 파일 삭제 / iOS 저장 공간 정리 / 앱 삭제 |
| 파일 | `Caches/Artworks/<sha256>.img` | 내려받은 이미지 원본 | 200 MiB 초과 시 오래된 순 / 앱 삭제 |

`Library/Caches` 는 백업에서 제외되고 iOS 가 비울 수 있는 위치입니다. 비워져도 다음 실행에서 원격 또는
번들로 복구됩니다.

---

## 9. 문구·상수의 단일 출처

정적 검증(`validate_project.py` 의 `check_constants`)이 코드에 실제로 존재하는지 확인하는 값들입니다.
문구를 바꾸면 문서와 검증 목록을 함께 고칩니다.

- 태그라인 `매일 한 점. 회화도 사진도, 문학도.`
- 원격 실패 안내 `최신 작품을 불러오지 못해 저장된 내용을 보여드립니다.`
- 알림 제목 `오늘의 작품이 도착했어요`
- 시즌 종료 `이번 시즌의 마지막 작품이에요 · 지난 전시실에서 다시 만나요` (시즌 번호 없음 — `FooterCopy.lastDay`, 2026-12-23 중립화)
- 원격 URL, 딥링크 스킴 `dailyart`, App Group `group.com.dailyart.masterpiece`
- 위젯 문구 `A new piece has arrived`, `haru han jeom`, `NO. `, 장르별 도착 문구(`Genre.arrivalMain` — 문학은 `오늘의 글 한 편이 도착했어요.`, 12/21 제안 2)
- 위젯 안내 `홈 화면 위젯`, `설치된 위젯을 확인하지 못했어요.` (`check_accessibility`)

---

## 10. 홈 화면 위젯 안내 (12/17 데일리 디벨롭 제안 2)

앱의 첫 화면이 위젯인데 앱 안에는 위젯 설명이 없었습니다. 두 자리로 나누어 안내합니다.

1. **정보 · 출처 원칙 시트의 `홈 화면 위젯` 절** — 언제든 다시 볼 수 있는 정본입니다.
   홈 화면 길게 누르기 → `＋` → “하루 한 점” → Small/Medium/Large, 옮기기·지우기, 알림 권한과 별개,
   iOS 18 색조 모드까지 네 줄.
2. **첫 카드 뒤 한 줄 안내 (`WidgetGuidePrompt`)** — 선택형이고 한 번만 뜨는 안내입니다.

### 10.1 언제 뜨는가 (`WidgetGuideDecision.shouldOffer`)

| 조건 | 결과 |
| --- | --- |
| 아직 안내한 적 없음 + 조회 성공 & 목록에 이 앱 위젯이 없음(`.notFound`) | 안내를 띄웁니다 |
| 위젯이 이미 홈 화면에 있음(`.installed`) | 띄우지 않습니다 |
| 조회 실패(`.unknown`) | 띄우지 않습니다 — ‘없다’가 아니라 ‘알 수 없다’입니다 |
| `dailyart.widgetGuideShown == true` | 띄우지 않습니다 (다시 뜨지 않음) |

- 조회는 `WidgetCenter.shared.getCurrentConfigurations(_:)` (**iOS 14.0+**) 를 `withCheckedContinuation` 으로 감싸
  비동기로 합니다. OS 분기가 필요 없고, 오류·빈 배열만 안전하게 처리합니다.
- **빈 배열을 ‘위젯 미설치’로 단정하지 않습니다.** 구성 목록은 기기 상태에 따라 비어 보일 수 있어,
  문구는 “설치된 위젯을 확인하지 못했어요”로 두고 [위젯 추가하는 방법] / [괜찮아요] 로만 묻습니다.
- 오늘 작품(오늘·지난 날짜 아님)에서, 카드를 뽑아 작품이 드러난 뒤 알림 제안보다 한 박자 늦게 뜹니다
  (`revealWidgetGuide`).
- 두 버튼 모두 `dismissWidgetGuide()` 를 지나 `markShown()` 으로 플래그를 남기고 닫힙니다.
  [위젯 추가하는 방법] 은 정보 시트를 `홈 화면 위젯` 절까지 내려서 엽니다(`InfoSheetView(initialSection: .widgets)`).
- 1안 위젯 디자인·데이터·타임라인과 알림 정책은 바꾸지 않습니다.
