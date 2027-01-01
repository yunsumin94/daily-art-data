# 하루 한 점 — 작품 큐레이션 가이드

한 시즌(30점)을 고르고, 스토리를 쓰고, 서명해 배포하기까지의 작업 순서입니다.
**코드와 이 문서가 어긋나면 코드가 우선합니다.** 수치·상한은 실제 구현
(`ios/Shared/Models.swift`, `RemoteFetcher.swift`, `ArtworkStore.swift`, `ios/tools/validate_project.py`)에서
가져왔습니다.

- 보안·서명·사고 대응: [`POLICIES_AND_SECURITY.md`](POLICIES_AND_SECURITY.md)
- 타깃 구조·데이터 흐름: [`ARCHITECTURE.md`](ARCHITECTURE.md)
- 날짜 해석·카드 뽑기 규칙: [`BUSINESS_LOGIC.md`](BUSINESS_LOGIC.md)
- App Store 심사 대비 작품별 권리 확인표: [`../README.md`](../README.md) §5-2

## 0. 한눈에 보는 순서

| 단계 | 하는 일 | 통과 기준 |
| --- | --- | --- |
| 1 | 후보 30점 목록 만들기 (장르·시대·소장처 분산) | 하루 1점, 날짜 구멍 없음 |
| 2 | 작품별 권리 확인표 작성 | 작품 권리·이미지 권리 모두 확인 |
| 3 | 이미지 URL·크기·호스트 확인 | 허용 호스트, 12 MiB 이하 |
| 4 | 스토리 작성·사실 대조 | 필수 표기 5요소, 미확인 일화 0건 |
| 5 | `daily-art.json` 반영 | `day` 엄격 오름차순·날짜 구멍 없음·`range` 일치, `generated_at` 상향 |
| 6 | 번들 사본 동기화 | 루트와 `ios/Shared/` 가 같은 바이트 |
| 7 | 서명·검증 | `sign` → `verify` → `validate_project.py` 통과 |
| 8 | 세 파일을 한 커밋으로 | `daily-art.json`·`ios/Shared/daily-art.json`·`daily-art.json.sig` |
| 9 | 푸시 후 앱에서 확인 | 오늘 작품·지난 전시실·위젯 정상 |

### 0.1 시즌 2(2027-01-02 ~ 01-31) — 이어붙이기 확정 (2026-12-27) · 라인업 확정 (2026-12-28)

시즌 2 는 새 시즌 30점으로 **교체하지 않고 이어붙입니다.** 기존 시즌 1 30점(`2026-12-03 ~ 2027-01-01`)은
한 글자도 바꾸지 않고 그대로 두고, 뒤에 `2027-01-02 ~ 2027-01-31` 30점을 추가해 **총 60점**으로 만듭니다.
`range` 는 `2026-12-03 ~ 2027-01-31` 하나로 이어지고, 위젯 `NO.` 는 **NO. 31~60 이어가기**(목록 인덱스 + 1 그대로)이며
시즌마다 `NO. 01` 로 리셋하지 않습니다. **위젯 코드 변경은 0** 입니다.

**확정 라인업 (2026-12-28 승인 ⓐ — 초안 30점 그대로)** — 배분 **회화 13 · 조각 7 · 사진 7 · 문학 3 = 30**,
**한국 14점(47%)**. 소장처·출처(30점) **The Met 9 · Cleveland Museum of Art 13 · 공유마당 5 · 한국어 위키문헌 3**
(서양 16점 = The Met 7 · Cleveland 9 / 한국 14점 = The Met 2 · Cleveland 4 · 공유마당 5 · 위키문헌 3).
30점 표·작품별 권리 확인표·공유마당 5점 1,600px 파생본(경로·바이트·해상도·SHA-256·출처 표기 문구)은
[`SEASON2_LINEUP.md`](SEASON2_LINEUP.md) 가 확정본입니다.

이미 이어붙이기 전제로 머지된 것: 내 서랍 상한 제거(12/16) · 지난 전시실 `이전 30점 더 보기`(12/19) · 마지막 날 푸터
중립화(12/23) · 날짜 연속·오름차순·`range` 일치 검증(12/25, `validate_project.py` + `DatasetValidator`). 60점 시뮬레이션
(30점 복제, 12/27)은 서명·정적 검증·Swift 테스트를 통과했습니다.

| 날짜 | 할 일 | 끝나는 기준 |
| --- | --- | --- |
| 12/27(일) | 시즌 2 30점 배분 확정 — 장르·시대·소장처 분산, 12/11 확정 한국 5점 포함 | 30점 후보 목록 |
| 12/28(월) | ✅ 완료 — 30점 라인업 확정 · 권리 확인표([`SEASON2_LINEUP.md`](SEASON2_LINEUP.md)) · 공유마당 5점 1,600px 파생본 `images/gongu/<wrtSn>/full.jpg` 커밋 → 40자리 커밋 SHA 확보 | 권리 확인표, 40자리 커밋 SHA 확보 |
| 12/29(화) | 스토리 작성 · 1차 사료 대조 · `source.verified_at` 기록 | 스토리 30점 검토 완료 |
| 12/30(수) | ② 40자리 SHA 이미지 URL 로 60점 주입 · `generated_at` 상향 · 번들 사본 · 재서명 · fixture 복사 · `validate_project.py` · PR | PR 생성 · CI 통과 |
| 12/31(목) | squash merge · `main` CI · Pages · 원격 raw JSON/sig 확인 · 08:30 재설치 실기 | `main` 반영 · 실기 OK |
| 1/1(금) | 예비일 (시즌 1 마지막 작품 NO. 30) | — |
| 1/2(토) | 시즌 2 개막 — 07:30 알림 · NO. 31 | 오늘 작품 NO. 31 표시 |

**Claire-GPT-Agent 검토 체크리스트 (12/30 PR 전 확인)**

- [ ] 기존 30점(`2026-12-03 ~ 2027-01-01`) 원본 대조 — 바이트·필드·순서 변경 0, `range.start` = `2026-12-03` 유지
- [ ] 날짜 연속·중복 없음 — `2026-12-03 ~ 2027-01-31` 하루 1점(60점), `day` 엄격 오름차순, `artwork_id`·`day` 중복 0, `range` == 첫·마지막 `day`
- [ ] 이미지 URL 2단계 — 자체 호스팅(공유마당 1,600px 파생본 등)은 `https://raw.githubusercontent.com/yunsumin94/daily-art-data/<40자리 커밋 SHA>/images/…` (브랜치 경로 금지). ① 이미지 커밋 push → SHA 확인 → ② 데이터에 SHA URL 주입
- [ ] 라이선스·변경 표기 — `ccby_attribution_problems` 통과. CC BY 4.0 은 `source.license`·`image_license`·`image_rights_url`·`image.credit`(`CC BY 4.0` + 변경 표시) · `story.references` 원본 페이지·라이선스 링크
- [ ] 이미지 실측 — 최종 커밋 파일 SHA-256·크기 기록, URL 경로·대소문자 확인, 앱 UA 로 실제 응답 200
- [ ] 서명·시각 — `generated_at` 이전 값(`2026-12-25T21:05:00+09:00`)보다 뒤, `sign` → `verify` 공개키 검증, 서명 전후 데이터 바이트 불변
- [ ] 번들·픽스처 — `cp daily-art.json ios/Shared/daily-art.json`, `cp daily-art.json.sig ios/DailyMasterpieceTests/Fixtures/daily-art.json.sig`, `validate_project.py` 경고 0
- [ ] 릴리스 빌드 서명 검증 — CI `xcodebuild test`(서명·60점 검증 테스트) 통과, 실기 재설치 후 오늘 작품·NO. 31·지난 전시실 확인

