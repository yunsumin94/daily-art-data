# 변경 기록

`하루 한 점`(Daily Masterpiece) — 퍼블릭 도메인 작품 데이터셋과 iOS 앱(SwiftUI + WidgetKit)의 변경 기록입니다.
형식은 [Keep a Changelog 1.1.0](https://keepachangelog.com/ko/1.1.0/)을 따르고, 날짜는 모두 **Asia/Seoul(KST)** 기준입니다.

- **앱 버전** — `ios/project.yml` 의 `MARKETING_VERSION`(현재 `1.0.0`). 아직 App Store 에 올린 빌드는 없습니다.
- **데이터셋 버전** — `daily-art.json` 의 `generated_at`. 데이터만 바뀌면 앱 업데이트 없이 모든 기기에 반영됩니다.
- 아직 git 태그가 없어서, 출시 전 개발 단계는 `0.x` 로 표시하고 날짜를 함께 적었습니다. 첫 출시 빌드가 올라가면 태그와 이 문서를 함께 맞춥니다.
- 변경의 상세 근거는 커밋 메시지와 PR 본문에, 보안 설계는 [`SECURITY.md`](SECURITY.md)·[`ios/docs/POLICIES_AND_SECURITY.md`](ios/docs/POLICIES_AND_SECURITY.md)에 있습니다.

## [Unreleased] — 다음

### 수정 — 데이터 마지막 날 알림 제안 카드 숨김 + 순수 함수·단위 테스트 (2027-01-01, 제안 2 ⓐ)

2027-01-01 데일리 디벨롭 승인(`둘 다 PR로 진행`) 중 제안 2 ⓐ 반영. **`daily-art.json`·`daily-art.json.sig`·`ios/Shared/daily-art.json*`·`.github/workflows/` 변경 없음(재서명 없음)** · 일반 날 동작 불변.

- **`ios/DailyMasterpieceApp/NotificationPromptCard.swift`** — 알림 제안 카드 문구를 순수 함수 `NotificationPromptCopy`(`headline(for:)`·`detail(for:)`·`primaryTitle(for:)`)로 꺼내고, 카드가 그 함수를 그대로 사용합니다(문구 불변). 판정은 순수 함수 **`NotificationPromptPolicy.mode(...)`** 로 분리 — 데이터 마지막 날(`NotificationPromptPolicy.isLastDay(index:total:)`, `index == total - 1` — 마지막 날 푸터 `FooterCopy.lastDay` 와 같은 판정)에는 카드를 띄우지 않습니다. 마지막 날은 내일 작품이 없어 `NotificationScheduler.plan` 예약이 0건이므로 '내일 아침 7시 30분' 알림을 약속하는 카드가 거짓이 되던 문제를 막습니다(예: 2027-01-31 NO. 60). 2027-01-01 NO. 30 은 내일 1/2 작품이 있어 기존처럼 표시됩니다.
- **`ios/DailyMasterpieceApp/ContentView.swift`** — `MuseumPage.notificationPromptMode` 가 `NotificationPromptPolicy.mode(...)` 를 부르도록 단순화(인라인 조건·switch 제거, 동작 동일 + 마지막 날 가드).
- **`ios/DailyMasterpieceTests/SeasonOpeningTests.swift`** — 단언 4개 테스트 추가(고정 KST 시각, 실제 60점 번들): 1/31 07:30·23:59(`index 59 == total - 1`) → `.ask`·`.denied`·`.scheduled` 모두 nil(카드 숨김) · 1/30 07:30(`index 58`) → `.ask`/`.denied` 및 기존 가드(허용 상태·카드 뽑기 전·나중에·예약 확인) 유지 · 1/1 08:00(NO. 30)·1/2 08:00(NO. 31) → `.ask` 유지, 2/1 00:00(`.after`) → nil · `NotificationPromptCopy` 문구 9건 일치
- **문서** — `ios/docs/BUSINESS_LOGIC.md` §6.2 제안 카드 조건에 마지막 날 규칙·순수 함수 반영 · `ios/README.md` 파일 설명

### 추가 — 시즌 2 무변경 가드 확장 · 범용 `build_season.py` · 시즌 3 준비 문서 (2027-01-01, 제안 1 ⓐ)

2027-01-01 데일리 디벨롭 승인(`둘 다 PR로 진행`) 중 제안 1 ⓐ 반영. **`daily-art.json`·`daily-art.json.sig`·`ios/Shared/daily-art.json*`·`.github/workflows/`·Swift 코드 변경 없음(재서명 없음)** · 라이브 데이터 60점 그대로.

- **`ios/tools/season1_guard.py` — 시즌 2 무변경 가드 확장** — 시즌 1 앵커(`bb0eea24…d735`)는 그대로 두고, 시즌 2 30점(`artworks[30:60]`, 2027-01-02 ~ 2027-01-31, NO. 31~60)을 같은 정규화 규칙(`canonical_bytes`)으로 잠급니다: 배열 전체 SHA-256 앵커 **`dd6a44265b08dffb51a55076938683749f5413efa98ed9c62cf3e38b14fd4f61`** · 레코드 30개별 해시 · 핵심 필드 30개 · NO.31~60 날짜 연속. `check_season2_preserved`·`check_all_seasons_preserved` 추가, 30점 초과 60점 미만(시즌 2 중간 끊김)은 실패, 시즌 2 뒤에 다음 시즌을 이어 붙이면 `artworks[30:60]` 구간만 검사. 변이 자기 검사에 시즌 2 변이 6종 추가(NO.31 제목 1글자 · NO.45 출처 URL 1글자 · 날짜 +1일 · 순서 교환 · 59점/45점 누락). `validate_project.py` 가 매 실행마다 시즌 1·2 를 함께 검사
- **`ios/tools/build_season.py` 신규 — 범용 시즌 빌더** — `build_season2.py` 의 시즌 2 전용 하드코딩은 그대로 두고, 시즌 3(2027-02-01~) 이후를 위한 범용 빌더 추가. `--season`·`--start`·`--end` 또는 `--days`(**28일 2/1~2/28 NO.61~88 · 30일 2/1~3/2 NO.61~90** 모두 지원, 둘 다 주면 일치 확인)·`--draft`·`--lineup`(선택)·`--out`(저장소 밖만)·`--dry-run`·`--selftest`·`--json-report`. 기존 60점을 한 글자도 바꾸지 않고 뒤에 이어 붙이며, 날짜 연속·중복 0·`range` 일치·`generated_at` 증가·스키마·40자리 커밋 SHA URL·1 MiB 상한을 검사. `--dry-run` 은 임시 사본에서 `sign → verify → fixture → validate_project.py` 를 돌리며 **임시 사본 안에서만** `DATA_COVERAGE_END` 를 후보 마지막 날로 바꿔 검증을 끝까지 확인(라이브 4파일 무변경). 시즌 3 합성 후보 28일(88점, 440,779 B)로 실제 키 드라이런 통과
- **`ios/docs/CURATION_GUIDE.md`** — §3.4 에 「시즌 3 길이 선택지와 용량 전망」 추가 — 28일(`2027-02-01`~`2027-02-28`, NO. 61~88) vs 30일(`2027-02-01`~`2027-03-02`, NO. 61~90) 나란히 안내, 명령 예시, 1 MiB 용량 전망(90점 ≈ 425 KB 40.5% · 210점 ≈ 972 KB 92.7% · 240점 무렵 = **시즌 8**에 약 1.11 MB 초과 → 그 전에 상한 상향 또는 지난 시즌 분리 결정), **2/1 만료 전 준비 체크리스트**(9항). §0.1 에 2027-01-01 도구 메모 추가
- **`ios/tools/validate_project.py`** — `check_season_tooling()` 신설: `season1_guard.py` 의 시즌 2 앵커·검사 함수, `build_season.py` 의 인자·문법, `CURATION_GUIDE.md` 시즌 3 길이·용량·체크리스트 누락 시 실패. `check_season1_preserved()` 가 `check_all_seasons_preserved` 를 사용
- **단위 테스트** — `test_season2_guard.py` 에 시즌 2 가드 7건 추가 · `test_build_season.py` 신규 20건(28일·30일 창, 기간 오류, 후보·변이, 기존 시즌 변형, 40자리 SHA URL, 라인업, 1 MiB 상한, CLI·드라이런 통합) — 총 **41건 OK**
- **문서** — `ios/README.md` tools 목록·검증 절·§6 시즌 3 체크리스트를 28일/30일 선택지와 시즌 1·2 가드로 갱신

### 추가 — App Store 스크린샷 합성 도구 + 00:00 문구·Cleveland 출처·낡은 문서 정정 (2026-12-31, 제안 2 ⓐ)

2026-12-31 데일리 디벨롭 승인(`[둘 다 진행]`) 중 제안 2 ⓐ 반영. **`daily-art.json`·`daily-art.json.sig`·`ios/Shared/daily-art.json*`·`.github/workflows/` 변경 없음(재서명 없음)** · 앱 화면 동작 변경 없음(정보 시트 예시 문구만).

- **`ios/tools/compose_screenshots.py` 신규** — `APP_STORE.md` §7.5 합성 규격(6.9형 1320×2868 · 배경 `#EDE8DE` · 헤드라인 밴드 430 px · 좌우 여백 60 · AppleMyungjo 88 px · 자간 +2 · 잉크 `#1C1B18` · 화면 폭 1188 · x=66 · y=470 아래 잘림 / 6.5형 1242×2688 · 400·56·82·1118·62·440)대로 캡처 6장에 위 밴드 헤드라인만 합성해 알파 없는 RGB PNG 로 저장. 헤드라인 기본값은 §7.2 6장 카피(`⏎` 줄바꿈) · `--headline N=문구` 로 교체 · `--font PATH` / 환경 변수 `DAILYART_SCREENSHOT_FONT` / macOS AppleMyungjo → Linux 한글 세리프 대체(Noto Serif CJK KR·NanumMyeongjo 등) → 기본 글꼴 graceful fallback · `--verify DIR` 로 §7.6 중 크기·RGB(알파 없음)·모서리 배경·헤드라인 밴드/여백/2줄 이하·밴드–화면 사이 배경·화면 부착 자동 점검 · `--self-test` 는 임시 폴더에서 더미 6장(6.9·6.5형) 합성 → 검증 → 밴드 글자 지움·알파 PNG 변이 검출까지 확인(저장소에 파일 미생성)
- **`ios/APP_STORE.md`** — §3 홍보 문구·§4 설명(제목·첫 문단·위젯 문단)·§6 What's New 의 `매일 00:00` 시각 보장 문구를 `매일 새로운 작품을 만나보세요` 류로 정리(§7.4 원칙과 일치, 홍보 문구 115→107자) · §4·§8 심사 메모 소장처 예시에 **Cleveland Museum of Art** 추가 · §7.5 합성 도구 안내 · §11 시즌 데이터 확인 항목을 2027-01-31(시즌 2 마지막 날) 만료 기준으로 정정
- **Cleveland Museum of Art 출처 추가** — `DailyMasterpieceApp/InfoSheetView.swift` 출처 표기 예시 · `ios/APP_STORE.md` §4·§8 · `docs/privacy.html` §3 · `ios/PRIVACY.md` §3 (시즌 2 30점 중 13점·43% 단일 최대 소장처, CC0) · 방침·지원 페이지 최종 갱신일 2026-12-27 → **2026-12-31**
- **낡은 문서 정정** — `ios/docs/ARCHITECTURE.md` 데이터셋 `60점 = 시즌 1 30 + 시즌 2 30, 2026-12-03~2027-01-31` · 오프라인 번들 60점 288,319 B · `ios/README.md` §6 GitHub Pages 켜기·필수 URL 200 체크 `[x]`(12/31 라이브 200)·tools 목록에 `compose_screenshots.py` · 루트 `README.md` 60점·Cleveland
- **`ios/tools/validate_project.py`** — `check_screenshots_and_store_copy()` 신설: 합성 도구 존재·문법·§7.5 상수·`--verify`/`--self-test` 누락, APP_STORE `매일 00:00` 시각 보장 문구 잔존, Cleveland 출처 누락, ARCHITECTURE 옛 30점 문장, README §6 체크 되돌림 가드 · `check_pages` 방침 갱신일 2026-12-31

### 추가 — 시즌 2 개막 경계 '리허설' 테스트·주입 시계·데이터 만료일 고정 기준일 (2026-12-31, 제안 1 ⓐ)

2026-12-31 데일리 디벨롭 승인(`[둘 다 진행]` — 제안 1 ⓐ 수정안 / 제안 2 ⓐ) 중 제안 1 반영. **`daily-art.json`·`daily-art.json.sig`·`ios/Shared/daily-art.json*`·`.github/workflows/` 변경 없음(재서명 없음)** · 프로덕션 기본 동작 불변.

- **`ios/Shared/WidgetTimeline.swift` 신규** — 위젯 타임라인(오늘+다음 이틀 엔트리 시각·그날의 작품 선택·다음 갱신 시각)을 `now: Date` 를 주입받는 순수 함수로 꺼냈습니다. `DailyArtProvider.getTimeline` 이 이 함수를 쓰므로 테스트 경로와 위젯 실제 경로가 같습니다(기본값은 지금까지처럼 `Date()`)
- **주입 가능한 시계(clock) 최소 범위** — `NotificationScheduler.reschedule(for:now:)` 에 `now: Date = Date()` 기본값 파라미터, `FooterCopy.note(isPast:isPending:index:total:shownDay:)` 순수 함수(`ContentView.footerNote` 가 사용), `DailyArtModel.init(clock:)`(기본 `{ Date() }` — `todayKey`·`resolved`·지난 전시실 목록·`neighbors`·`markDrawn` 예약에 사용). `NotificationScheduler.plan`·`resolveEntry`·`pastEntries` 는 이미 `now` 를 받고 있어 그대로 씁니다
- **`ios/DailyMasterpieceTests/SeasonOpeningTests.swift` 신규 17건** — 실제 60점 번들(`ios/Shared/daily-art.json`) + 고정 KST 시각(`Date()` 미사용)으로 검증: 데이터 범위(2026-12-03~2027-01-31, 60점) · 12/31 08:30(NO. 29·알림 31건 `dailyart-2027-01-01`~`01-31`·예산 `limit` 5/0/60) · 1/1 00:00(NO. 30 문학·발췌 프리뷰 `.literature`·푸터 "내일 00:00, 새 작품이 도착해요"·1/1 08:00 알림 30건) · 1/2 00:00(개막 NO. 31 `cleveland-1997.148`·`dateTail(31, "2027-01-02")` = `NO. 31 · 1월 2일`·알림 30건·지난 전시실 30점·더 보기 0) · 1/2 08:00(알림 29건) · 1/3(지난 전시실 31점 + `이전 1점 더 보기`) · 1/31 07:29/07:30/08:00(NO. 60·시즌 마지막 푸터·알림 0건) · 2/1 00:00(`.after` 준비 중 + 1/31 작품·알림 0건·지난 전시실 60점·위젯 준비 중 3슬롯) · 위젯 타임라인 3슬롯(12/31→NO.29/30/31, 1/2→NO.31/32/33, 갱신 00:01 KST) · 1/1 문학 열린 프리뷰 → 1/2 회화 열린 프리뷰 전이
- **`ios/tools/validate_project.py`** — `DATA_COVERAGE_END = "2027-01-31"` 고정 기준일 검증(현재 날짜로 실패하는 가드 없음 — `range.end` 와 문서화된 만료일 일치만 확인, 실행 시 만료일 한 줄 출력)
- **문서** — `ios/docs/CURATION_GUIDE.md` §3.4 에 「데이터 만료일과 다음 시즌 갱신 점검」(2027-02-01 만료 뒤 `.after` 동작·시즌 3 갱신 6단계) · `ios/docs/POLICIES_AND_SECURITY.md` §3.5 만료일 행 · `ios/README.md` §6 시즌 3 갱신 체크리스트·파일 목록(Swift 22·테스트 13)·검증 절 · `ios/docs/ARCHITECTURE.md` 파일 수

### 추가 — 시즌 2 60점 주입·재서명 + 「절정」·모란 표기 정리 + 재설치 옛 캐시 함정 방지 (2026-12-30)

2026-12-30 데일리 디벨롭 승인(`[둘 다 진행]` — 제안 1 ⓐ 60점 주입 + 문학 표기 정리 / 제안 2 ⓐ `.unchanged` 옛 캐시 보정 1줄 + 테스트) 반영.

- **시즌 2 60점 주입·재서명** — `daily-art.json` · `ios/Shared/daily-art.json`(동일 바이트) · `daily-art.json.sig` · `ios/DailyMasterpieceTests/Fixtures/daily-art.json.sig`(동일 바이트). **60점**(NO.1~60, `2026-12-03 ~ 2027-01-31`), **288,319 B**, SHA-256 `41fb1664…a8156b`, `.sig` 89 B `6d62c4ae…717121`, `generated_at` `2026-12-30T08:50:00+09:00`(이전 `2026-12-25T21:05:00+09:00` 의 상향). 시즌 1 30점은 정규화 SHA-256 앵커 `bb0eea24…d735`·레코드별 해시·날짜 연속·변이 자기 검사로 무변경 확인. `build_season2.py` 드라이런에서 sign→verify→fixture→`validate_project.py` 통과·서명 전후 바이트 불변·공유마당 40자리 SHA URL·이미지 81/81·API 22/22 재확인
- **「절정」(NO.59) 표기 정리** — `extras.source_edition` 의 《문장》 1940년 1월호·《육사시집》(1946) 병기를 **`한국어 위키문헌 전사(스캔 판본 없음)`** 로 정리(판본 둘을 단일 판본처럼 적지 않음). 발표 연도 단정을 풀고 **자료 간 차이(위키문헌 표제 1939 · 백과 메타데이터 1940년 1월)** 를 `date_display`·`story.facts`·`story.body`·`extras.text_note`·`source.verification` 에 병기, `date_start` 1939 · `date_end` 1940. **《문장》 1940년 1월호·1946년 《육사시집》 원문 미대조(판본·쪽수 미확인)** 를 `source.verification` 에 명시
- **`ios/docs/SEASON2_LINEUP.md`** — NO.60 모란 행 `(1934년 《문학》 발표 · 1935년 《영랑시집》 PDF p.53–54)` 로 정정 · NO.59 절정 행도 자료 간 연도 차이 표기로 통일. §2.1 문학 3점 메모의 `본문·행 구성은 12/29 사료 대조합니다` 를 완료형으로 바꾸고 「절정」 미대조 범위·모란 영인 PDF p.53–54 전사를 명시
- **재설치 옛 캐시 함정 방지 (`RemoteFetcher.swift`·`ArtworkStore.swift`·`DailyArtModel.swift`)** — 새 번들(60점, 12-30) + 옛 App Group 캐시(30점, 12-25)면 기준선 `max(캐시, 번들)` = 번들 → `freshness` 가 `.unchanged` → `saveCache` 생략으로 위젯이 옛 캐시를 계속 읽던 문제. ① `ArtworkStore.GeneratedAtBaseline` 에 캐시 세대 `cache: Date?` 추가 ② `DatasetValidator.shouldRefreshCache(candidate:cached:)` — 캐시 세대가 후보보다 과거면(또는 캐시 시각을 못 읽으면) true, 같거나 새 세대면 false ③ `RemoteFetcher.refreshStaleCache(candidate:cached:save:)` — **캐시 저장에 성공했을 때만** `detail = "cache_refreshed"`(실패·비대상은 nil → 다음 실행에서 재시도) ④ `.unchanged` 분기에서 이 헬퍼로 `saveCache` ⑤ `DailyArtModel.refresh()` 가 `cache_refreshed` 일 때만 `WidgetPreviewSync.reloadWidgets()`(`WidgetCenter.shared.reloadAllTimelines()`)로 위젯 타임라인을 새로 그침. 기존 `freshness` 단위 동작(`testSameTimestampWithCacheIsUnchanged`) 은 그대로
- **테스트** — `CacheGenerationRefreshTests.swift` 신규 10건: 번들 12-30/캐시 12-25/원격 12-30 → 캐시 교체, 동일 세대 재저장 안 함, 롤백은 저장 방향으로 판단 안 함, 캐시 없음·손상 캐시, 저장 실패 시 최신으로 간주 안 함, 60점 번들(12/03~01/31·NO.31 `2027-01-02`). `ArtworkShareTextTests` 의 호쿠사이 공유문 `NO. 17 — 30` 하드코딩을 번들 전체 점수 기반(`numberLine`)으로 정정
- **문서** — `ios/README.md` 번들 폴백 바이트 151,540 → **288,319 bytes**(60점)·테스트 파일 12개·오프라인 폴백 체크리스트의 번들 60점 표기

### 추가 — 시즌 1 30점 무변경 가드·시즌 2 빌더·드라이런 + 시즌 2 30점 스토리 작업 사본 (2026-12-29)

2026-12-29 데일리 디벨롭 승인(제안 1 ⓐ — 시즌 2 30점 스토리 작성·1차 사료 대조 / 제안 2 ⓐ — 시즌 1 무변경 가드 + `build_season2` 드라이런) 반영.
**`daily-art.json`·`daily-art.json.sig`·`ios/Shared/daily-art.json*`·`.github/workflows/`·Swift 코드 변경 없음(재서명 없음)** — 60점 데이터 주입은 12/30 예정.

- **시즌 1 30점 무변경 가드 (`ios/tools/season1_guard.py` 신규)** — GPT 검토 합의(12/29)대로 정규화 직렬화 규칙(**UTF-8 · `sort_keys=True` · `separators=(",", ":")` · `ensure_ascii=False`**)을 `canonical_bytes()` 하나에 고정. ① 시즌 1 30점 배열 전체 정규화 SHA-256 앵커 **`bb0eea24790006bbf1fecb5a2ccb02ffd132271f16f992e657ccdb9e61d4d735`** ② 레코드 30개별 정규화 SHA-256 + 핵심 필드 10개(`schedule.day`·`artwork_id`·`genre`·`title`·`creator`·연도 2·`source.object_url`·`source.license`·`image.full`) ③ `range.start` = `2026-12-03`·NO.1~30 날짜 연속(2026-12-03~2027-01-01) ④ **변이 자기 검사** — 시즌 1 NO.01 제목 1글자 변형·출처 URL 1글자·날짜 +1일·순서 교환·`range.start` 변경·항목 누락은 반드시 실패, 접두 뒤 확장(60점 모양)은 통과. `validate_project.py` `check_season1_preserved()` 가 매 실행마다 이 가드와 변이 검사를 돌립니다(시즌 2 이어붙이기 60점에서도 `artworks[:30]` 접두만 검사)
- **`ios/tools/validate_project.py`** — `check_season2_lineup_and_gongu_assets()` 의 "시즌 1 데이터에 gongu-* 가 있으면 실패" 검사를 **시즌 1 접두 30점만** 보도록 조정(60점 데이터에서 시즌 2 공유마당 5점이 정상적으로 존재하므로 — 이번 드라이런에서 발견)
- **`ios/tools/build_season2.py` 신규** — 시즌 1 30점 + 시즌 2 30점 작업 사본(`--season2`, 기본 `../drafts/season2_artworks_20261229.json`)을 합쳐 **60점 후보**(NO.1~60, `range` 2026-12-03~2027-01-31) 생성. 검사: 시즌 1 접두 보존(가드) · 날짜 연속·`range` 일치 · `artwork_id` 중복 0 · 확정 라인업 30칸(`SEASON2_SLOT_IDS`) 순서 · **공유마당 5점 40자리 커밋 SHA 고정 URL**(`raw.githubusercontent.com/yunsumin94/daily-art-data/a2ca300b8b85fa4ab14f7e5fac5818139624516c/images/gongu/<wrtSn>/full.jpg`, full·thumbnail·fallback)과 커밋 안 blob == 작업 트리 파일(git) · `generated_at` 엄격 증가 · 스키마(필수 키·타입·길이·CC BY 4.0 표시 요건·api_record 형식·`teaser_hint` 에 작품명 금지) · 직렬화 **1 MiB 이하**(실측 287,634 B, 60점). `--dry-run` 은 저장소를 **임시 폴더로 복사**해 후보를 넣고 `sign → verify → fixture 복사·비교 → validate_project.py` 를 통과 확인 — 시작·끝의 SHA-256 으로 **라이브 `daily-art.json`·`ios/Shared/daily-art.json`·`daily-art.json.sig`·테스트 픽스처 무변경** 확인. 라이브에 쓰지 않음 · `--out` 은 저장소 밖 경로만 허용. `--selftest` 는 변이 9종 검출 확인
- **`ios/tools/test_season2_guard.py` 신규** — 단위 테스트 14건(`python3 -m unittest discover -s ios/tools -p "test_*.py"`): 가드 기준선·앵커 일치·1글자 변이·날짜·순서·`range.start`·확장 허용, 빌더 직렬화 왕복(현재 `daily-art.json` 바이트와 동일)·60일 연속·구멍·중복·range.end·`generated_at` 증가·공유마당 40자리 SHA·크기 상한·커밋 blob 일치
- **문서** — `ios/docs/CURATION_GUIDE.md` §0.1 에 12/29 도구 메모(`season1_guard.py`·`build_season2.py`·단위 테스트). `ios/README.md` — 번들 폴백 바이트 148,927 → **151,540 bytes**(실측 정정), `tools/` 목록에 새 스크립트 3개, 검증 절에 가드·단위 테스트 안내
- **작업 사본(저장소 밖) `drafts/season2_artworks_20261229.json`** — 시즌 2 30점(NO.31~60) 스토리·메타데이터·`source.verification` 초안 완료: Met 9·Cleveland 13 API 1차 레코드(2026-12-29 GET 200, 이미지 HEAD 200) 대조, 공유마당 5점 등록물·파생본 SHA-256 대조, 문학 3점은 판본 하나 고정(「님의 침묵」 1926 시집 13~14쪽 원문 10행 — 기여자 현대어 풀이 미사용, 「절정」 1940년 1월 《문장》·4연 8행, 「모란이 피기까지는」 1934년 《문학》·1935 영랑시집 53~54쪽 12행). `build_season2 --dry-run` 통과로 12/30 주입 준비 확인

### 추가 — 시즌 2 30점 확정·공유마당 5점 1,600px 파생본 + 연령 등급 문서 정정·민감 작품 검토 가드 (2026-12-28)

2026-12-28 데일리 디벨롭 승인(제안 1 ⓐ — 시즌 2 초안 30점 확정 + 공유마당 파생본 커밋 착수 / 제안 2 ⓑ — 연령 등급 문서 정정 + 민감 작품 검토 가드) 반영.
**`daily-art.json`·`daily-art.json.sig`·`ios/Shared/daily-art.json*`·`.github/workflows/`·Swift 코드 변경 없음(재서명 없음)** — 60점 데이터 주입은 12/30 예정.

- **시즌 2 확정 라인업·권리 확인표 (`ios/docs/SEASON2_LINEUP.md` 신규)** — 2026-12-28 확정 30점(NO. 31~60, `2027-01-02 ~ 2027-01-31`). 배분 **회화 13 · 조각 7 · 사진 7 · 문학 3**, **한국 14점(47%)**, 소장처·출처 **The Met 9 · Cleveland Museum of Art 13 · 공유마당 5 · 한국어 위키문헌 3**(서양 16 = Met 7 + Cleveland 9, 한국 14 = Met 2 + Cleveland 4 + 공유마당 5 + 위키문헌 3). 30점 표(artwork_id·작가·출처·라이선스)와 작품별 권리 확인표(출처 URL·근거 레코드·확인일 2026-12-28). 사료 메모 — Cleveland `1987.187` 김시 생몰 `1481–1537` 은 부친 김안로 연도로 보여 백과 기준 **1524~1593**·관지 **萬曆甲申(1584)** 사용, `1989.87` 작가 미상(조선 17세기), 문학 3점 본문·행 구성은 12/29 대조
- **공유마당 5점 1,600px 파생본 5개 (`images/gongu/<wrtSn>/full.jpg`)** — 공유마당 원본(1.5~16.8 MB, 3,503~5,551 px)을 iOS Safari UA 로 GET 200 확인·내려받아 긴 변 **1,600 px** 이하(비율 유지·Lanczos)·**JPEG 품질 82**·progressive·optimize·**EXIF 제거**·ICC 없음으로 생성. `13216448` 씨름(CC BY 4.0) 1329×1600·509,980 B, `13216263` 초충도(CC BY 4.0) 1378×1600·522,689 B, `13364846` 인왕제색도(자유이용 만료) 1600×929·321,852 B, `13216329` 귀시도(자유이용 만료) 1600×1384·496,385 B, `13363976` 경주의 산곡에서(자유이용 만료) 1600×1096·453,483 B — 합계 2,304,389 B(원본 40,884,807 B 의 약 5.6%). 원본 URL·이용 조건·출처 표기 문구·변경 표시·원본/파생본 SHA-256·CC BY 4.0 두 점의 데이터 표기(`source.*`·`image.credit`·`story.references`)는 `SEASON2_LINEUP.md` §3. 12/30 데이터 주입 때 `raw.githubusercontent.com/yunsumin94/daily-art-data/<머지 커밋 40자리 SHA>/images/gongu/<wrtSn>/full.jpg` 로 커밋 SHA 고정(브랜치 경로 금지)
- **`ios/docs/CURATION_GUIDE.md`** — §0.1 에 확정 라인업 요약(배분·한국 14점·소장처)과 `SEASON2_LINEUP.md` 링크, 12/28 일정 "완료". §1.4 에 **Met Collection API 함정**(`/public/collection/v1/search` 410 폐기(2026-10-01), `/public/collection/v1.1/search` `isPublicDomain=true` 필터에서도 개별 조회 `isPublicDomain=false` 섞임 — 실측 6건 중 3건 286768·270042·267841, **개별 `objects/{id}` 응답의 `isPublicDomain == true` 재확인 필수**)과 공유마당 경로 규칙 `images/gongu/<wrtSn>/full.jpg` 명시. Met 표 행에 "검색 필터를 믿지 말고 개별 조회 재확인" 반영
- **연령 등급 문서 정정 (`ios/APP_STORE.md` §9·`ios/README.md` §6·`ios/docs/POLICIES_AND_SECURITY.md` §4.3·§7.2)** — 사실과 다르던 「시즌 1 30점에는 누드·폭력 묘사가 없다」·「권장 **4+**」·「시즌 2 누드가 나오면 **13+** 로 상향」 문구 삭제. 등급을 **미정**으로 두고 "**예술 누드가 곧바로 13+ 등급이라는 단정은 불가** — 등급은 App Store Connect **현행 연령 등급 설문**과 Apple 심사 기준으로 결정" 원칙 반영. `APP_STORE.md` §9.1 **민감 작품 목록**(실제 데이터·시즌 2 확정 초안 이미지 기준 — 시즌 1 `met-204812` 우골리노 · `met-191811` 생각하는 사람 · `met-208018` 푸토 / 시즌 2 `met-436839` 라 투르 · `met-204758` 카노바 페르세우스 · `cleveland-1946.354` 생고댕 디아나 · `cleveland-1942.51` 잠든 엔디미온)과 §9.2 **연령 등급 설문 검토 상태**(문서 정정 완료 · 실측 완료 · 설문 응답 미완료 · 설문 뒤 3개 문서 표기 일치). 보수적 교체 후보(`cleveland-1959.42`·`cleveland-1961.48`·`cleveland-1966.30`) 메모
- **`ios/tools/validate_project.py`** — `check_season2_lineup_and_gongu_assets()` 신설: `SEASON2_LINEUP.md` 의 30칸(NO. 31~60 · 날짜)·배분·한국 14점·소장처·Met API 함정·CC BY 4.0 요건, `images/gongu/<wrtSn>/full.jpg` 5개의 존재·JPEG·긴 변 1,600px 이하·EXIF 없음·바이트/해상도/SHA-256 일치와 문서 기록 일치. `check_age_rating_review_guard()` 신설: "누드 있으면 13+" 강제가 아니라 `APP_STORE.md` §9 의 「민감 작품 목록」·「연령 등급 설문 검토 상태」·7개 artwork_id·단정 금지 원칙과 README·POLICIES 의 같은 표기가 빠지거나 옛 문구가 되살아나면 실패(시즌 1 민감 작품은 `daily-art.json` 실물과 대조). 변이 검사 13/13 검출·원복 후 기준선 통과(`evidence/dailyart_20261228_validator_checks.txt`)

### 문서 — 시즌 2 이어붙이기 기준 현행화 + 열린 위젯 프리뷰 출시 문서·방침 정정 (2026-12-27)

2026-12-27 데일리 디벨롭 승인(1번 시즌 2 30점 12/30 주입 + 위젯 `NO. 31~60` 이어가기 / 2번 PR #26·#27 열린 위젯 프리뷰 뒤 출시 문서·스크린샷 6장 구성) 반영.
문구·문서·정적 검증 가드만 바뀌었고 **`daily-art.json`·`daily-art.json.sig`·`.github/workflows/` 변경 없음(재서명 없음)** · **위젯 코드 변경 0**.

- **`ios/docs/CURATION_GUIDE.md`** — §0.1 신설: 시즌 2(2027-01-02~01-31)는 기존 시즌 1 30점을 보존하고 30점을 더하는 **이어붙이기**(총 60점, `range` 2026-12-03~2027-01-31, 위젯 `NO. 31~60` 이어가기 · 위젯 코드 변경 0)로 확정. 12/27 배분 확정 → 12/28 수집·권리표·공유마당 1,600px 파생본 커밋 → 12/29 스토리·사료 대조 → 12/30 60점 주입·재서명·fixture 복사·`validate_project.py`·PR → 12/31 머지·실기 → 1/2 개막 일정과 Claire-GPT-Agent 검토 체크리스트(기존 30점 원본 대조 · 날짜 연속·중복 · 40자리 SHA 2단계 커밋 · `ccby_attribution_problems` · `generated_at` · 공개키 · 릴리스 서명 검증). §1.5·§3.2 JSON 예시(60점)·§3.4 시즌 경계·§4 체크리스트 1·18·§5 현행화
- **`ios/APP_STORE.md`** — §4 위젯 설명·What's New 에 "카드를 뽑으면 위젯이 봉투 대신 오늘 작품을 비율 그대로 + 작은 제목(문학은 발췌)" 한 줄. 스크린샷을 **6장**으로 확장(① 봉투 · ⑥ 열린 프리뷰), §7.1·§7.2·§7.3 촬영 순서를 "① 봉투를 뽑기 전에 → ② 오늘의 카드 → 뽑은 뒤 ③ 액자 → … → ⑥ 홈 화면 위젯 열린 프리뷰"로 정정(모순 제거). §7.5·§7.6·§11 장수 현행화
- **`docs/index.html`** — 위젯 FAQ "앱을 한 번 열어 주시면 갱신"을 "카드를 뽑아 작품이 도착하면 오늘 작품 프리뷰로 바뀌고, 다음 날 자정 다시 봉투"로 정정(푸터 갱신일 12/27)
- **`docs/privacy.html` §2·English summary, `ios/PRIVACY.md` §2** — 기기 내 저장 목록에 위젯 미니멀 프리뷰 이미지(`Library/Caches/dailyart/widget_previews/{day}.jpg`, App Group 컨테이너 · 오늘 카드를 뽑아 작품이 도착했을 때만 · 긴 변 900px 이하·300KB 이하 JPEG 한 장 · 하루치 1개 · 새 날짜 저장 시 이전 파일 삭제 · iCloud/iTunes 백업에서 제외 · 문학은 이미지 없이 발췌 글) 추가, 방침 최종 갱신일 2026-12-27
- **`ios/docs/POLICIES_AND_SECURITY.md` §3.5·§5·§7.2** — 시즌 2 이어붙이기 확정 반영, 기기 내 저장·삭제 행에 위젯 프리뷰 추가, 제출물 스크린샷 6장
- **`ios/README.md`** — 데이터 표에 위젯 프리뷰 행, 스크린샷 6장·시즌 2 일정 갱신
- **`ios/tools/validate_project.py` `check_pages()`** — 회귀 가드: index FAQ 카드 뽑기 안내(옛 문구 금지) · privacy.html·PRIVACY.md 위젯 프리뷰 저장 안내 5항목 · APP_STORE 열린 프리뷰·6장·촬영 순서(옛 '5장' 금지) · CURATION_GUIDE 이어붙이기 기준(옛 단독 range 금지)

### 수정 — 위젯 열린 작품 프리뷰 비율 맞춤(잘림 제거) (2026-12-26, 「보름달」 홈 화면 제보)

오늘의 Large 위젯에 「보름달」(`aic-60126`, 가로로 긴 입체사진)이 `scaledToFill` 로 채워지면서 두 달이 좌우에서 잘리고
`FULL M` 도 끊겨 보였습니다. 사용자 요청 "이게 가로가 긴 작품음 가로너비가 fit 되게 세로가 긴작품은 세로가 fit되게 몰라?"에 따라
열린 작품 프리뷰를 **절대 자르지 않고 비율 그대로 맞추는**(`scaledToFit`) 구성으로 바꿨습니다.
**`daily-art.json`·`daily-art.json.sig` 변경 없음(재서명 없음)**, `.github/workflows/`·`ios/project.yml` 변경 없음.
1안 봉투(`HoyWidgetCard`)·문학 카드(`WidgetExcerpt` 발췌·… 말줄임)·iOS 18 색조(`HoyTintedCard`)는 그대로입니다.

- **위젯 (`DailyMasterpieceWidget.swift` · `HoyOpenedCard.artworkPreview`)** — `scaledToFill` + `clipped` 를
  `scaledToFit` 으로 바꿔 가로로 긴 작품은 가로 너비에, 세로로 긴 작품은 남은 높이에 맞춥니다. 남는 자리는 문학 카드와 같은
  코튼지 한 장(`Palette.hoyCard`, 컨테이너 배경도 `openedPaperFill` 로 `hoyCard`)이고, 그림 둘레에만 작은 여백
  (`artworkInset` Small 8 · Medium 12 · Large 14)을 둬 둥근 모서리와 부딪히지 않게 합니다. 하단 어두운 그라데이션
  (`scrimFraction`·`scrimOpacity`)과 사진 위 흰 글씨·그림자는 제거하고, 제목은 그림 아래 코튼지 위에
  `Palette.hoyInkSoft` 세리프 · `lineLimit(1)` · `.truncationMode(.tail)` 로 둡니다(그림–제목 간격 `artworkTitleSpacing` 4/7/10)
- **정적 검증 (`ios/tools/validate_project.py`)** — `check_widget_design` 에서 하단 그라데이션 검사를 빼고 `.scaledToFit()` 검사를 추가.
  `HoyOpenedCard` 구간에 `scaledToFill`·`LinearGradient`/`scrim*`·`Color.white` 가 다시 들어오면 실패하고, 그림·문학이 모두
  `Palette.hoyCard` 바탕을 쓰는지, 제목 색이 `Palette.hoyInkSoft` 인지 확인합니다
- **문서** — `DESIGN_SYSTEM.md` §6.5(치수·그림 규칙) · `ARCHITECTURE.md` §3.7 · `ios/README.md` 위젯 절 · `WidgetPreviewStore.swift` 주석 현행화

### 추가 — 위젯 열린 상태 미니멀 프리뷰 (2026-12-26, 사진 홈 화면 제보 → 선택 카드 `✨ 미니멀`)

오늘의 카드를 뽑은 뒤에도 홈 화면 위젯이 봉투(`A new piece has arrived / 오늘의 사진 한 장이 도착했어요.`)
그대로라 작품을 다시 보려면 앱을 열어야 했습니다. 이제 그날 하루 동안 위젯이 봉투 대신 오늘 작품을
최소한으로 보여 줍니다 — 사용자가 고른 `✨ 미니멀 — 작품 사진이 카드 꽉 차게 + 하단에 작게 제목만`.
아직 안 뽑았거나 준비 중이거나 보여 줄 그림·발췌가 없으면 1안 오리지널 봉투는 한 픽셀도 바뀌지 않았습니다.
**`daily-art.json`·`daily-art.json.sig` 변경 없음(재서명 없음)**, `.github/workflows/ios-ci.yml` 변경 없음.

- **열림 판정(`Shared/WidgetPreviewStore.swift`)** — `isOpened(drawnDay:dayKey:pending:now:)` = `drawnDay == dayKey` 이고
  준비 중(`pending`)이 아니며 그 날짜가 지금(KST) 오늘일 때만. `drawnDay` 는 날짜 키 하나라 다음 날 자정(KST)에
  저절로 봉투로 돌아갑니다. `openedPreviewKind` 가 `sealed` / `artwork` / `literature` 를 가르고,
  그림·발췌가 없으면 `.sealed`(봉투)로 되돌립니다
- **App Group 프리뷰 저장소(`Shared/WidgetPreviewStore.swift`)** — `Library/Caches/dailyart/widget_previews/{day}.jpg`
  (백업 제외). 앱이 이미 받아 둔 그림을 긴 변 900px 이하·JPEG 0.82(300KB 를 넘으면 0.72·0.62·0.5 로 낮춤)·300KB 상한으로
  저장하고 새 날짜를 저장할 때 지난 날짜 `.jpg` 를 지워 하루치만 남깁니다. 위젯은 ImageIO 썸네일로만 읽고
  `URLSession`·이미지 로더를 쓰지 않습니다(위젯 네트워크 0회 원칙 그대로)
- **문학 발췌(`Shared/WidgetExcerpt.swift`)** — `text_excerpt` 앞 1~2줄(빈 줄 건너뛰고 줄바꿈 유지, 한 줄이 길면 120자에서 `…`).
  위젯 `Text` 는 글자를 억지로 줄이지 않고 `lineLimit`(Small 3·Medium 3·Large 5)·`.truncationMode(.tail)` 로 말줄임합니다 —
  2026-12-26 사용자 지침 "문학같은건 길면 말줄임되게" 반영. 제목도 모든 장르에서 `lineLimit(1)` + `.truncationMode(.tail)`
- **위젯 (`DailyMasterpieceWidget.swift`)** — `HoyFullColorCard` 가 `showsOpenedPreview` 로 봉투(`HoyWidgetCard`)와
  `HoyOpenedCard` 를 가릅니다. 회화·사진·조각은 `scaledToFill`+`clipped` 로 꽉 채우고 아래 36% 어두운 그라데이션
  (`Color.clear` → `Color.black.opacity(0.58)`) 위에 `Color.white.opacity(0.94)` 제목만(스트라이프·테이프·코튼지 테두리 없음).
  문학은 코튼지 한 장(`Palette.hoyCard`)에 발췌를 가운데 두고 아래에 `Palette.hoyInkSoft` 제목만. iOS 18 색조
  `HoyTintedCard` 는 열렸을 때 Canvas 없이 제목만 깔끔하게 보여 줍니다(봉투 색조 레이아웃 그대로)
- **앱 훅 (`WidgetPreviewSync.swift` 신설)** — `DailyArtModel.markDrawn` → `markOpened`(카드를 뽑은 순간 이미 받아 둔 이미지로
  프리뷰 저장, 문학은 글만으로 열림), `ArtworkImageView.onLoaded` → `ContentView` 액자가 `cacheIfOpened`(카드를 뽑기 전에
  그림이 먼저 도착해 있던 경우에도 한 번 저장)를 부르고 새로 쓸 때만 `WidgetCenter.shared.reloadAllTimelines()`.
  `ArtworkImageLoader.cachedImage(for:)` 는 메모리 → 디스크 캐시만 보고 네트워크를 쓰지 않습니다
- **접근성(`Shared/WidgetAccessibility.swift`)** — 열린 상태 `openedLabel(title:genre:)` — `하루 한 점. 회화 「별이 빛나는 밤」.`
  (제목·장르만, 제목이 비면 도착 안내로 폴백). 봉투 VoiceOver 문구·힌트는 그대로
- **정적 검증 (`ios/tools/validate_project.py`)** — `check_widget_design` 의 "`entry.title` 금지" 를 봉투 한정으로 좁히고,
  `check_opened_widget_preview()` 신설: 저장소 제약(900px·0.82·300KB·하루치 정리·`isOpened`·`openedPreviewKind`),
  `WidgetExcerpt`(2줄·120자·…), `openedLabel`, `WidgetPreviewSync`·`markDrawn`·`onLoaded` 배선, 위젯 열린 프리뷰 요소·
  말줄임 3곳 이상, 봉투에 제목·이미지 0건·위젯 `URLSession` 0건. README·ARCHITECTURE·DESIGN_SYSTEM·BUSINESS_LOGIC 현행화
- **테스트** — `WidgetPreviewStoreTests`(열림 판정·프리뷰 저장/축소/용량/정리/폴백, 임시 폴더 격리),
  `WidgetExcerptTests`(앞 1~2줄·공백 줄·120자 …·번들 문학 전 항목), `WidgetAccessibilityTests` 에 열린 상태 라벨 추가

### 수정 — 시즌 2 대비 CC BY 4.0 표기·변경 표시 보강 + 개인정보 처리방침 네트워크 절 정정 (2026-12-26, 12/26 제안 1·2)

12/11 확정 시즌 2 한국 5점 중 김홍도 「씨름」의 공유마당 이미지가 **CC BY 4.0**(출처 표시 + 변경 시 표시)인데도
앱 정보 시트·스토어 설명·지원 페이지·큐레이션 가이드는 "퍼블릭 도메인(PD/CC0)"만 적고 있었고,
`docs/privacy.html`·`ios/PRIVACY.md` 의 네트워크 절은 12/25 AIC 6점 이미지 자체 호스팅 이후와 어긋났습니다.
GPT 합의(ⓑ + 변경 표시)대로 문서·앱 문구·정적 검증만 고쳤습니다(데이터 JSON·서명 변경 없음).

- **`InfoSheetView.swift` `작품의 권리`** — `CC BY 4.0` 항목 추가: `출처 표시(변경 시 함께 표시)`가 조건이고 바꾼 내용(예: 원본을 긴 변 1,600px로 축소)을 작품 상세에 함께 표기한다는 설명. `출처 표기` 위치에 `한국저작권위원회 공유마당` 추가
- **"모두 PD/CC0" 문구 정정** — `APP_STORE.md` 설명·심사 메모, `docs/index.html` About, `POLICIES_AND_SECURITY.md` §4.1~4.3·§7.2, `ios/README.md` §3·§5·§6 를 `PD · CC0 · CC BY 4.0 · 공공누리 제1유형` 으로. CC BY 4.0 은 출처·변경 표시, 크롭·색보정 허용 범위(제1유형·CC0·CC BY 4.0)에도 반영
- **`CURATION_GUIDE.md` §1.3·§1.4·§3.1** — 라이선스 우선순위 표에 **CC BY 4.0** 행(조건: 출처 표시 + 변경 표시, 변경·상업 이용 가능), §1.4 공유마당 행에 `CC BY 4.0` 추가. CC BY 4.0 표시 규칙 표 추가: 작품명·작가(`title`·`creator` → 명판 `PlacardView`) / 제공처·원본 페이지 링크(`source.provider`·`source.object_url`·`story.references` → `ContentView.sources`) / `CC BY 4.0`·라이선스 링크(`source.license`·`source.image_license`·`source.image_rights_url`·`references` → `licenseText`·참고 링크·`InfoSheetView.rights`) / 변경 여부(`image.credit` 예: `원본 이미지를 긴 변 1,600px로 축소`)
- **`validate_project.py`** — `ccby_attribution_problems()` 추가: `source.license`·`source.image_license` 에 `CC BY 4.0` 이 있는 작품에만 제공처·`object_url`·라이선스 링크(`image_rights_url`)·`image.credit` 의 `CC BY 4.0` 과 변경 표시·`references` 의 라이선스 링크와 원본 페이지 링크를 검사. `check_info_sheet()` 에 `CC BY 4.0` 항목·조건 문구 가드, `check_pages()` 에 `docs/index.html`·`APP_STORE.md` 의 CC BY 4.0·공공누리 제1유형 문구와 옛 `PD/CC0` 금지 가드, `docs/privacy.html`·`ios/PRIVACY.md` 의 이미지 GitHub 자체 호스팅 문구·호스트·영문 요약 가드 추가. 기존 시즌 1 30점은 그대로 통과(경고 0)
- **개인정보 처리방침 네트워크 절** — `docs/privacy.html` §3·English summary 와 `ios/PRIVACY.md` §3: 작품 이미지가 소장처 서버(The Met, Art Institute of Chicago, Wikimedia 등) 주소 또는 **공개 GitHub 저장소(`raw.githubusercontent.com/yunsumin94/daily-art-data`)의 이미지 파일**이고 일부 작품 이미지는 그 저장소에서 제공된다고 명시. 출처 링크는 외부 사이트로 열림, 각 서버 처리 방식은 해당 기관(또는 GitHub) 정책. **최종 갱신일 2026-12-12 → 2026-12-26**(`docs/index.html` 푸터 포함)
- **`ios/README.md` 체크리스트 4번·`APP_STORE.md` 심사 메모·`POLICIES_AND_SECURITY.md` §5** — 네트워크 `② 작품 이미지(소장처 서버 또는 공개 GitHub 저장소 raw.githubusercontent.com)`, 심사 메모에 이미지 GitHub 경로 한 줄 추가. App Store 개인정보 라벨은 수집 0 이라 "데이터를 수집하지 않음" 그대로
- **데이터·서명** — `daily-art.json`·`daily-art.json.sig` 변경 없음(151,540 B 그대로, 재서명 없음), Swift 화면 동작 변경은 정보 시트 문구 1항목뿐. 테스트 119건 그대로

### 수정 — AIC 6점 이미지 자체 호스팅(SHA 고정 URL) (2026-12-25)

`www.artic.edu` 앞 Cloudflare WAF 가 비브라우저 요청에 `HTTP 403` 을 돌려줘 iPhone 실기에서 AIC 6점
이미지가 `이미지를 불러오지 못했어요`로 실패했습니다(12/24 「루브시엔의 눈」, `다시 시도`도 동일).
AIC CC0 퍼블릭 도메인 6점의 이미지를 저장소 자체 호스팅으로 옮겼습니다(화면·Swift 코드 변경 없음).

- **이미지 18개 추가** — `images/artic/<IIIF image id>/{full,thumbnail,fallback}.jpg` = AIC IIIF 가 내주는
  1200 / 600 / 843px JPEG(EXIF 없음, 최대 624 KB, 합계 3.6 MB). 대상은 12/04 「플래티런 빌딩」, 12/06 「녹턴」,
  12/24 「루브시엔의 눈」, 12/26 「보름달」, 12/29 「구름 낀 하늘, 지중해」, 12/30 「밀더미 — 노을, 눈」
- **`daily-art.json` 이미지 URL** — 6점 `image.full`·`thumbnail`·`fallback` 을
  `https://raw.githubusercontent.com/yunsumin94/daily-art-data/08bb29deac39d916439808b3c0070527553a9019/images/artic/<id>/…`
  로 교체(40자리 커밋 SHA 고정, 이미지 커밋이 `main` 계보에 영구 보존됨). 12/04·12/06 의 Wikimedia Commons `fallback` 도 자체 호스팅 843px 로 통일
- **데이터** — `generated_at` 2026-12-25T11:08:00 → `2026-12-25T21:05:00+09:00`, 루트·`ios/Shared` 동일 바이트(151,540 B), `daily-art.json.sig`·테스트 픽스처 재서명
- **문서** — `CURATION_GUIDE.md` 자체 호스팅 절에 AIC IIIF 1200/600/843px 경로·커밋 SHA 고정 규칙 추가

### 수정 — 시즌 2 대비 날짜·범위 검증기 보강 + 연말 3점 참고 링크·판본 표기 (2026-12-25, 12/25 제안 1·2)

12/24 실측에서 `day` 역순·빈 날·`range` 불일치 데이터가 검증을 그대로 통과하는 공백이 있었고, 연말 3점(12/28·12/31·1/1)에는
404 참고 링크·제작자 누락·판본 표기 오차·반쪽짜리 페이지 링크가 남아 있었습니다. GPT 합의 ⓑ 최소 수정으로 반영했습니다(화면 코드·데이터 본문 변경 없음).

- **`validate_project.py`** — `check_dataset()` 에 날짜·범위 오류 검사 추가: 입력 순서 기준 `day` 엄격 오름차순(역순 거부), 하루씩 연속(빈 날 거부), `range.start`/`range.end` 가 첫·마지막 `day` 와 정확히 일치. 작품 수 경고는 시즌 2 이어 붙이기(60점)에서 오해 없게 문구 정리. 존재하지 않는 날짜(예: 2026-02-30)도 오류
- **`RemoteFetcher.swift` `DatasetValidator.validate`** — 같은 세 가지 검사를 `day_order_…`·`day_gap_…`·`range_mismatch` 사유로 추가. 자동 정렬 사본은 만들지 않고 잘못된 데이터를 거부하며, 그때 앱은 마지막 정상 캐시 데이터를 유지(기존 동작 그대로)
- **테스트** — `RemotePolicyTests` 의 `DatasetValidationTests` 에 역순·빈 날·`range` 불일치 거부와 60점 연속 시즌 통과 4건 추가 (115 → 119)
- **12/28 「시간의 신이 있는 시계」(`met-208018`)** — 404 였던 참고 링크를 V&A `Auguste Rodin: production techniques`(HTTP 200, 카리에르-벨뢰즈 작업실 1864–70 서술)로 교체하고 라벨도 새 문서 제목에 맞춤. `story.facts` 제작자에 Met 레코드의 시계 제작자 **Cartier** 누락을 채워 `까르띠에(Cartier)`·`뱅상티 에 시(Vincenti et Cie)`·`게레 형제(Guéret Frères)` 로마자 병기
- **12/31 「울려라, 거친 종이여」(`wikisource-tennyson-bells`)** — `text_excerpt` 는 유지하고 `source.verification` 을 실제 대조 결과에 맞게 정정: 1850년 초판 Canto CIV와 구두점 2곳(1연 `Ring out wild bells…` · 7연 `…foul disease,`)이 다르고, 데이터 본문은 Victorian Web CVI·kalliope.org CVI 와 일치하며 Poetry Foundation 106 은 3연 1행·5연 3행 끝 쉼표 2곳이 다름. `extras.source_edition` 에 "본문 구두점은 현대 표기" 명시
- **1/1 「한 해는 봄에 있고」(`wikisource-browning-spring`)** — 참고 링크 `Pippa Passes/Introduction` → 제1막 `Pippa Passes/I` 로 교체(노래가 있는 곳), 1910년판 원문 링크를 p. 20(`djvu/28`)·p. 21(`djvu/29`) 두 개로 나눠 pp. 20–21 전체를 확인할 수 있게 함. `source.verification` 갱신
- **데이터** — `generated_at` 2026-12-24T10:26:23 → 2026-12-25T11:08:00, `daily-art.json`·`ios/Shared/daily-art.json` 동일 바이트, `daily-art.json.sig`·테스트 픽스처 재서명
- **문서** — `CURATION_GUIDE.md`·`ARCHITECTURE.md`·`BUSINESS_LOGIC.md`·`ios/README.md` 의 검증 규칙 현행화

### 수정 — AIC 4점 `api_record` 404·「루브시엔의 눈」 사조 정정·검증기 추가 + 「황량한 한겨울」 판본 표기 정정 (2026-12-24, 12/24 제안 1·2)

12/7 에 추가한 AIC 4점의 `source.api_record` 끝에 슬러그가 붙어 전부 404였고, 「루브시엔의 눈」의 사조는
"인상주의 이전 (프루아사르 풍)"으로 적혀 있었습니다. 「황량한 한겨울」은 1904년 판본 본문을 1872년 초판과
동일하다고 적고 있었습니다. 모두 GPT 합의 ⓑ 최소 수정으로 반영했습니다(화면 코드 변경 없음).

- **AIC `api_record` 4점(12/24·12/26·12/29·12/30)** — `/api/v1/artworks/{id}/{slug}` → **`/api/v1/artworks/{id}`** (슬러그 제거, AIC API 는 슬러그가 붙으면 404). 네 점 모두 `GET 200` 확인, 데이터셋 `api_record` 22개 전수 `200`
- **「루브시엔의 눈」 사조** — `extras.style` 을 `인상주의 이전 (프루아사르 풍)` → **`인상주의`**(AIC `style_title` Impressionism). `date_start`/`date_end` 는 1870/1870 현행 유지(GPT 합의)
- **`validate_project.py`** — `check_dataset()` 에 `source.api_record` 형식·ID 일치 검사 추가(`api_record_error`): https URL 형식, `aic-…` 은 `https://api.artic.edu/api/v1/artworks/{숫자 id}`, `met-…` 은 `https://collectionapi.metmuseum.org/public/collection/v1/objects/{숫자 id}` 와 정확히 일치. 주소 형식 검사이며 실제 응답 200 을 보장하지 않음(네트워크 확인과 구분)을 주석에 명시
- **「황량한 한겨울」 판본 표기(1904년 판본 본문 유지)** — `source.verification` 의 "Scribner's 1872년 1월 초판과 동일" 삭제, 위키문헌 본문이 1904년 《The Poetical Works of Christina Georgina Rossetti》 제426편 'A Christmas Carol'(p. 246) 판본임을 명시. `extras.source_edition` 을 같은 1904년 판본으로 정정. `story.facts` 에 1875년 시집 《Goblin Market, The Prince's Progress and Other Poems》(Macmillan) 첫 단행본 수록과 1904년 전집의 'A Christmas Carol' 제목, 'In the Bleak Midwinter' 는 첫 구절에서 굳어진 통칭임을 반영. `date_display` → `1872년 1월 《스크라이브너스 먼슬리》 초판 발표`. `text_excerpt`·`translation_excerpt`·`body` 는 그대로
- **데이터** — `generated_at` 2026-12-24T08:33:36 → 2026-12-24T10:26:23, `daily-art.json`·`ios/Shared/daily-art.json` 동일 바이트(149,559 B) · `daily-art.json.sig`·테스트 픽스처 재서명
- **문서** — `ios/docs/CURATION_GUIDE.md`(api_record 정식 주소 규칙)
- **테스트** — 화면·Swift 코드 변경 없음(115건 그대로)

### 수정 — 이미지 실패 `다시 시도`·동작 줄이기 + 「동백꽃」 발췌 표기·문학 도착 문구 (2026-12-24, 12/20 제안 1 · 12/21 제안 1·2)

이미지를 끝내 받지 못한 화면에는 다시 불러올 방법이 없었고, 「동백꽃」은 앞 두 문단(258자, 전문의 3.6%)만
담으면서 화면·공유문 제목이 '원문'·'시 전문'으로 보였습니다. 문학 도착 문구도 모든 글을 '시 한 편'이라 불렀습니다.
세 가지 모두 GPT 합의 ⓑ 최소 수정으로 반영했습니다.

- **`다시 시도` 버튼** — `ArtworkImageView` 가 재시도 횟수를 `.task(id:)` 키(`loadTaskKey(image:retryCount:)`)에
  합쳐, `ImageFailureView(onRetry:)` 의 버튼을 누르면 로딩 화면으로 돌아가 다시 불러옵니다(누르는 즉시 버튼이
  사라져 중복 탭 차단). 실패는 캐시에 남지 않으므로 재시도는 실제 요청을 다시 보냅니다
- **실패 이유 두 갈래** — `ArtworkImageLoader.loadImage(for:)` 가 `Result<UIImage, ImageLoadFailureReason>` 를
  돌려주고, `URLError` 의 오프라인 코드(notConnectedToInternet·networkConnectionLost·dataNotAllowed·
  internationalRoamingOff)는 `오프라인`, 나머지(타임아웃·비200·용량·디코드·리다이렉트 차단 등)는 `그 외` 로 안내합니다
- **동작 줄이기** — `PlateLoadingView` 의 숨 쉬는 반복 애니메이션과 `CardDeckReveal` 드래그 복귀 스프링이
  `accessibilityReduceMotion` 을 따릅니다. 라이트박스(`ArtworkLightbox`) 이미지에 작품 제목 `accessibilityLabel`·`.isImage`
- **「동백꽃」 발췌 표기** — `extras.text_excerpt` 에서 빠졌던 괄호 29자
  (`(은 대강이가 크고 똑 오소리같이 실팍하게 생긴 놈)`)를 복원하고 끝에 중략(`…`)을 붙여 258자로 정리,
  `text_note` 는 "앞 두 문단 발췌"임을 명시. `extras.excerpt_label` 새 필드(`동백꽃 발췌`)를 두고
  `ArtworkEntry.excerptHeading` 이 화면(`ContentView`)·공유문(`ArtworkShareText`)의 본문 제목을 함께 만들어
  「원문 · 동백꽃」 대신 「동백꽃 발췌」로 보입니다. 원제(`original_title`)는 카탈로그 '원제' 행을 위해 그대로 '동백꽃'
- **문학 도착 문구** — `Genre.arrivalMain` `.literature` 를 `오늘의 시 한 편이 도착했어요.` → **`오늘의 글 한 편이 도착했어요.`**
  로 통일(카드 뒷면·위젯 2곳·VoiceOver 라벨 자동 반영). 본문 제목 기본값도 `시 전문` → 중립 `본문`
- **데이터** — `generated_at` 2026-12-22T08:37:14 → 2026-12-24T08:33:36, `daily-art.json`·`ios/Shared/daily-art.json` 동일 바이트 ·
  `daily-art.json.sig`·테스트 픽스처 재서명. `RemoteFetcher` 검증에 `excerpt_label` 길이 상한 추가
- **정적 검증** — `check_image_recovery_and_literature_copy()` 신설(재시도 키·실패 이유·동작 줄이기·라이트박스 라벨·
  문학 도착 문구·`excerpt_label`·「동백꽃」 복원·옛 문구 0건), `SWIFT_EXTRA_KEYS` 에 `excerpt_label`
- **문서** — `ios/README.md`·`ARCHITECTURE.md`·`BUSINESS_LOGIC.md`·`DESIGN_SYSTEM.md`
- **테스트** — `ArtworkImageFailureTests` 4건(URLError 매핑·대표 이유 합산·두 갈래 문구·재시도 키),
  `ArtworkShareTextTests` 발췌 라벨·중립 `본문`·번들 「동백꽃」 3건, `WidgetAccessibilityTests` 문학 문구 갱신 (108 → 115)

### 수정 — Met 이미지 리다이렉트 홉 허용 + 마지막 날 푸터 중립화 (2026-12-23, 12/23 데일리 디벨롭 제안 1·2)

12/22 에 머지한 리다이렉트 홉 가드가 Met 이미지 15점(시즌 1의 절반)을 전부 차단할 수 있게 됐고,
시즌 2 30점을 이어 붙이면 1/31 푸터에 '시즌 1'이 남는 문제가 있었습니다. 두 가지 모두 최소 수정(ⓑ)으로 반영했습니다.

- **`images2.metmuseum.org` 허용목록 추가(7→8곳)** — Met 이미지는 `images.metmuseum.org` → 302 → `images2.metmuseum.org/CRDImages/…` 로 넘어갑니다(2026-12-23 실측, 45 URL 전부).
  두 Met 이미지 호스트(`images`·`images2`) 모두 호스트 전체가 아니라 HTTPS + `/CRDImages/` 경로 아래만 통과합니다(`URLLinkPolicy.metImagePathPrefix`, `metImageHosts`). 리다이렉트 홉 검사는 그대로 유지하며 데이터셋 URL은 바꾸지 않았습니다(재서명 없음)
- **`validate_project.py`** — `check_image_hosts()` 에 Met `/CRDImages/` 경로 가드 추가, `check_image_redirect_guard()` 에 Met 호스트·경로 접두어·경로 가드 검사 추가, `check_constants()` 에 `이번 시즌의 마지막 작품이에요 …` 문구와 `시즌 1의 마지막` 0건 검사 추가
- **마지막 날 푸터 중립화** — `ContentView.swift` `footerNote()` 의 하드코딩 `시즌 1의 마지막 작품이에요 · 지난 전시실에서 다시 만나요` → `이번 시즌의 마지막 작품이에요 · 지난 전시실에서 다시 만나요`(`FooterCopy.lastDay`). 시즌 판별 `season` 필드는 당장 추가하지 않음
- **문서** — `SECURITY.md`·`ios/README.md`·`ios/docs/POLICIES_AND_SECURITY.md`·`CURATION_GUIDE.md`·`ARCHITECTURE.md`·`BUSINESS_LOGIC.md`·`APP_STORE.md` 허용목록 8곳·Met 경로 가드·중립 푸터 반영
- **테스트** — `RemotePolicyTests` 에 Met 호스트 경로 가드·Met 리다이렉트 홉·Met 외 호스트 무영향 5건, `FooterCopyTests` 1건 추가 (102 → 108)

### 수정 — 이미지 리다이렉트 홉 가드 + Wikimedia 축소판 호스트 · 「이주민의 어머니」 표현·명판 정정 (2026-12-22, 12/22 데일리 디벨롭 제안 1·2)

12/22 「이주민의 어머니」가 시즌 1 첫 Wikimedia Commons 주 이미지로 들어오면서 두 가지가 드러났습니다.
`Special:FilePath` 가 301 로 허용목록 밖 `thumb.wikimedia.org` 에 닿았고, 본문의 '남편'은 사실 짝(짐 힐)이며
명판에 원판 치수가 두 줄에 겹쳤습니다. 두 가지 모두 최소 수정(ⓑ)으로 반영했습니다.

- **리다이렉트 홉 검사** — `ArtworkImageLoader` 세션에 `ImageRedirectGuard`(`URLSessionTaskDelegate` `willPerformHTTPRedirection`)를
  붙여 리다이렉트 홉마다 다음 주소를 `URLLinkPolicy.safeImageURL` 로 다시 검사. 허용 밖이면 `completionHandler(nil)` 로 차단하고,
  상대 `Location` 은 응답 주소 기준으로 푼다(`ImageRedirectPolicy`)
- **`thumb.wikimedia.org` 허용목록 추가(6→7곳)** — Wikimedia Commons 축소판 호스트. 호스트만 허용하지 않고 `/wikipedia/commons/thumb/`
  경로 아래만 통과한다(`URLLinkPolicy.thumbImagePathPrefix`, `raw.githubusercontent.com` 경로 가드와 같은 방식).
  `validate_project.py` `check_image_hosts()` 도 같은 경로를 강제
- **정적 검증** — `check_image_redirect_guard()` 추가(`thumbImagePathPrefix`·`willPerformHTTPRedirection`·`completionHandler(nil)`·세션 delegate 배선)
- **「이주민의 어머니」 본문·명판** — `story.body` "남편과 아들이" → "동반자 짐 힐과 아들들이"(1933년부터 함께 산 짝),
  "랭은 다섯 장을 찍었고" → "랭은 훗날 회고에서 다섯 장을 찍었다고 밝혔고"(1960년 회고 귀속). `media` 괄호의 원판 치수
  중복을 덜어 `dimensions`("원판 4 × 5인치 니트레이트 필름")가 한 번만 보이게 정리. MoMA 인화 치수는 같은 인화본인지 미확인이라 넣지 않음
- **데이터** — `generated_at` 2026-12-07T09:40 → 2026-12-22T08:37:14, `daily-art.json`·`ios/Shared/daily-art.json` 동일 바이트 · `daily-art.json.sig`·테스트 픽스처 재서명
- **문서** — `SECURITY.md`·`ios/README.md`·`docs/POLICIES_AND_SECURITY.md`·`CURATION_GUIDE.md`·`ARCHITECTURE.md`·`BUSINESS_LOGIC.md` 허용목록 7곳·리다이렉트 검사 반영
- **테스트** — `RemotePolicyTests` 에 `thumb.wikimedia.org` 경로 가드 1건 + `ImageRedirectPolicyTests` 4건 (97 → 102)

### 추가 — 비문학 명판 아래 공유 + 지난 전시실 '이전 30점 더 보기' (2026-12-19, 12/19 데일리 디벨롭 제안 1·2)

12/18 에 문학 지면에만 붙인 `공유` 버튼이 회화·사진·조각에는 없었고, 지난 전시실 '전체' 목록은 최근 30점에서
끊겼습니다. 두 가지 모두 데이터·서명은 건드리지 않고 화면과 순수 함수만으로 채웠습니다.

- **비문학 액자에도 `공유` (`ShareLink`)** — `FramedPlateView` 가 작품 번호·전체 점수(`resolved.artworkNumber`·`resolved.total`)를 받아
  명판(`PlacardView`) 바로 아래에 문학 지면과 같은 자리·같은 모양의 공유 버튼을 붙입니다. 내보내는 글은
  `ArtworkShareText.text(for:number:total:)` → 비문학은 제목·작가·연도·기법·`NO. X — Y`·출처만 요약하는 `metadataText`
- **`ArtworkShareRow`** — 문학 지면(`LiteraturePageView`)과 비문학 액자가 함께 쓰는 공유 한 줄(같은 여백·테두리·접근성 라벨)
- **지난 전시실 `이전 30점 더 보기`** — `ArtworkStore.pastEntries(..., limit: nil)` 로 상한 없는 전체 목록(`model.allPastItems`)을 받아,
  전체 과거 작품이 30점을 넘을 때만 목록 하단에 버튼을 노출합니다. 누를 때마다 30점씩 펼치고, 남은 작품이 30점보다 적으면
  남은 만큼(`이전 15점 더 보기`)만 붙이며, 다 펼치면 버튼이 사라집니다
- **안내 문구** — 30점 이하는 기존 그대로(`최근 30점.` / `지금까지 N점.`), 30점 초과는 `지금까지 45점 중 최근 30점.`,
  다 펼치면 `지금까지 45점.`
- **보존** — `pastEntries` 기본값 `pastRoomLimit`(30), `model.pastItems`(한 장 뽑기 풀), `CardDrawView` 는 그대로입니다
- **범위** — 라이트박스·이미지 첨부·`ImageRenderer` 카드 PNG·위젯·`daily-art.json`/서명 변경 없음
- **테스트** — `ArtworkStoreTests` 4건(45점·65점 페이지네이션, `limit: nil` 전체, 안내 문구) · `ArtworkShareTextTests` 2건(번들 비문학·호쿠사이 메타 공유)

### 추가 — 문학 지면의 원문·옮김 세그먼트 + 텍스트 복사 + 공유 (2026-12-18, 12/18 데일리 디벨롭 제안 1)

문학 지면은 원문 → 해설 → 옮김 → 옮긴이가 세로로 이어져 「호랑이」처럼 긴 작품은 세 화면을 넘겼습니다.
읽는 순서를 고를 수 있게 나누고, 마음에 든 구절을 그대로 가져갈 수 있게 했습니다.

- **`원문 | 한국어 옮김` 세그먼트** — 기본은 원문. 번역(`translation_excerpt`)이 없는 한국시 3점(서시·진달래꽃·동백꽃)은
  선택지를 숨기고 예전처럼 한 벌만 보여 줍니다. 지금 펼친 쪽은 밑줄·진한 잉크와 `.isSelected` 로 함께 알립니다
- **`.textSelection(.enabled)`** — 시 본문·옮김·메모·옮긴이 표기를 길게 눌러 복사·번역·낭독할 수 있습니다
- **명판 아래 `공유` (`ShareLink`, iOS 16+)** — 제목 · 작가 · 연도 · `NO. X — Y` · 원문 · (있으면) 한국어 옮김 ·
  출처/번역자 표기를 그대로 보냅니다. 감상·해설 성격의 `text_note` 는 기본 공유문에서 뺍니다(12/18 GPT 합의)
- **`Shared/ArtworkShareText.swift`** (새 파일) — 공유문은 화면과 분리한 순수 함수. 회화·사진·조각은 감상문 없이
  제목·작가·연도·기법·번호·출처만 요약합니다. 감상 카드 PNG(`ImageRenderer`) 공유는 추후 범위입니다
- **`ArtworkShareTextTests`** — 원문·옮김·번호·라이선스 포함, `text_note` 제외, 번역 없는 작품, 비문학 메타 요약 등 8건

### 접근성 — 홈 화면 위젯 VoiceOver 라벨 (2026-12-18, 12/18 데일리 디벨롭 제안 2)

1안 위젯은 글자까지 `Canvas` 로 그려 VoiceOver 에 아무것도 읽히지 않았습니다(Canvas 는 기본 접근성 요소가 없습니다).

- **`HoyWidgetCard`** — `.accessibilityElement(children: .ignore)` + `.accessibilityLabel` + `.accessibilityHint`
  (`탭하면 오늘의 작품을 엽니다`). 레이아웃·글자·Canvas 사양은 1px도 바꾸지 않았고, 히트 영역을 바꾸지 않아
  `.widgetURL` 딥링크 탭도 그대로입니다
- **`HoyTintedCard`** — 색조 모드도 스크립트 줄·문장·`NO.` 를 조각조각 읽지 않고 한 요소로 읽습니다
- **봉투 톤 유지** — 작품 제목·작가명은 라벨에 넣지 않고 도착 안내·번호·날짜만:
  `하루 한 점. 오늘의 시 한 편이 도착했어요. NO. 16 · 12월 18일.` 준비 중이면
  `하루 한 점. 오늘의 작품을 준비 중이에요. 1월 1일.`
- **`Shared/WidgetAccessibility.swift`** (새 파일) — 라벨·힌트 문구는 순수 함수. **`WidgetAccessibilityTests`** 6건
- 실기 확인 항목 — VoiceOver 낭독, `.widgetURL` 탭, iOS 18 색조 모드 렌더링

### 추가 — 앱 안의 홈 화면 위젯 안내 (2026-12-17, 12/17 데일리 디벨롭 제안 2 · GPT 리뷰 반영)

앱의 첫 화면이 위젯인데 앱 안에는 위젯 설명이 한 줄도 없었습니다. 두 자리로 나누어 안내합니다.
위젯 1안 오리지널 디자인·데이터·타임라인과 알림 정책은 건드리지 않았습니다.

- **`InfoSheetView` — `Widget · 홈 화면 위젯` 절** (④, 알림 절 앞) — 홈 화면 길게 누르기 → `＋` → “하루 한 점” →
  Small/Medium/Large, 옮기기·지우기, 알림 권한과 별개, iOS 18 색조 모드를 네 줄로. 위젯 안내에서 들어오면
  `InfoSheetView(initialSection: .widgets)` 로 이 절까지 바로 스크롤합니다(`ScrollViewReader`)
- **`WidgetGuidePrompt`** (새 파일) — 첫 카드를 뽑아 작품이 드러난 자리에서 한 번, 선택형으로 권합니다.
  `홈 화면에 위젯을 추가해 매일 한 점을 만나 보세요.` · `[위젯 추가하는 방법]` / `[괜찮아요]`
- **`WidgetGuide`** (새 파일) — `WidgetCenter.shared.getCurrentConfigurations(_:)`(**iOS 14.0+**)를
  `withCheckedContinuation` 으로 감싸 비동기 조회. 결과는 `.installed` / `.notFound` / `.unknown` 세 갈래
- **GPT 리뷰 반영 — 단정하지 않는 문구**: 빈 배열을 ‘위젯 미설치’로 단정하지 않고
  `설치된 위젯을 확인하지 못했어요.` 로 두었습니다. 조회가 실패하면(`.unknown`) 아무것도 띄우지 않습니다
- **쉽게 닫히고 다시 뜨지 않음**: 두 버튼 모두 `UserDefaults` 플래그(`dailyart.widgetGuideShown`)를 남기고,
  `WidgetGuideDecision.shouldOffer` 가 ① 안내한 적 없음 ② 위젯이 확인되지 않음 두 조건을 함께 봅니다
- **`WidgetGuideTests`** — 네 경우(빈 결과·이미 설치·조회 실패·1회 안내 뒤)와 위젯 `kind` 일치

### 접근성 — 한 장 뽑기 시트 동작 줄이기 + 핵심 화면 Dynamic Type (2026-12-17, 12/17 GPT 리뷰)

- **① `CardDrawSheet` 도 `accessibilityReduceMotion` 을 따릅니다** — 오늘의 카드(`CardDeckReveal`)만 따르고
  지난 작품 한 장 뽑기 시트는 카드가 날아가고 뒤집혔습니다. 켜져 있으면 카드 비행·뒤집기·스냅백 스프링·
  버튼 페이드 없이 곧바로 작품 앞면을 보여 줍니다(햅틱·결과는 그대로)
- **② `Typography` 가 Dynamic Type 을 따릅니다** — 이름 있는 글꼴은 `Font.custom(_, size:, relativeTo:)`,
  시스템 글꼴은 `UIFontMetrics`. 기본 `relativeTo` 는 `.body` 라 **기본 글자 크기에서는 이전과 같은 크기**입니다
- 넘침 방지 — 마스트헤드 장르/날짜는 `ViewThatFits`(한 줄에 안 들어가면 두 줄), 섹션 헤더·라벨은 줄바꿈,
  작품 정보 라벨 열(84pt)·지난 전시실 날짜/장르 열(74/40pt)은 `@ScaledMetric`. 카드 앞면·뒷면·한 장 뽑기
  무대는 고정 크기 인쇄물이라 그 안에서만 `.dynamicTypeSize(...(.xxxLarge))` 상한 + `lineLimit`·`minimumScaleFactor`
- **1안 위젯 불변** — 위젯 Canvas 는 폭에 맞춰 글자 크기를 정하는 그림 사양이므로 `DailyArtWidgetView` 에
  `.dynamicTypeSize(.large)` 로 고정했습니다(설정을 키워도 위젯 좌표가 흔들리지 않음)

### 문서 — 무료 프로비저닝 6일 갱신 런북 (2026-12-17, 12/17 데일리 디벨롭 제안 1)

- `ios/README.md` §1 「아이폰 실기」·§4 실기 체크리스트 3번 — 만료를 기다리지 말고 **6일째 되는 날**
  `cd ios && git pull origin main && xcodegen generate` 후 Xcode 에서 Run(⌘R) 로 다시 설치한다는 절차를 명확히
- `ios/docs/POLICIES_AND_SECURITY.md` §7.1 도 같은 절차
- `ios/docs/DESIGN_SYSTEM.md` §7 접근성 — Dynamic Type·동작 줄이기·넘침 방지 장치
- `ios/docs/BUSINESS_LOGIC.md` §10 홈 화면 위젯 안내(뜨는 조건 표) + §8 상태 키에 `dailyart.widgetGuideShown`
- `validate_project.py` — `check_accessibility()` 신설(시트 동작 줄이기·Dynamic Type 배선·위젯 안내 문구·
  1회 플래그·1안 위젯 글자 크기 고정)

### 수정 — 내 서랍은 30점 상한 없이 (2026-12-16, 12/16 데일리 디벨롭 제안 2 ⓐ)

지난 전시실의 “내 서랍” 탭은 `drawerEntries` 를 즐겨찾기로 다시 거른 목록이었고, 그 앞에 `pastRoomLimit`(**30**)이
먼저 적용되었습니다. 그래서 시즌이 30일을 넘기면 **최근 30점 밖으로 밀려난 날짜의 즐겨찾기가 목록과 개수에서
사라졌습니다**. 상한을 즐겨찾기 필터 뒤로 옮기고 없앴습니다.

- **`ArtworkStore.drawerEntries(in:now:favorites:)`** — 오늘까지 작품 중 즐겨찾기한 날짜만, 최신순, **상한 없음**.
  이제 오래 전에 담아 둔 작품도 내 서랍에 그대로 남고, 탭의 숫자도 담아 둔 수와 같습니다.
  미래(오늘 이후) 날짜는 즐겨찾기여도 그리지 않습니다.
- **`ArtworkStore.entriesUpToToday(in:now:)`** — 오늘까지의 모든 작품(즐겨찾기 무관, 상한 없음). 한 장 뽑기 풀이
  비었을 때의 폴백은 이걸 쓰도록 바꿈(내 서랍이 이제 즐겨찾기만 돌려주므로).
- **`pastEntries`(지난 전시실 ‘전체’)** — 설계대로 `pastRoomLimit` 30점 유지. 화면·위젯 디자인 변화 없음.
- **`DailyArtModel.drawerItems`·`PastRoomSection`** — 이미 걸러진 목록을 그대로 쓰도록 정리(중복 필터 제거).
- **`ArtworkStoreTests`** — 3종 추가: 45일 시즌에서 30점 밖 즐겨찾기가 내 서랍에 남는지(개수 포함),
  `pastEntries` 가 여전히 30점인지, 오늘 이후 날짜가 즐겨찾기여도 빠지는지. `TestData.days(endingAt:count:)` 도우미 추가.

### 수정 — PR #9 후속: 자체 호스팅 경로 제한·커밋 SHA 고정 (2026-12-16)

`raw.githubusercontent.com` 은 GitHub 모든 사용자의 저장소 파일을 내주는 호스트라 `imageHosts` 의 호스트 전체 일치만으로는 두 번째 방어선이 되지 않습니다. 이미지 허용 범위를 이 저장소(`yunsumin94/daily-art-data`)와 커밋 SHA 로 좁힙니다. 기존 30점 데이터에는 `raw.githubusercontent.com` 이미지가 0건이라 데이터 변경·마이그레이션은 없습니다.

- **`ios/Shared/Models.swift`** — `URLLinkPolicy.safeImageURL` 은 `raw.githubusercontent.com` 일 때 경로가 `/yunsumin94/daily-art-data/` 로 시작할 때만 이미지로 받습니다. 다른 사용자·저장소 경로는 거부
- **`ios/tools/validate_project.py`** — `check_image_hosts()` 에 같은 경로 접두어 규칙과 함께, `raw.githubusercontent.com` 이미지 URL 은 `/yunsumin94/daily-art-data/<40자리 커밋 SHA>/…` 만 허용합니다. `/main/` 같은 브랜치 고정 경로는 정적 검증 실패(브랜치의 파일이 바뀌면 이미 서명된 과거 데이터셋의 그림도 바뀌므로)
- **`ios/DailyMasterpieceTests/RemotePolicyTests.swift`** — 다른 저장소 URL(`someone-else/repo/main/x.jpg`)·유사 경로 거부와 커밋 SHA 고정 경로 허용 테스트 추가
- 문서 — `ios/README.md`·`SECURITY.md`·`ios/docs/POLICIES_AND_SECURITY.md`·`ios/docs/CURATION_GUIDE.md` 에 경로 접두어·SHA 고정 규칙 반영

### 수정 — 시즌 2 이미지 호스트 허용목록 + 데이터셋 호스트 가드 (2026-12-15)

시즌 2 확정 5점 중 4점(호랑이 가족도·김홍도·정선·이인성)의 이미지가 앱의 `URLLinkPolicy.imageHosts`
허용목록 밖이라 화면에 뜨지 않던 문제를 고칩니다. 사용자 화면·위젯 디자인·기존 30점 데이터는 그대로입니다.

- **`ios/Shared/Models.swift`** — `imageHosts` 에 `openaccess-cdn.clevelandart.org`(클리블랜드 미술관 Open Access CC0 CDN), `raw.githubusercontent.com`(공유마당·국립중앙박물관 자료의 1,600px 리사이즈본 자체 호스팅) 추가. 기존 4곳은 그대로
- **`ios/tools/validate_project.py`** — `check_image_hosts()` 신설. `Models.swift` 의 `imageHosts` 를 **파싱해 유일한 기준으로** 쓰고, 루트 `daily-art.json` 과 `ios/Shared/daily-art.json` 의 모든 `image.full`·`thumbnail`·`fallback` 호스트를 대조. 목록 밖 호스트·호스트 없는 URL·목록의 잘못된 표기(스킴·포트·대문자)는 정적 검증 실패
- **`ios/DailyMasterpieceTests/RemotePolicyTests.swift`** — 시즌 2 두 호스트와 실제 이미지 경로(`1997.148_print.jpg`, 1,600px 리사이즈본)가 표시 대상이 되는지, 유사 호스트(`openaccess-cdn.clevelandart.org.example.com`)·공유마당 원본·비표준 포트·`http` 는 여전히 차단되는지 테스트 2개 추가
- **실측(cURL HEAD)** — `raw.githubusercontent.com/…/main/daily-art.json` **200**(148,927 B, `text/plain`, `max-age=300`, ETag=blob SHA-256, ACAO `*`, `x-cache` MISS→HIT), `openaccess-cdn.clevelandart.org/1997.148/1997.148_print.jpg` **200**(`image/jpeg`, 1,629,071 B, `max-age=14400`, Cloudflare, `accept-ranges`·Range 206, **ACAO 없음** — 네이티브 `URLSession` 경로라 무관)
- 문서 — `ios/README.md`·`ios/docs/POLICIES_AND_SECURITY.md` 의 호스트 표, `ios/docs/CURATION_GUIDE.md` §1.4 소장처별 표와 자체 호스팅 절차 갱신

### 수정 — 한 장 뽑기 시트가 오른쪽으로 쏠리고 닫기 버튼이 잘리던 레이아웃 (2026-12-15)

- `CardDrawSheet` 의 카드 무대(`cardStage`) 프레임이 카드 폭에 `+40` 을 더한 값이라, 좌우 패딩 24 와
  합쳐 `VStack` 최소 폭이 **399pt** 가 됐습니다(iPhone 13 mini 화면 375pt). `GeometryReader` 는 자식을
  `.topLeading` 에 두므로 넘친 24pt 만큼 내용이 오른쪽으로 밀리고 X 닫기 버튼이 화면 끝에서 잘렸습니다.
- 무대 프레임을 카드 크기와 정확히 맞추고(`.frame(width: height:)`), 바깥 `ZStack` 폭·높이를 `proxy`
  크기로 고정해 어떤 기기 폭에서도 내용이 화면을 넘지 않게 했습니다. 겹친 뒷카드의 offset·회전은
  프레임 밖으로 그려지며 좌우 여백(32pt) 안에 들어옵니다. 화면 배치·동작·카피는 그대로입니다.

### 테스트 · CI — XCTest 단위 테스트 + GitHub Actions (2026-12-13)

`xcodebuild test` 로 도는 단위 테스트 타깃과 PR 마다 도는 CI 를 넣었습니다. 앱 화면·위젯 디자인과
사용자 동작은 그대로이고, 배포·서명 인증서 없이 시뮬레이터에서 돌아갑니다.

- **`ios/DailyMasterpieceTests`** (`bundle.unit-test`, 앱 타깃을 호스트로 사용, `@testable import DailyMasterpiece`) —
  네트워크·App Group 캐시를 쓰지 않는 결정적 테스트 5종
  - `DatasetSignatureTests` — 커밋된 `daily-art.json.sig` 가 앱 공개키로 번들 데이터셋 **원문 바이트**를 통과. 1비트·1바이트 변조, 필드를 고쳐 다시 쓴 JSON, 빈·손상 base64, 잘린(63B)·오서명(64B), 상한(512B) 초과 서명 파일은 모두 거부
  - `RemoteFetchPolicyTests` — 데이터셋·서명 URL 은 `https` + `raw.githubusercontent.com` 만, 자격증명·비표준 포트·프래그먼트·유사 호스트 거부
  - `RollbackGuardTests` — `generated_at` 역행은 롤백으로 거부, 동일 값은 캐시가 있으면 쓰기 생략, 파싱 불가 값 거부, `Z`/`+09:00` 표기와 무관한 시각 비교
  - `DatasetValidationTests` — 스키마 버전·작품 수·`day`/`artwork_id` 중복·길이·이미지 `https`·색상·`focal_point`
  - `ArtworkResolutionTests` — 번들 폴백이 실제로 앱 번들에 실려 검증을 통과하는지, `resolveEntry` 의 exact/before/gap/after, 과거·미래 날짜 규칙, 지난 전시실·내 서랍·앞뒤 날짜
- **`.github/workflows/ios-ci.yml`** — `main` 대상 PR·`main` 푸시에서 ① `ubuntu-latest` 정적 검증(`validate_project.py`, `cryptography` 로 서명 실검증) ② `macos-15` 에서 `xcodegen generate` → `xcodebuild test`. 실패 시 `xcodebuild-test.log`·`TestResults.xcresult` 아티팩트
- **`ios/tools/ci_destination.py`** — 시뮬레이터를 이름으로 고정하지 않고 `xcrun simctl` 로 **설치된 최신 iOS 런타임의 iPhone** 을 UDID 로 골라 목적지 문자열을 만듭니다 (Xcode 업데이트로 기기 이름이 바뀌어도 CI 가 깨지지 않음)
- **`ios/project.yml`** — 테스트 타깃·`ENABLE_TESTABILITY`(Debug)·공유 스킴 `DailyMasterpiece` 추가. XcodeGen 은 `schemes:` 에 적은 스킴만 `.xcscheme` 으로 만들기 때문에, 스킴이 없으면 Xcode 를 한 번도 열지 않은 체크아웃에서 `xcodebuild -scheme` 이 실패합니다. `SWIFT_VERSION` 은 언어 모드 값인 `5.0` 으로 정리(Xcode 빌드 시스템이 정해진 값만 받음)
- **`ios/tools/validate_project.py`** — 테스트 파일 문법(tree-sitter)·서명 픽스처가 루트 `daily-art.json.sig` 와 같은 바이트인지·테스트 타깃/공유 스킴 존재·CI 파일 존재 검사 추가

### 수정 — 지난 전시실 '다음 날짜' 링크 (2026-12-13)

- `ArtworkStore.neighbors` 의 미래 날짜 차단 조건이 인자 순서가 뒤집혀 있어, 지난 작품을 볼 때
  `다음 날짜 →` 링크가 **항상 사라졌습니다**(`dayDiff(from:to:)` 는 `to - from`). 오늘 이후 날짜만
  링크하지 않도록 바로잡았고 `ArtworkResolutionTests` 가 이 동작을 고정합니다.

### 보안 — CI 공급망 강화: Actions SHA 고정 · 의존성 고정 · Dependabot (2026-12-19)

CI 워크플로가 태그·미고정 버전에 기대지 않도록 잠갔습니다. 앱·데이터·서명 변경은 없습니다.

- **`.github/workflows/ios-ci.yml`** — 액션을 태그 대신 **커밋 SHA** 로 고정(`actions/checkout` `11d5960` v4.4.0, `actions/setup-python` `a26af69` v5.6.0, `actions/upload-artifact` `ea165f8` v4.6.2). `actions/checkout` 두 곳에 `persist-credentials: false` 를 넣어 토큰이 작업 공간에 남지 않게 했습니다
- **pip 버전 고정** — `pip==26.3.1` · `pyyaml==6.0.3` · `cryptography==50.0.2` · `cffi==2.1.1` · `pycparser==3.12` · `tree-sitter==0.27.0` · `tree-sitter-swift==0.7.4`, `--only-binary=:all:` 로 바이너리 휠만 설치합니다
- **`.github/dependabot.yml`** (새 파일) — GitHub Actions 주간(`weekly`) 갱신 PR 제안
- 문서 — `ios/README.md` GitHub Actions 절에 위 고정 내용 추가

### 예정

- 시즌 2 데이터 큐레이션·주입(2027-01-02 이후). 절차는 [`ios/docs/CURATION_GUIDE.md`](ios/docs/CURATION_GUIDE.md).
- 낭독(화면 내 TTS), 위젯 → 오늘의 카드 딥링크 세분화(`dailyart://day/...?draw=1`), iPad·가로 화면.
- Mac 빌드·아이폰 실기 확인: `ios/README.md` §4(실기 10항)·§5(심사 대비 4항)·§6(출시 전 목록).

## [1.0.0] — 2026-12-13 (미출시 · `main`)

출시 준비 단계(`main`). 이날 `main` 에는 보안 하드닝 2건, 알림 온보딩 1건, 개발자 문서 4종이 차례로 들어왔습니다.

### 보안 — P0·P1 원격 데이터 경계 (PR [#1](https://github.com/yunsumin94/daily-art-data/pull/1), 08:22 KST 머지)

앱이 원격 `daily-art.json` 을 그대로 믿던 구조에 수집·검증 경계를 넣었습니다. 사용자에게 보이는 화면·위젯 디자인은 바꾸지 않았습니다.

- **수집** — `RemoteFetchPolicy`: `https` 만, 호스트 `raw.githubusercontent.com` 고정, 자격증명·비표준 포트·프래그먼트 거부. `bytes(for:)` 스트리밍에 `Content-Length` 선확인 + 누적 **1 MiB** 상한, `ephemeral` 세션(`urlCache = nil`), 타임아웃 8초
- **외부 링크** — `URLLinkPolicy`: `safeHTTPS`(https·길이 2,048자·자격증명 거부·443 포트만), `safeImageURL`(이미지 호스트 4곳 허용목록), `isHexColor`. `ArtworkImage` 의 이중 URL 구현을 한 곳으로 통합
- **이미지** — `ImageFetchPolicy`: **12 MiB·40 MP** 상한을 디코드 전 헤더로 확인하고 ImageIO 로 **2,048 px** 다운샘플. 메모리 캐시 64 MiB, 디스크 캐시 200 MiB·오래된 순 정리·백업 제외
- **본문 링크** — `story.references[].url` 은 `URLLinkPolicy.safeHTTPS` 를 통과할 때만 `Link`, 실패하면 라벨만(`file:`·`tel:`·커스텀 스킴 차단)
- **데이터 검증 확장** — 작품 수 1~400, `artwork_id` 중복 금지, 제목·작가·재료 200자, `story.body` 10,000자, `references` 12개, 색상 `#RRGGBB`, `focal_point` 0~1 두 값, `generated_at` ISO 8601, 이미지 URL `https` 강제
- **캐시** — App Group `Library/Caches/dailyart/` 로 이동, 디렉터리·파일 백업 제외, `.atomic` + `.completeFileProtectionUntilFirstUserAuthentication`, 읽을 때도 같은 검증을 통과해야 채택(실패 시 삭제 후 번들 폴백)
- **GitHub Pages** — `docs/index.html`·`docs/privacy.html` 에 CSP(`default-src 'none'`)·`no-referrer` 추가
- **정적 검증** — `validate_project.py` 에 데이터 상한·`https` URL·루트/번들 일치, Swift 평문 `http://`·ATS 예외·토큰 패턴, Pages `<script>`·CSP 검사 추가 (659줄 추가 / 56줄 삭제)

### 보안 — P2 데이터셋 서명·롤백 방지 (PR [#2](https://github.com/yunsumin94/daily-art-data/pull/2), 08:27 KST 머지)

- **Ed25519 서명 필수** — `daily-art.json.sig`(detached 64바이트 → base64 한 줄, 512 B 상한)를 JSON **원문 바이트**에 대해 `CryptoKit.Curve25519.Signing` 으로 검증. 서명이 없거나(404·410) 틀리면 `.invalid` 로 거부하고 기존 캐시·번들 유지
- **롤백 차단** — 새 `generated_at` 이 캐시·번들의 최댓값보다 과거면 `rollback` 으로 거부, 같으면 쓰기 생략, 기준선이 기기 시계보다 1일 이상 미래면 손상으로 보고 제외. 검증 순서는 서명 → 스키마 → 롤백 → 원자적 캐시 교체
- **서명 도구** — `ios/tools/sign_dataset.py`(`keygen`·`public-key`·`sign`·`verify`·`selftest`). 개인키는 저장소 바깥에만 두고, `keygen` 은 저장소 안 경로를 거부하며 mode `0600` 을 강제
- **검증 강화** — `validate_project.py` 가 `.sig` 를 앱 공개키로 실제 검증하고, 루트/번들 바이트 일치와 개인키·PEM·`*.key` 0건을 확인 (833줄 추가 / 33줄 삭제)
- **문서** — `ios/README.md` 에 「원격 데이터 서명 (P2)」 절과 실기 체크리스트 10번, `PRIVACY.md`·`docs/privacy.html` 에 `.sig` 요청 1건 반영

### 변경 — 알림 권한 온보딩 (PR [#3](https://github.com/yunsumin94/daily-art-data/pull/3), 08:43 KST 머지)

- 앱을 켜자마자 시스템 권한 다이얼로그를 띄우던 흐름을 없애고, **오늘의 카드를 뽑아 작품이 드러난 자리**에서 한 줄로 제안합니다 — `내일 아침 7시 30분, 새 작품이 도착하면 알려드릴까요?` · `알림 받기` / `나중에`
- `didRequest` 불리언을 없애고 `NotificationPermission` 이 매번 `notificationSettings().authorizationStatus` 를 읽습니다. 시스템 다이얼로그는 `알림 받기`를 누른 순간에만
- 거부(`.denied`)면 같은 자리가 `설정에서 알림 켜기`로 바뀌고, `정보 · 출처 원칙` 시트에 `Notifications · 알림` 섹션(현재 상태·상태별 안내·설정 링크) 추가
- 이미 허용된 기기는 시작·복귀 때 조용히 07:30 예약만 갱신 (453줄 추가 / 16줄 삭제)
- 문서 동기화 — `ios/README.md` 알림 절·구조도·실기 체크리스트 5번, `ios/APP_STORE.md` 의 07:30 알림 절과 심사 메모

### 수정

- `ArtworkImageView` 의 `CGImageSourceCopyPropertiesAtIndex` 다운캐스트 경고 제거(`as? [CFString: Any]`, 동작 동일)
- 알림 온보딩 문서의 한국어 오타 수정(`뜸니다` → `뜹니다`)

### 문서 — 개발자 문서 4종 (PR [#4](https://github.com/yunsumin94/daily-art-data/pull/4), 10:08 KST 머지)

- `ios/docs/ARCHITECTURE.md`·`BUSINESS_LOGIC.md`·`DESIGN_SYSTEM.md`·`POLICIES_AND_SECURITY.md` 추가, `ios/README.md` 구조도·「문서」 표에서 연결 (1,192줄 추가)
- 이 PR 에서 `CHANGELOG.md`·`SECURITY.md`·`LICENSE`·`ios/docs/CURATION_GUIDE.md` 를 더하고, `ios/README.md` 문서 표에 큐레이션 가이드를 연결했습니다.

## [0.4.0] — 2026-12-12

### 추가

- **GitHub Pages 지원·개인정보 페이지** — App Store 필수 URL 두 개를 `docs/` 에서 서빙. 외부 폰트·스크립트·이미지 요청 0건, `docs/.nojekyll` 포함
  - 지원: <https://yunsumin94.github.io/daily-art-data/>
  - 개인정보 처리방침: <https://yunsumin94.github.io/daily-art-data/privacy.html>
- **앱 내 `정보 · 출처 원칙` 시트**(`InfoSheetView`) — 작품의 권리와 이미지 파일 권리를 나눠 보는 법, 출처·라이선스 확인 방법, 오류·권리 문의 창구, 개인정보 처리방침 링크
- **iOS 18 홈 화면 색조(Tinted) 모드** — `@Environment(\.widgetRenderingMode)` 로만 분기. `.fullColor` 는 1안 오리지널 그대로, `.accented` 는 배경을 비우고 글자·가는 선·찻잔 심볼만 남기는 단순 구성. iOS 17 이하는 1안 코드만
- **App Store 스크린샷 가이드** 재작성(6.9형 5장 구성)과 App Review 용 영어 안내 문구

### 수정

- 지원 페이지 표 안의 긴 URL 이 셀을 넘지 않게 CSS 처리

## [0.3.0] — 2026-12-11

### 추가

- `ios/README.md` §4 **아이폰 실기 검증 체크리스트 10항**(XcodeGen·Team/App Group·무료 프로비저닝·위젯 3크기·알림 온보딩·딥링크·카드 뽑기 하루 1회·AppIcon·색조 모드·서명 검증)과 §5 **App Store 심사 대비 4항**(오프라인 폴백·작품별 권리 근거·앱 내 경험 명시·개인정보 안내 일치) — 12/10~11 합의

## [0.2.0] — 2026-12-09

### 추가

- **Track B iOS 앱** — `ios/` 아래 SwiftUI 앱 + WidgetKit 위젯, App Group 공유, 07:30 KST 로컬 알림, XcodeGen 정의(`iOS 17.0`, `MARKETING_VERSION 1.0.0`), Linux 정적 검증 스크립트
- **AppIcon** — 1024×1024 알파 없는 RGB PNG 와 생성기(`tools/make_appicon.py`)
- **App Store 등록 메타데이터 초안**(`ios/APP_STORE.md`), **개인정보 처리방침**(`ios/PRIVACY.md`), `PrivacyInfo.xcprivacy`(앱·위젯)

### 변경

- **한 장 뽑기 카드 스택을 앱의 메인 인터랙션으로 확정** — 오늘 작품 자리에 겹친 카드를 탭·스와이프로 날리고, 아래 액자/문학 페이지가 드러나는 흐름. 하루 1회 상태는 App Group `dailyart.drawnDay`
- 지난 작품 `한 장 뽑기` 시트 추가, App Store·개인정보 문구를 카드 스택 기준으로 갱신

### 제거

- `PaperRevealView`(이전 공개 연출) — 카드 스택으로 대체

### 수정

- 뽑은 카드의 뒷면이 더미 맨 위 카드와 일치하도록 수정
- App Store 메타데이터 초안의 문자 수 초과분 정정(부제·키워드)

## [0.1.0] — 2026-12-08

### 추가

- `daily-art.json` — 퍼블릭 도메인 작품 30점, `2026-12-03 ~ 2027-01-01` 하루 1점(스키마 1.0). 작품마다 소장처·라이선스·출처 URL·확인일 기록
- 저장소 `README.md`