**12/29 추가된 도구 — 시즌 1 무변경 가드·시즌 2 빌더**

- `ios/tools/season1_guard.py` — 시즌 1 30점 **무변경 가드**. 정규화 직렬화 규칙(UTF-8 · `sort_keys=True` · `separators=(",", ":")` · `ensure_ascii=False`)을 `canonical_bytes()` 에 고정하고, ① 시즌 1 30점 배열 전체 SHA-256 앵커(`bb0eea24…d735`) ② 레코드별 정규화 해시 30개 + 핵심 필드 ③ `range.start`·NO.1~30 날짜 연속 ④ 변이 자기 검사(제목 1글자 변형 등)를 비교합니다. `validate_project.py` 가 매 실행마다 함께 돌립니다(시즌 2 60점에서도 `artworks[:30]` 접두만 검사).
- `ios/tools/build_season2.py` — 시즌 1 30점 + 시즌 2 30점 작업 사본(`drafts/season2_artworks_20261229.json`, `--season2` 로 교체)을 합쳐 60점 후보를 만들고, 날짜 연속(NO.1~60, 2026-12-03 ~ 2027-01-31) · `artwork_id` 중복 0 · 확정 라인업 30칸 순서 · 공유마당 5점 40자리 커밋 SHA URL · `generated_at` 증가 · 스키마·1 MiB 상한을 검사합니다. `--dry-run` 은 저장소 **임시 사본**에서 `sign → verify → fixture 복사·비교 → validate_project.py` 를 돌리고 라이브 4파일(`daily-art.json`·`ios/Shared/daily-art.json`·`daily-art.json.sig`·테스트 픽스처) 무변경을 SHA-256 으로 확인합니다(라이브에 쓰지 않음 · `--out` 도 저장소 밖만 허용).
- 단위 테스트: `python3 -m unittest discover -s ios/tools -p "test_*.py"` (14건) · `build_season2.py --selftest` (변이 9종)

**2027-01-01 추가 — 시즌 2 무변경 가드 확장 · 범용 `build_season.py` · 시즌 3 준비**

- `ios/tools/season1_guard.py` — 무변경 가드를 **시즌 2 30점(`artworks[30:60]`, 2027-01-02 ~ 2027-01-31, NO. 31~60)** 까지 확장했습니다. 시즌 1 앵커(`bb0eea24…d735`)는 그대로 두고, 시즌 2 배열 전체 정규화 SHA-256 앵커(`dd6a4426…4f61`) · 레코드 30개별 해시 · 핵심 필드 · NO.31~60 날짜 연속 · 변이 자기 검사(NO.31 제목 1글자·날짜 +1일·순서 교환·중간/끝 누락)를 추가했습니다. `validate_project.py` 가 매 실행마다 시즌 1·2 를 함께 검사하며, 30점을 넘기고 60점에 못 미치는 데이터도 실패합니다. 시즌 3 를 이어 붙여도 `artworks[30:60]` 구간만 봅니다.
- `ios/tools/build_season.py` — `build_season2.py` 는 시즌 2 전용 그대로 두고, 시즌 3(2027-02-01~) 이후를 위한 범용 빌더를 추가했습니다. `--season`·`--start`·`--end` 또는 `--days`(28일·30일 모두)·`--draft`·`--out`·`--lineup`(선택)·`--dry-run` 을 인자로 받습니다. 기존 60점을 한 글자도 바꾸지 않고 뒤에 새 시즌을 이어 붙이고, 날짜 연속·중복 0·`range` 일치·`generated_at` 상향·스키마·40자리 커밋 SHA URL·1 MiB 상한을 검사합니다. `--dry-run` 은 저장소 임시 사본에서 `sign → verify → fixture → validate_project.py` 를 돌리며, 임시 사본 안에서만 `DATA_COVERAGE_END` 를 후보 마지막 날로 바꿔 정적 검증을 끝까지 확인합니다(라이브 파일 무변경).
- 단위 테스트: `test_season2_guard.py`(시즌 2 가드 추가) + `test_build_season.py`(범용 빌더·28일/30일 창·드라이런) — `python3 -m unittest discover -s ios/tools -p "test_*.py"` · `python3 ios/tools/build_season.py --selftest`

---

## 1. 작품 선정 & 저작권 검증

### 1.1 두 개의 권리를 따로 본다

작품 한 점에는 권리가 두 겹입니다. **하나만 확인하고 넘어가면 그게 사고가 됩니다.**

| 층 | 무엇 | 확인 방법 |
| --- | --- | --- |
| ① 원본 작품의 저작재산권 | 작가의 보호기간이 끝났는가(PD), 또는 이용 허락이 있는가 | 작가 사망 연도 → §1.2, §1.3 |
| ② 이미지 파일의 권리 | 소장처가 공개한 촬영·스캔 복제물의 라이선스 | 소장처 API·파일 페이지의 라이선스 표기 → §1.4 |

원본이 퍼블릭 도메인이어도 이미지 파일에 조건이 붙을 수 있고, 반대로 이미지가 CC0여도 원본 작품이 아직
보호 중이면 쓸 수 없습니다. **둘 다 통과한 작품만 데이터에 넣습니다.**

### 1.2 국내(한국) 작품의 보호기간

기준일은 **1962-12-31** 하나입니다.

| 작가 사망 시점 | 적용 | 결과 |
| --- | --- | --- |
| 1962-12-31 이전 | 구법의 사후 50년 (2013-07-01 개정법 시행 전에 이미 만료, 소급 보호 없음) | **보호기간 만료 — 사용 가능** |
| 1963-01-01 이후 | 현행 사후 70년. 기산은 **사망한 해의 다음 해 1월 1일** | 사망연도 + 70년이 지난 해 말까지 보호 |

예:

- **이중섭**(1956년 사망) — 1962-12-31 이전 사망 → **만료, 사용 가능**
- **박수근**(1965년 사망) — 1963년 이후 사망 → 1966년 기산 + 70년 → **2035-12-31까지 보호, 사용 불가**

**이름만으로 단정하지 않습니다.** 아래는 실제로 자주 틀리는 지점입니다.

- **동명이인** — 같은 이름의 다른 작가가 있습니다. 생년월일·대표작·소장처로 동일인을 확인합니다.
- **사망 연도 오기** — 백과·블로그의 연도가 서로 다를 때가 있습니다. 국립현대미술관·한국저작권위원회·
  국가법령정보센터 기록을 우선합니다.
- **공동저작물** — 마지막으로 사망한 저작자 기준으로 계산합니다.
- **무명·이명 저작물** — 저작자 사망 시점을 알 수 없으므로 **공표한 해의 다음 해부터 70년**입니다.
- **업무상 저작물** — 역시 공표한 해의 다음 해부터 70년입니다.
- **번역·옮김** — 원문이 PD여도 기존 번역문은 별개 저작물입니다. 번역서를 그대로 싣지 말고, 직접 옮긴
  것만 싣고 번역자를 밝힙니다.
- **보호기간이 남은 작품의 변형** — 크롭·색보정·합성으로 새 저작물을 만들었다고 해서 원작의 권리가
  사라지지 않습니다.

근거 문서: 저작권법 §39(보호기간)·§40(보호기간의 기산)·§44 및 2011-06-30 개정법 부칙 §2,
한국저작권위원회 「저작권상담사례집」.

### 1.3 해외 작품과 이미지 라이선스

해외 작가는 대개 **사후 70년**(미국·EU 공통)이지만 나라마다 예외가 있습니다. 작가의 사망 연도와
소장처가 표기한 rights 상태를 함께 확인합니다.

라이선스 우선순위:

| 순위 | 라이선스 | 조건 | 사용 |
| --- | --- | --- | --- |
| 1 | 퍼블릭 도메인 · CC0 | 조건 없음(출처 표기는 관행) | ✅ |
| 2 | **CC BY 4.0** | 출처 표시 + **변경 표시**(라이선스 이름·링크) | ✅ 조건을 지키면 변경·상업 이용 가능 |
| 3 | 공공누리 **제1유형** | 출처 표시 | ✅ |
| 4 | 공공누리 제3유형 | 출처 표시 + **변경 금지** | ⚠️ 원본 그대로일 때만 |
| 5 | 공공누리 제2·제4유형 | **상업적 이용 금지** 포함 | ❌ 무료 앱이라도 쓰지 않음 |
| — | CC BY-NC, CC BY-ND, "All rights reserved", 라이선스 불명 | — | ❌ |

공공누리 유형 정리:

| 유형 | 표시 | 상업적 이용 | 변경 |
| --- | --- | --- | --- |
| 제1유형 | 출처 표시 | 허용 | 허용 |
| 제2유형 | 출처 표시 | **금지** | 허용 |
| 제3유형 | 출처 표시 | 허용 | **금지** |
| 제4유형 | 출처 표시 | **금지** | **금지** |

**변경 금지(ND) 자료**는 원본 비율·색 그대로 씁니다.

- 크롭·색보정·회전·필터·프레임 안 합성 금지
- 액자·매트·명판은 이미지 **바깥**의 장식이므로 그대로 두되, 이미지 자체를 자르거나 톤을 바꾸지 않습니다
- 데이터의 `dominant_color` 는 이미지 파일을 바꾸지 않고 화면 배색에만 쓰는 값이므로 ND 자료에도 쓸 수 있습니다
- 리사이즈도 원칙적으로 피하고, 소장처가 제공하는 축소판을 사용합니다

크롭·색보정·프레임 합성은 **퍼블릭 도메인·CC0·CC BY 4.0·공공누리 제1유형** 자료에만 적용합니다.

**CC BY 4.0 표시 규칙 (2026-12-26, 시즌 2 대비)** — CC BY 4.0 은 출처 표시와 함께 **변경 표시**가
조건입니다. 긴 변 1,600px 리사이즈는 저작물의 표현을 바꾸는 편집이므로 **변경으로 적고**, 자르기·색 보정 등
다른 편집이 있으면 그것도 함께 적습니다. 표시 위치는 앱 안 네 곳입니다.

| 표시할 것 | 데이터 | 앱 화면 위치 |
| --- | --- | --- |
| 작품명 · 작가 | `title`, `creator` | 명판 (`ContentView.swift` `PlacardView`) |
| 제공처 · 원본 페이지 링크 | `source.provider`, `source.object_url`, `story.references` 링크 | 작품 상세 `출처 · 라이선스` (`ContentView.sources`) |
| `CC BY 4.0` · 라이선스 링크 | `source.license`(화면 표시) · `source.image_license` = `CC BY 4.0`, `source.image_rights_url` = `https://creativecommons.org/licenses/by/4.0/`, `story.references` 중 라이선스 링크 | 작품 상세 `출처 · 라이선스` (`licenseText`·참고 링크), 정보 시트 `작품의 권리` (`InfoSheetView.rights`) |
| 변경 여부 | `image.credit` — 예: `공유마당(한국저작권위원회) — CC BY 4.0 · 원본 이미지를 긴 변 1,600px로 축소` | 작품 상세 `출처 · 라이선스` (`licenseText` 아래 크레딧 줄) |

- `source.license` 는 화면에 그대로 나가는 한 줄이라 작품 권리와 이미지 조건을 함께 적습니다 — 예:
  `Public Domain (저자 사후 70년 경과) · 이미지 CC BY 4.0 (출처 표시, 변경 시 표시)`.
- `story.references` 에 원본 페이지(=`source.object_url`)와 라이선스 링크(`creativecommons.org/licenses/by/4.0`)를
  둡니다 — `출처 · 라이선스` 절의 링크 목록이 이 배열을 그대로 보여 줍니다.
- `validate_project.py` `check_dataset()` 이 CC BY 4.0 자료에만(라이선스 문자열에 `CC BY 4.0` 이 있을 때)
  위 요건을 검사합니다: 제공처 · `object_url` · 라이선스 링크(`image_rights_url`) · `image.credit` 의 `CC BY 4.0` 과
  변경 표시(축소·리사이즈·자르기·색 보정 등) · `references` 의 라이선스 링크와 원본 페이지 링크. 시즌 1 30점에는
  CC BY 4.0 자료가 없어 그대로 통과합니다.

### 1.4 소장처별 확인 창구

| 출처 | 라이선스 | 확인 방법 | 이미지 호스트 |
| --- | --- | --- | --- |
| The Metropolitan Museum of Art | Open Access CC0 1.0 | **개별 `collectionapi.metmuseum.org/public/collection/v1/objects/{id}` 응답의 `isPublicDomain` 이 `true` 인지 재확인 필수** — 검색 API 결과의 필터는 믿지 않습니다(아래 Met API 함정) | `images.metmuseum.org`, `images2.metmuseum.org`(리다이렉트 도착지 — 둘 다 `/CRDImages/` 경로만) ✅ |
| Art Institute of Chicago | Public domain 이미지 | `api.artic.edu/api/v1/artworks/{id}` 의 `artwork.is_public_domain`·`image_id` | `www.artic.edu` ✅ |
| Wikimedia Commons | 파일별 (PD·CC0·CC BY-SA 등) | 파일 페이지의 Licensing 절 | `commons.wikimedia.org`, `upload.wikimedia.org`, `thumb.wikimedia.org`(축소판 — `/wikipedia/commons/thumb/` 경로만) ✅ |
| Wikisource | 원문 PD (저본·판본 확인) | 문서의 라이선스 틀(예: `{{PD-old-70}}`) | (텍스트만) |
| Library of Congress | 연방정부 저작물, "No known restrictions" | 항목의 Rights 문구 | `commons.wikimedia.org` 경유 ✅ |
| Cleveland Museum of Art | Open Access CC0 1.0 | `openaccess-api.clevelandart.org/api/artworks/{id}` 의 `share_license_status == "CC0"` | `openaccess-cdn.clevelandart.org` ✅ |
| 국립중앙박물관·한국저작권위원회 공유마당 | 공공누리 유형별 · **CC BY 4.0** | 자료 페이지의 공공누리 마크·이용조건 원문 | ⚠️ **원본 호스트는 목록 밖 — 아래 주의(자체 호스팅)** |

> **새 소장처를 쓰려면 앱 코드를 고쳐야 합니다.** 앱은 `URLLinkPolicy.imageHosts`
> (`ios/Shared/Models.swift`)에 있는 호스트의 이미지만 받습니다. 목록에 없는 새 호스트를 쓰려면
> ① 해당 호스트값을 `imageHosts` 에 추가 ② 정적 검증 통과 ③ **앱 업데이트 배포** 가 함께 필요합니다.
> 데이터만 먼저 넣으면 그 작품의 이미지가 표시되지 않습니다(의도된 실패 — 앱은 번들·캐시로 계속 동작).
> 단, **`validate_project.py` 가 데이터셋의 모든 이미지 호스트를 `imageHosts` 와 대조**하므로 이런 데이터는
> 커밋 전에 정적 검증에서 막힙니다.
>
> **Wikimedia Commons `Special:FilePath` 는 리다이렉트됩니다.** `commons.wikimedia.org/wiki/Special:FilePath/…`
> 는 301 로 `thumb.wikimedia.org/wikipedia/commons/thumb/…`(축소판)로 넘어갑니다(2026-12-22 실측).
> 앱은 이 호스트를 허용목록에 두되 Commons 축소판 경로만 받고, 리다이렉트 홉마다 다음 주소를
> `URLLinkPolicy.safeImageURL` 로 다시 검사해 허용 밖이면 끊습니다.
>
> **Met 이미지는 `images2.metmuseum.org` 로 리다이렉트됩니다.** `images.metmuseum.org/CRDImages/…` 는
> 302 로 `images2.metmuseum.org/CRDImages/…` 로 넘어갑니다(2026-12-23 실측 — 시즌 1 Met 45 URL 전부).
> 앱은 두 호스트를 모두 허용목록에 두되 `/CRDImages/` 경로 아래만 받습니다(`metImagePathPrefix`).
> 데이터셋 URL 은 `images.metmuseum.org` 그대로 두어도 되고(리다이렉트 홉 검사를 유지), 정규화하려면 별도로 합니다.
>
> **Met Collection API 함정 (2026-12-28 실측) — 검색 결과의 `isPublicDomain` 필터를 믿지 말고 개별 `objects/{id}` 응답을 재확인합니다.**
> · 구 검색 API `/public/collection/v1/search` 는 **2026-10-01 폐기(HTTP 410 retired)** 입니다. 살아 있는 검색은
>   `/public/collection/v1.1/search`(offset·limit)뿐입니다.
> · v1.1 검색에 `isPublicDomain=true` 필터를 걸어도 **개별 조회에서는 `isPublicDomain=false`** 인 항목이 섞입니다
>   (2026-12-28 실측 6건 중 3건: Bentley 「Snow Crystal」 286768 · Stieglitz 「Winter – Fifth Avenue」 270042 ·
>   Steichen 「Balzac, the Open Sky — 11 P.M.」 267841).
> · 그래서 후보 ID 는 **반드시 개별 `GET https://collectionapi.metmuseum.org/public/collection/v1/objects/{id}` 응답의
>   `isPublicDomain == true` 로 재확인**하고, 이미지 GET 200 과 함께 응답·확인 시점을 `source.verification` 에 남깁니다.
>   개별 조회에서 `false` 면 그 작품은 보류합니다. (`validate_project.py` `check_dataset` 은 주소 형식·ID 일치만 보고
>   네트워크 200·`isPublicDomain` 은 보장하지 않으므로 이 재확인은 수집 단계에서 해야 합니다.)
>
> **공유마당·국립중앙박물관 자료**는 원본 호스트(`gongu.copyright.or.kr` 등) 대신 긴 변 1,600px
> 리사이즈본을 저장소(`yunsumin94/daily-art-data`)에 올려 `raw.githubusercontent.com` 으로 받습니다
> (2026-12-11 확정 · 경로 규칙 `images/gongu/<wrtSn>/full.jpg`, 2026-12-28 파생본 5점 — 자세한 규칙·바이트·해상도·SHA-256 은
> [`SEASON2_LINEUP.md`](SEASON2_LINEUP.md) §3). 앱은 `raw.githubusercontent.com` 중에서도 이 저장소 경로
> (`/yunsumin94/daily-art-data/`) 아래만 이미지로 받고, URL 은
> `https://raw.githubusercontent.com/yunsumin94/daily-art-data/<40자리 커밋 SHA>/images/…` 처럼
> **커밋 SHA 로 고정**합니다. `/main/` 같은 브랜치 경로는 파일이 나중에 바뀌면 이미 서명된 과거
> 데이터셋의 그림도 바뀌므로 정적 검증에서 거부됩니다(2026-12-16).
> 리사이즈는 공공누리 제1유형·CC0·CC BY 4.0 자료에만 하고(CC BY 4.0 은 `image.credit` 에 변경 표시),
> 변경금지(ND) 자료는 원본 비율
> 그대로 두며, 출처 표기는 원자료 페이지를 가리킵니다.
> 새 호스트 없이 가려면 Wikimedia Commons 에 같은 작품의 자유 라이선스 파일이 있는지 먼저 확인합니다.
>
> **시카고 미술관(AIC) 이미지**도 2026-12-25 부터 같은 방식으로 자체 호스팅합니다 — `www.artic.edu`
> 앞 Cloudflare WAF 가 비브라우저 요청에 `HTTP 403` 을 돌려줘 앱에서 로드되지 않았습니다. AIC IIIF 가
> 내주는 CC0 JPEG 를 그대로 받아 `images/artic/<IIIF image id>/{full,thumbnail,fallback}.jpg`
> (1200 / 600 / 843px, EXIF 없음) 로 두고, URL 은 40자리 커밋 SHA 로 고정합니다.

### 1.5 시즌 구성

- 한 시즌 = 30점 = 30일. 시즌 1은 `2026-12-03 ~ 2027-01-01`.
- 시즌 2는 `2027-01-02 ~ 2027-01-31` 30점을 시즌 1 뒤에 **이어붙입니다**(2026-12-27 확정 — 총 60점, 위젯 `NO. 31~60`). 일정·검토 체크리스트는 §0.1.
- `genre` 는 스키마에 정해진 네 값만 씁니다 — `painting`, `literature`, `photo`, `sculpture`.
  시즌 1 구성은 그림 11 · 문학 8 · 사진 6 · 조각 5 로, 회화만 몰리지 않게 섞었습니다.
- 문학 항목은 `image` 를 `null` 로 두고 원문·해설로 한 페이지를 만듭니다(시즌 1의 위키문헌 8점).
- 같은 작가가 반복되지 않게 합니다(시즌 1 에서는 반 고흐의 사이프러스 연작 두 점을 나란히 둔 예외가 있습니다).
  소장처도 한 곳에 쏠리지 않게 봅니다.
- 날짜 구멍(빈 날)을 만들지 않습니다. 구멍이 있으면 앱은 `오늘 작품 준비 중` 과 최근 작품을 보여 줍니다.
  정적 검증(`validate_project.py`)과 앱의 원격 검증(`DatasetValidator`)이 빈 날을 오류로 거부합니다(2026-12-25).

---

## 2. 스토리 작성 톤 & 사실 검증

### 2.1 톤

도록·학술 문체가 아니라 **친근한 비하인드 스토리**입니다. 독자는 미술을 전공하지 않은 사람이고, 아침에
휴대폰으로 1분 남짓 읽습니다.

권장:

- 사실 하나에서 출발해 **장면**을 그립니다. 그날의 날씨, 편지 한 줄, 화실 사정, 그림이 팔리지 않던 시절.
- 짧은 문장. 어려운 미술 용어는 한 번 풀어 씁니다.
- 마지막은 설명이 아니라 **여운**으로 닫습니다.
- 작품을 과장해 칭송하지 않습니다. "이 그림은 인류의 보물입니다" 같은 문장은 쓰지 않습니다.

피할 것:

- "~을 보여준다", "주목된다", "돋보인다", "~의 미학", "여정", "태동" 같은 도록·기획서 말투
- 확인되지 않은 일화 — "~라는 이야기가 전해진다"로 시작해 근거가 없는 이야기
- 작가의 감정·대화를 지어내는 것 (편지·기록에 없는 대사)
- 이모지, 느낌표 연발, 감탄형 홍보 문구
- 작품명·작가명을 영어로만 쓰거나 한국어로만 쓰기 (둘 다 병기)

### 2.2 필드별 역할

| 필드 | 길이(시즌 1 실제) | 상한 | 역할 |
| --- | --- | --- | --- |
| `story.teaser_hint` | 12~29자 | 400 | 알림·카드에 쓰는 한 줄 힌트. **작품명·작가명을 넣지 않습니다**(알림에서 스포일 방지) |
| `story.headline` | 6~20자 | 400 | 화면 제목. 작품명과 다른, 기사형 짧은 제목 |
| `story.facts` | 120~330자 | 4,000 | 작가·연도·재료·크기·소장 이력 등 확인된 사실 요약 |
| `story.body` | 420~700자(중앙값 ≈ 510) | 10,000 | 본문. 3~5문단, 600자 안팎이 읽기 좋습니다 |
| `story.author` | `피클` | — | 쓴 사람 표기 |
| `story.reviewed` | `true` | — | 사람이 사실 검증을 마쳤는지 |
| `story.references` | 3~5개 | 12개 | 근거 링크. `label` ≤ 120자, `url` ≤ 2,048자, `https` 만 |

상한은 검증기가 강제하는 **안전 한도**입니다. 상한에 맞춰 쓰지 말고, 위 권장 길이를 지킵니다.

### 2.3 사실 검증

1차 사료·소장처 기록과 대조하는 것이 원칙입니다.

| 확인 항목 | 대조할 곳 |
| --- | --- |
| 작품명(원제·국문) | 소장처 컬렉션 레코드(`title`, `original_title`) |
| 작가명·생몰년 | 소장처 레코드, 위키데이터, 국립현대미술관·한국저작권위원회 |
| 제작 연도 | 레코드의 `objectDate` / `date_start`·`date_end` (제작 기간이면 범위로) |
| 재료·크기 | 레코드의 `medium`, `dimensions` — 명판에 그대로 쓰입니다 |
| 소장 이력(구입·기증 연도) | 레코드의 `creditLine`, 큐레이터 노트 |
| 인용문 | 작가 편지·연보의 원문. `references` 에 원문 링크 |
| 이미지 파일의 라이선스 | §1.4 |

- **확인되지 않은 일화는 뺍니다.** 재미있어도 넣지 않는 쪽이 원칙입니다. 빼고 나면 문단이 비면, 그 작품을
  고르지 않는 편이 낫습니다.
- 소장처 기록과 통설이 다르면 **소장처 기록**을 따르고, 다르다는 사실을 `source.verification` 에 적습니다.
- `source.api_record` 에 API 응답 URL, `source.verification` 에 확인한 값(예: `isPublicDomain=true, image
  HTTP 200 image/jpeg`)을 남깁니다. 나중에 심사·권리 문의에서 근거가 됩니다. AIC 는 슬러그를 붙인
  `/api/v1/artworks/{id}/{slug}` 가 404 이므로 슬러그 없는 `https://api.artic.edu/api/v1/artworks/{숫자 id}` 를
  적습니다(Met 은 `…/objects/{숫자 id}`). `validate_project.py` 가 이 형식과 `artwork_id` 숫자 ID 일치를 검사합니다.
- `source.verified_at` 은 **실제로 확인한 날짜**(`YYYY-MM-DD`)입니다. 만든 날짜를 적지 않습니다.

### 2.4 필수 표기 5요소

작품마다 아래 다섯 가지가 데이터에 있어야 하고, 화면에서는 명판·`출처 · 라이선스` 줄·`정보 · 출처 원칙`
시트에서 확인됩니다.

| # | 요소 | 데이터 필드 | 화면 위치 |
| --- | --- | --- | --- |
| 1 | 작가 | `creator` | 명판, `출처 · 라이선스` |
| 2 | 작품명 | `title` (+ `extras.original_title`) | 명판, 화면 제목 |
| 3 | 소장처 | `source.provider` (+ `extras.museum`) | 명판, `출처 · 라이선스` |
| 4 | 출처 URL | `source.object_url` (+ `source.api_record`) | `출처 · 라이선스` 링크 |
| 5 | 라이선스 유형 | `source.license`, `source.image_license` | `출처 · 라이선스`, 정보 시트 |

함께 채우는 값: `source.rights_url`(라이선스 원문), `source.image_rights_url`, `image.credit`(이미지 크레딧).

---

## 3. 데이터 주입 & 배포 절차

### 3.1 이미지

앱은 표시할 때 이미지를 **2,048 px** 로 줄여 디코드하고, 12 MiB·40 MP 를 넘는 파일은 받지 않습니다.

- **소장처 원본 URL 을 그대로 쓰는 경우**(시즌 1의 방식) — 리사이즈 파일을 저장소에 두지 않고 소장처
  URL 을 씁니다. 앱이 알아서 줄이므로 원본이 2,048 px 보다 커도 동작합니다. 다만 수십 MB 원본은
  이용자 데이터를 낭비하므로 소장처의 `web-large`·`width=1200` 같은 축소판을 우선합니다.
- **직접 리사이즈한 파일을 올리는 경우** — 긴 변 **1,600 px 내외**(최대 2,048 px), JPEG 품질 80~85,
  sRGB, 원본 비율 유지, EXIF·GPS 제거. 퍼블릭 도메인·CC0·CC BY 4.0·공공누리 제1유형 자료에만 적용하고
  (CC BY 4.0 은 `image.credit` 에 변경 표시), 변경 금지(ND) 자료는 리사이즈하지 않습니다.
- `image` 객체는 `full`·`thumbnail`·`fallback` 세 URL 을 가집니다. `thumbnail` 은 목록·위젯용,
  `full` 은 액자·라이트박스용, `fallback` 은 앞의 둘이 실패했을 때 쓸 마지막 URL(보통 `thumbnail` 과 같은 축소판)입니다.
- 모든 이미지 URL 은 **`https`** 이고 호스트가 `URLLinkPolicy.imageHosts` 안에 있어야 합니다. 하나라도
  어긋나면 이미지가 표시되지 않습니다. `raw.githubusercontent.com` URL 은 `/yunsumin94/daily-art-data/`
  경로이면서 `/yunsumin94/daily-art-data/<40자리 커밋 SHA>/…` 로 고정해야 합니다(브랜치 경로 금지).
- `image.dominant_color` 는 `#RRGGBB` 형식, `image.focal_point` 는 `[x, y]` 두 값(0~1)입니다. 작품의
  중심(얼굴·주제)이 화면 가운데 오도록 잡습니다.
- `image.credit` 은 `소장처 — 라이선스` 형태로 화면 하단에 그대로 나옵니다.

### 3.2 `daily-art.json` 작성

```jsonc
{
  "schema_version": "1.0",
  "generated_at": "2026-12-30T09:00:00+09:00",   // 반드시 이전 값(2026-12-25T21:05:00+09:00)보다 뒤
  "range": { "start": "2026-12-03", "end": "2027-01-31" },
  "artworks": [ /* 기존 시즌 1 30점(NO. 01~30) 그대로 + 시즌 2 30점(NO. 31~60) = 60점, day 오름차순 */ ]
}
```

**시즌 2 는 이어붙이기(2026-12-27 확정)** — 새 시즌 30점만으로 교체하지 않습니다. 기존 30점은 바이트·필드·순서를 그대로 두고
뒤에 30점을 더하며, `range.start` 는 첫 `day`(`2026-12-03`) 그대로, `range.end` 만 마지막 `day`(`2027-01-31`)로 늘립니다.
목록 인덱스 + 1 이 위젯 `NO.` 이므로 시즌 2 는 `NO. 31~60` 이 됩니다(위젯 코드 변경 0).

작품 항목의 필수 구조:

| 필드 | 규칙 |
| --- | --- |
| `schedule.day` | `YYYY-MM-DD`, 하루 1점, **중복 금지**, 시간대 `Asia/Seoul` |
| `artwork_id` | 중복 금지. `소장처-식별자` 관행 — `met-436535`, `aic-66315`, `wikisource-seosi`, `commons-...` |
| `genre` | `painting` · `literature` · `photo` · `sculpture` 중 하나 |
| `title` · `creator` · `date_display` · `media` | 각 200자 이하 |
| `date_start` · `date_end` | 정수 연도. 제작 기간이면 범위로 |
| `source.*` | §2.4 의 다섯 요소 + `verified_at`, `api_record`, `verification` |
| `image` | 위 §3.1. 문학 항목은 `null` |
| `story.*` | §2.2 |
| `extras.*` | `schema_version`, `original_title`, `medium_ko`, `dimensions`, `credit_line`, `museum`, `genre_label`, `accent_color` |

**`day` 오름차순 정렬은 선택이 아니라 전제입니다.**

- `ArtworkStore.resolveEntry` 는 목록을 **앞에서 뒤로** 훑으며 `lastIndex` 를 잡아 "오늘 이전의 마지막 작품"을
  고릅니다. 정렬이 깨지면 오늘 날짜가 없을 때 엉뚱한 작품이, 그것도 "지난 작품"으로 표시됩니다.
- 위젯의 `NO. XX` 는 **목록 인덱스 + 1** 입니다. 순서가 바뀌면 번호가 뒤집힙니다.
- 지난 전시실·카드 뽑기 시트도 배열 순서를 그대로 씁니다.

**정적 검증과 앱의 원격 검증이 모두 오류로 거부하는 규칙입니다(2026-12-25).** `ios/tools/validate_project.py` 의 `check_dataset` 과 `ios/Shared/RemoteFetcher.swift` 의 `DatasetValidator.validate` 가 같은 세 가지를 봅니다.

- 입력 순서 기준 `day` **엄격 오름차순** — 역순·중복은 오류입니다.
- `day` **하루씩 연속** — 빈 날·점프는 오류입니다("하루 1점·날짜 구멍 없음").
- `range.start` == 첫 `day`, `range.end` == 마지막 `day` — 정확히 같아야 합니다.

잘못된 데이터를 앱이 자동으로 정렬해 그리지는 않습니다(입력 오류를 감추고 번호·인덱스 의미를 바꾸므로). 앱은 받은 데이터를 거부하고 마지막 정상 캐시 데이터를 유지합니다.

**`generated_at` 은 항상 올립니다.**

- 앱은 새 데이터의 `generated_at` 이 캐시·번들의 최댓값보다 과거면 **롤백으로 보고 거부**합니다.
- 같은 값이면 "이미 가진 데이터"로 보고 캐시를 쓰지 않습니다.

**`range`** 는 첫 `day` 와 마지막 `day` 와 정확히 같아야 합니다. 불일치나 `start > end` 는 검증 실패입니다.

### 3.3 서명 · 검증 · 커밋

서명 개인키는 저장소 바깥에만 둡니다. 키가 없으면 서명을 만들 수 없고, 키를 잃으면 키 교체 절차를 따라야
합니다([`POLICIES_AND_SECURITY.md`](POLICIES_AND_SECURITY.md) §3.4).

```bash
# 0) 준비 (한 번만) — 개인키는 저장소 밖, mode 0600
python3 ios/tools/sign_dataset.py keygen --key ~/.dailyart/keys/dailyart-ed25519.key
#    → 출력된 공개키(base64)를 ios/Shared/DatasetSignature.swift 의 publicKeyBase64 에 넣습니다.
export DAILYART_SIGNING_KEY=~/.dailyart/keys/dailyart-ed25519.key

# 1) 데이터 수정 후 번들 사본을 같은 바이트로
cp daily-art.json ios/Shared/daily-art.json

# 2) 서명 → 3) 검증 → 4) 정적 검증
python3 ios/tools/sign_dataset.py sign
python3 ios/tools/sign_dataset.py verify
python3 ios/tools/validate_project.py
```

```bash
# 5) 세 파일을 한 커밋으로 — 데이터만 또는 서명만 먼저 올리면 그 사이 앱은 갱신을 거부합니다(안전한 실패)
git add daily-art.json ios/Shared/daily-art.json daily-art.json.sig
git commit -m "data: season 2 (signed)"
git push origin main
```

- 편집기·포매터가 개행·공백을 바꾸면 서명이 깨집니다. 고친 뒤에는 항상 `sign` → `verify` 를 다시 돕니다.
- 푸시 후 앱을 실행해 ① 오늘 날짜(시즌 시작 전이면 첫날) 작품이 새 데이터의 해당 작품인지 ② 지난 전시실·카드 뽑기가
  정상인지 ③ 위젯 `NO.` 가 맞는지 확인합니다. 지난 날짜를 확인할 때는 딥링크 `dailyart://day/YYYY-MM-DD` 로
  바로 열 수 있습니다(미래·데이터에 없는 날짜는 열리지 않습니다).
- 원격 갱신이 거부되면 화면에 `최신 작품을 불러오지 못해 저장된 내용을 보여드립니다.` 한 줄이 뜹니다.
  원인은 `RemoteFetchResult.detail`(`signature`·`signature_missing`·`rollback`·`validation`·`too_large` 등)로
  확인합니다.

### 3.4 시즌 경계 — 이어붙이기 (2026-12-27 확정)

- 시즌 1 은 `2027-01-01` 에 끝나고 시즌 2 는 `2027-01-02` 부터입니다. 시즌 1 마지막 날 푸터는 시즌 번호 없이
  `이번 시즌의 마지막 작품이에요 · 지난 전시실에서 다시 만나요` 로 바뀝니다(2026-12-23 중립화 — 시즌 2 30점을
  이어 붙여도 1/31 에 '시즌 1'이 오기되지 않도록).
- **시즌 2 30점은 기존 30점 뒤에 그대로 이어붙입니다** — 기존 시즌 1 30점을 바꾸지 않고 `2027-01-02 ~ 2027-01-31`
  30점을 더해 **총 60점**, `range` 는 `2026-12-03 ~ 2027-01-31` 하나. 위젯 `NO.` 는 목록 인덱스 + 1 이라
  **NO. 31~60 이어가기**가 되며 위젯 코드는 바꾸지 않습니다.
- 새 시즌 30점만으로 **교체하면 안 됩니다** — 이전 시즌 작품이 지난 전시실·내 서랍에서 사라지고(목록은 데이터에
  있는 날짜만 그립니다), `day` 하루씩 연속·`range` == 첫·마지막 `day` 규칙(§3.2)에도 어긋납니다. 내 서랍의 날짜
  키는 기기에 남지만 그릴 작품이 없어 표시되지 않습니다.
- 앱 업데이트 없이 데이터만으로 시즌이 바뀝니다.

### 데이터 만료일과 다음 시즌 갱신 점검 (2026-12-31)

- 현재 데이터는 **`2027-01-31`(시즌 2 마지막 날, NO. 60)까지 60점**입니다. `2027-02-01 00:00 KST`부터는
  `resolveEntry` 가 `.after` 가 되어 앱·위젯은 `오늘 작품 준비 중` + 마지막 작품(1/31, NO. 60)을 보여 주고,
  07:30 알림은 0건이 됩니다(크래시·오류 화면이 아니라 데이터가 끝난 상태입니다).
- **CI 는 현재 날짜로 실패하는 가드를 두지 않습니다** — `validate_project.py` 는 고정 기준일
  `DATA_COVERAGE_END = "2027-01-31"` 과 데이터 `range.end` 가 같은지만 봅니다(2026-12-31 GPT 검토 반영).
  `SeasonOpeningTests` 도 `Date()` 없이 고정 KST 시각으로 개막·마지막 날·만료를 검증합니다.
- **다음 시즌(시즌 3) 갱신 점검 절차** — 늦어도 `2027-01-31` 전(권장: 1월 넷째 주까지):
  1. 시즌 3 라인업·권리 확인표(§1~§2)·스토리·`source.verified_at` 작성 — 길이는 아래 「시즌 3 길이 선택지」에서 먼저 정합니다(28일 또는 30일).
  2. 기존 60점을 보존한 채 뒤에 새 시즌을 이어 붙이기(교체 금지 · `NO. 61~88` 또는 `NO. 61~90` · `day` 하루씩 연속 ·
     `2027-02-01` 부터 → `range.end` 확장 · `generated_at` 상향). `python3 ios/tools/build_season.py --season 3 --draft <작업 사본> --start 2027-02-01 --days 28`(또는 `--days 30` / `--end 2027-02-28` / `--end 2027-03-02`) 로 후보를 만들고 `--dry-run` 으로 확인합니다.
  3. 번들 사본 동기화(`cp daily-art.json ios/Shared/daily-art.json`) → `sign` → `verify` →
     fixture 복사(`cp daily-art.json.sig ios/DailyMasterpieceTests/Fixtures/`) → `validate_project.py`
  4. `validate_project.py` 의 `DATA_COVERAGE_END` 와 이 문서·`POLICIES_AND_SECURITY.md` §3.5·`README.md` §6 의
     만료일을 새 마지막 날로 갱신(정적 검증이 데이터 `range.end` 와 고정 기준일의 일치를 확인)
  5. `SeasonOpeningTests` 의 고정 기준일(`2027-01-31`)·마지막 날 경계를 새 시즌 경계로 갱신
  6. PR → CI → 머지 → `main` CI·Pages·원격 raw 확인 → 새 시즌 1일차 앱·위젯·알림 실기 확인

### 시즌 3 길이 선택지와 용량 전망 (2027-01-01)

시즌 3 는 **`2027-02-01`** 에 시작합니다. 2027년 2월은 28일이라 길이를 아직 고르지 않았고, 두 길이 모두 `build_season.py` 로 만들 수 있습니다.

| 선택지 | 기간 | 작품 수 | `NO.` | `range.end` | 비고 |
| --- | --- | --- | --- | --- | --- |
| **28일** | `2027-02-01` ~ `2027-02-28` | 28점 | NO. 61~88 | `2027-02-28` | 2월 한 달에 맞춤 · 시즌 4는 3월 1일 시작 |
| **30일** | `2027-02-01` ~ `2027-03-02` | 30점 | NO. 61~90 | `2027-03-02` | 다른 시즌과 같은 30점 · 3월 1~2일이 시즌 3에 포함 |

```bash
# 28일 (2/1~2/28, NO. 61~88)
python3 ios/tools/build_season.py --season 3 --draft ../drafts/season3_artworks.json \
    --start 2027-02-01 --days 28 --dry-run --key ~/.dailyart/keys/dailyart-ed25519.key
# 30일 (2/1~3/2, NO. 61~90)
python3 ios/tools/build_season.py --season 3 --draft ../drafts/season3_artworks.json \
    --start 2027-02-01 --end 2027-03-02 --dry-run --key ~/.dailyart/keys/dailyart-ed25519.key
```

- `--end` 와 `--days` 는 둘 중 하나만 주면 되고, 둘 다 주면 서로 맞는지 확인합니다(어긋나면 거부).
- **1 MiB 용량 전망** — 앱의 원격 데이터셋 상한은 `RemoteFetchPolicy.maxDatasetBytes` **1 MiB**(1,048,576 B)입니다. 지금 60점이 288,319 B(점당 약 4,805 B), 시즌 2 30점 증가분이 136,779 B입니다. 같은 속도면 90점(30일 시즌 3)이 약 425 KB(40.5%), 210점이 약 972 KB(92.7%), **240점 무렵(시즌 8)에 약 1.11 MB 로 1 MiB 를 넘습니다**. `maxArtworks` 400 은 아직 여유가 있지만 용량 벽은 먼저 옵니다. 시즌 8 전에 **상한 상향(앱 업데이트 필요)** 또는 **지난 시즌 분리** 중 하나를 정해야 합니다. 시즌 3 은 지금 상한 안에서 여유가 충분합니다.

**2/1 만료 전 준비 체크리스트 (만료 전 준비 체크리스트)** — 늦어도 `2027-01-31` 전에 끝냅니다(권장: 1월 셋째~넷째 주).

- [ ] **길이 결정** — 28일(`2027-02-28`까지, NO. 61~88) 또는 30일(`2027-03-02`까지, NO. 61~90). 정한 뒤 라인업 표·문서의 날짜를 그 길이로 통일
- [ ] **라인업·권리 확인표** — 장르·시대·소장처 분산, 작품별 작품 권리·이미지 권리 확인(§1~§2)
- [ ] **이미지** — 허용 호스트, 2,048 px·12 MiB 이하, 공유마당·자체 호스팅은 40자리 커밋 SHA URL(브랜치 경로 금지)
- [ ] **스토리·사실 대조** — 필수 표기 5요소, 미확인 일화 0건, `reviewed: true`, `teaser_hint` 에 작품명·작가명 없음
- [ ] **후보 빌드·드라이런** — `build_season.py --season 3 --start 2027-02-01 --days 28|30 --dry-run` 통과(라이브 무변경, 임시 사본에서만 `DATA_COVERAGE_END` 보정)
- [ ] **주입·재서명** — 후보를 `daily-art.json`·`ios/Shared/daily-art.json` 에 같은 바이트로 쓰고 `generated_at` 상향 → `sign` → `verify` → fixture 복사 → `validate_project.py` 통과
- [ ] **문서·상수 갱신** — `DATA_COVERAGE_END`·이 문서 만료일·`POLICIES_AND_SECURITY.md` §3.5·`ios/README.md` §6·`SeasonOpeningTests` 고정 기준일
- [ ] **PR → CI → 머지 → 실기** — 머지 뒤 `main` CI·Pages·원격 raw 확인, `2027-02-01 00:00` 이후 앱·위젯 `NO. 61`·알림 실기 확인
- [ ] **예약 리마인드** — workspace 예약 알림으로 1월 중순 착수·1월 말 마감 점검을 미리 등록해 둡니다

---

## 4. 배포 전 체크리스트

| # | 확인 | 방법 | ☐ |
| --- | --- | --- | --- |
| 1 | 작품 수 맞음(시즌 1 단독 30점 · 시즌 2 이어붙이기 60점), 날짜 구멍 없음 | `day` 를 첫날부터 하루씩 나열해 대조 (검증기가 빈 날 거부) | ☐ |
| 2 | `day` 엄격 오름차순 | 검증기 통과(역순 거부) | ☐ |
| 3 | `artwork_id`·`day` 중복 0건 | 검증기 통과 | ☐ |
| 4 | 모든 작품의 권리 확인표 작성(작품 권리·이미지 권리) | §1.2~1.4, README §5-2 | ☐ |
| 5 | 1962-12-31 이후 사망 한국 작가 0명(또는 허락 확인) | 사망 연도 재확인 | ☐ |
| 6 | 이미지 호스트가 허용목록 안 | `URLLinkPolicy.imageHosts` 대조 | ☐ |
| 7 | 이미지 URL 모두 `https` | 검증기 통과 | ☐ |
| 8 | 이미지 12 MiB 이하, 긴 변 2,048 px 권장 | 파일 크기 확인 | ☐ |
| 9 | 필수 표기 5요소 채움 | §2.4 | ☐ |
| 10 | `source.verified_at` 이 실제 확인일 | 눈으로 확인 | ☐ |
| 11 | 스토리 미확인 일화 0건, `reviewed: true` | 원문·레코드 대조 | ☐ |
| 12 | `teaser_hint` 에 작품명·작가명 없음 | 눈으로 확인 | ☐ |
| 13 | `generated_at` 상향, `range` == 첫·마지막 `day` | 이전 값과 비교 · 검증기 통과 | ☐ |
| 14 | 루트·번들 바이트 동일 | `sign`/`validate` 가 확인 | ☐ |
| 15 | `sign` → `verify` → `validate_project.py` 통과 | 명령 실행 | ☐ |
| 16 | 세 파일 한 커밋 | `git show --stat` | ☐ |
| 17 | 푸시 후 앱·위젯·지난 전시실 확인 | 실기 | ☐ |
| 18 | 시즌 2 이어붙이기: 기존 30점 원본 보존, `range.start` = `2026-12-03`, 위젯 NO. 31~60 | 이전 커밋과 기존 30점 대조 · §0.1 체크리스트 | ☐ |

## 5. 자주 나는 실패

| 증상 | 원인 | 해결 |
| --- | --- | --- |
| 앱에 새 데이터가 안 뜸 | 서명 불일치(개행·공백 변경), 번들 사본 미동기화, `generated_at` 이 같거나 과거 | `cp` → `sign` → `verify` → 커밋 순서를 다시 |
| `최신 작품을 불러오지 못해…` 가 계속 뜸 | `detail` 이 `signature`·`rollback`·`validation`·`too_large` 중 하나 | 해당 항목 고치고 재서명. 앱은 캐시로 정상 동작 중 |
| 특정 작품 이미지만 안 보임 | 호스트가 허용목록 밖, `https` 아님, 12 MiB 초과, 40 MP 초과 | 소장처 축소판으로 교체하거나 코드에 호스트 추가(앱 업데이트 필요) |
| 위젯 `NO.` 가 하루씩 어긋남 | `day` 정렬이 깨졌거나 앞 항목이 빠짐 | 배열 정렬·누락 확인 |
| 시즌 2인데 위젯 `NO.` 가 1로 돌아감 | 새 시즌 30점만으로 교체 | 이어붙이기 — 기존 30점 보존 + 30점 추가 = 60점, `range` 2026-12-03~2027-01-31 |
| 오늘 날짜인데 "지난 작품"으로 표시 | `day` 형식 오류, 시간대 문제, 오늘 항목 누락 | `YYYY-MM-DD`·`Asia/Seoul` 확인 |
| 검증기가 "루트/번들 불일치" | 한쪽만 수정 | `cp daily-art.json ios/Shared/daily-art.json` |
| 검증기가 서명 실패 | 데이터를 고친 뒤 재서명 안 함 | `sign` 다시 실행 |
| 앱이 갱신을 거부 | `generated_at` 을 올리지 않음 | 데이터를 바꿀 때마다 상향 |
