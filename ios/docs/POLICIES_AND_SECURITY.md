# 하루 한 점 — 보안 · 정책 · 운영 가이드

공개 저장소(`Public`)에서 앱과 데이터를 운영하며 지키는 경계와 절차입니다. 수치·상수는 실제 코드
(`RemoteFetcher.swift`, `Models.swift`, `ArtworkStore.swift`, `DatasetSignature.swift`,
`ArtworkImageView.swift`, `project.yml`)와 검증 스크립트(`validate_project.py`)에서 가져왔습니다.

> 이 문서에는 **비밀값을 쓰지 않습니다.** 개인키·토큰·서명 원문은 저장소 어디에도, 이 문서에도 없습니다.

---

## 1. 위협 모델 (무엇을 막는가)

| 위협 | 결과 | 방어 |
| --- | --- | --- |
| 저장소 침해·잘못된 커밋으로 악성/변조 데이터 배포 | 앱이 이상한 작품·문구·링크를 표시 | **Ed25519 서명 필수** — 서명이 없거나 틀리면 데이터를 받지 않고 캐시·번들 유지 |
| 과거 데이터로 되돌리는 롤백(구 시즌 재배포) | “오늘 작품”이 과거로 되감김 | `generated_at` 기준선 비교 |
| 거대 payload·압축 폭탄으로 메모리 고갈 | 앱·위젯 종료 | 1 MiB 데이터 상한, 12 MiB·40 MP 이미지 상한, ImageIO 다운샘플 |
| 데이터에 실린 악성 링크(`javascript:`·`file:`·`tel:`·커스텀 스킴) | 원치 않는 동작·외부 앱 호출 | `URLLinkPolicy` — `https`만, 자격증명·비표준 포트 거부, 이미지 호스트 허용목록 |
| 중간자 | 요청·응답 변조 | TLS 전용(ATS 기본값, 예외 없음) + 데이터 서명(전송 계층과 독립) |
| 개인정보 수집·유출 | — | 수집 자체를 하지 않음, 계정·광고·추적 없음 |
| 저장소에 키·토큰 유출 | 데이터 위조 가능 | 개인키는 저장소 바깥, `.gitignore`, 검증 스크립트가 0건 확인 |

서명은 **TLS 를 대체하지 않고 보완**합니다. GitHub·CDN·기기 어디에서 변조가 일어나도 앱은 서명이 맞는
바이트만 받습니다. 인증서 피닝(certificate pinning)은 구현하지 않았습니다.

---

## 2. 보안 경계 요약

코드 주석에 등급이 붙은 것은 P0(수집·페이로드 경계)과 P2(무결성·서명)입니다. 아래 P1 은 두 등급 사이의
검증·저장 계층을 이 문서에서 묶어 부른 이름입니다.

### P0 — 수집·페이로드 경계

| 항목 | 구현 | 값 |
| --- | --- | --- |
| 데이터 요청 | `RemoteFetchPolicy.validated` | `https`만, 호스트 `raw.githubusercontent.com` 고정, 사용자·비밀번호·비표준 포트·프래그먼트 거부 |
| 데이터 크기 | `maxDatasetBytes` | 1,048,576 B (약 1 MiB). `Content-Length` 선확인 + 스트리밍 누적 상한 |
| 서명 크기 | `DatasetSignature.maxSignatureFileBytes` | 512 B |
| 타임아웃 | `RemoteFetcher.timeout` | 요청·리소스 8 s, `waitsForConnectivity = false` |
| 세션 | `URLSessionConfiguration.ephemeral` | 쿠키·URLCache 없음, `reloadIgnoringLocalCacheData` |
| 이미지 크기 | `ImageFetchPolicy.maxBytes` / `maxPixels` | 12 MiB / 40,000,000 px (디코드 전 헤더로 확인) |
| 이미지 디코드 | `maxPixelSize` | 2,048 px 썸네일(ImageIO), 원본 전체 디코드 회피 |
| 이미지 캐시 | `diskLimitBytes` / `memoryCostLimit` | 디스크 200 MiB(오래된 순 정리) / 메모리 64 MiB·24장 |
| 이미지 호스트 | `URLLinkPolicy.imageHosts` | `images.metmuseum.org`, `images2.metmuseum.org`(Met 이미지 CDN — 두 호스트 모두 `/CRDImages/` 경로만), `www.artic.edu`, `commons.wikimedia.org`, `upload.wikimedia.org`, `thumb.wikimedia.org`(Wikimedia Commons 축소판 — `/wikipedia/commons/thumb/` 경로만), `openaccess-cdn.clevelandart.org`(클리블랜드 CC0 CDN), `raw.githubusercontent.com`(1,600px 리사이즈본 자체 호스팅 — `/yunsumin94/daily-art-data/` 경로만, 데이터셋 URL 은 40자리 커밋 SHA 고정) |
| 이미지 리다이렉트 | `ImageRedirectPolicy`·`ImageRedirectGuard` (`URLSessionTaskDelegate`) | `willPerformHTTPRedirection` 홉마다 다음 주소를 `URLLinkPolicy.safeImageURL` 로 다시 검사 — 허용 밖이면 `completionHandler(nil)` 로 차단(상대 `Location` 은 응답 주소 기준으로 푼 뒤 검사) |
| 외부 링크 | `URLLinkPolicy.safeHTTPS` | `https`만, 길이 2,048자, 자격증명 거부, 포트는 443만 |
| ATS | `project.yml`·Swift 소스 | `NSAllowsArbitraryLoads`·`NSExceptionDomains` 없음, 평문 `http://` 리터럴 0건 |
| Pages | `docs/index.html`·`docs/privacy.html` | CSP `default-src 'none'`(+`style-src`/`img-src 'self'`), `<script>` 0, 인라인 핸들러 0, `no-referrer` |

이미지 URL 은 데이터 검증에서 `https` 스킴을, 표시 단계에서 호스트 허용목록을 통과해야 합니다. 허용목록에
없는 소장처를 추가하면 이미지가 표시되지 않습니다 — 의도된 실패입니다. `raw.githubusercontent.com` 은
GitHub 전체 저장소를 내주므로 호스트 일치만으로는 부족합니다 — 앱은 자체 호스팅 저장소 경로
(`/yunsumin94/daily-art-data/`) 아래만 받고, 데이터셋에 넣는 이미지 URL 은 브랜치(`/main/`) 대신
40자리 커밋 SHA 로 고정합니다(정적 검증이 강제). `thumb.wikimedia.org`(Wikimedia Commons 축소판)도
호스트만 맞추지 않고 `/wikipedia/commons/thumb/` 경로 아래만 받습니다. Met 이미지 호스트는
`images.metmuseum.org` 가 302 로 넘겨주는 `images2.metmuseum.org` 까지 두 곳을 허용하되, 두 호스트 모두
`/CRDImages/` 경로 아래만 받습니다(`metImagePathPrefix`, 2026-12-23). 주소 검사는 첫 요청에만
적용하지 않습니다 — 리다이렉트 응답의 `Location` 마다 `safeImageURL` 을 다시 통과해야 하며, 허용 밖
호스트·스킴·경로면 그 홉에서 끊습니다(`ArtworkImageView.swift` 의 `ImageRedirectGuard`).

### P1 — 검증·저장 계층

- **서명 검증을 통과한 바이트에만** 구조 검증 적용(`DatasetValidator.decodeAndValidate`): 스키마 1.0,
  1~400점, 날짜 형식·중복, ID 중복, 길이 상한, 색상 `#RRGGBB`, `focal_point` 0~1.
- **캐시도 같은 검증**: `ArtworkStore.cachedDataset()` 이 크기·구조를 확인하고, 실패하면 파일을 지운 뒤
  번들로 폴백합니다. 손상 캐시가 화면에 닿지 않습니다.
- **원자적 교체**: 임시 파일 → `replaceItemAt`(없으면 `moveItem`). 부분 기록된 캐시가 관찰되지 않습니다.
- **파일 보호**: `.completeFileProtectionUntilFirstUserAuthentication`.
- **백업 제외**: 캐시 디렉터리·파일·이미지 캐시 모두 `isExcludedFromBackup = true`.
- **위젯 격리**: 위젯은 네트워크를 쓰지 않고 `RemoteFetcher.fetchAndCache` 를 호출하지 않습니다(정적 검증으로 강제).
- **문구·상수 회귀 방지**: 확정 카피·팔레트·딥링크·App Group 이 코드에 실제로 있는지 검사.

### P2 — 무결성·서명

| 항목 | 내용 |
| --- | --- |
| 알고리즘 | Ed25519 (`CryptoKit.Curve25519.Signing`), detached 64 B |
| 서명 대상 | 루트 `daily-art.json` **파일의 원문 바이트 그대로** (재직렬화·정규화 없음) |
| 서명 파일 | `daily-art.json.sig` — base64 한 줄, 앞뒤 공백·개행 허용, 512 B 이하 |
| 앱 공개키 | `Shared/DatasetSignature.swift` 의 `publicKeyBase64` (32 B raw/base64) — 공개 정보 |
| 개인키 | 저장소·앱·PR·문서 어디에도 없음. 저장소 바깥 파일(기본 예: 사용자 홈의 `.dailyart/keys/` 아래, mode `0600`)에만 |
| 롤백 방지 | 새 `generated_at` < 캐시·번들 최댓값 → 거부(`rollback`). 같으면 쓰기 생략(`unchanged`). 기준선이 기기 시계 +1일 초과면 손상으로 보고 제외 |
| 서명 없음 | `.sig` 가 404·410 이면 `signature_missing` 으로 **거부**(서명 필수) |
| 실패 시 | `.invalid` + 기존 캐시·번들 유지, 화면에는 안내 한 줄만 |

검증 결과 사유 문자열(`RemoteFetchResult.detail`)은 진단용이며 화면에 그대로 노출하지 않습니다:
`url_policy`, `signature_url_policy`, `public_key`, `signature_format`, `signature`, `validation`, `rollback`,
`too_large`, `http_<code>`, `no_response`, `signature_missing`, `signature_http_<code>`, `signature_too_large`,
`signature_no_response`, `unchanged`.

---

## 3. 데이터셋 서명 · 시즌 업데이트 절차

### 3.1 준비 (한 번만)

```bash
# 개인키는 저장소 바깥에 만든다 (mode 0600). 저장소 안 경로는 도구가 거부한다.
python3 ios/tools/sign_dataset.py keygen --key ~/.dailyart/keys/dailyart-ed25519.key

# 공개키(base64)를 확인해 ios/Shared/DatasetSignature.swift 의 publicKeyBase64 에 넣는다.
python3 ios/tools/sign_dataset.py public-key --key ~/.dailyart/keys/dailyart-ed25519.key

export DAILYART_SIGNING_KEY=~/.dailyart/keys/dailyart-ed25519.key
```

필요 패키지: `cryptography` (`python3 -m pip install cryptography`). 개인키는 암호화된 백업(비밀번호 관리자 등)에
한 부 더 보관합니다.

### 3.2 데이터를 고칠 때마다 (정본 순서)

```bash
# 1) 루트 daily-art.json 수정 — generated_at 을 반드시 올린다(내림 금지)
# 2) 번들 사본을 같은 바이트로 맞춘다
cp daily-art.json ios/Shared/daily-art.json

# 3) 서명 → 4) 검증 → 5) 정적 검증
python3 ios/tools/sign_dataset.py sign         # daily-art.json.sig
python3 ios/tools/sign_dataset.py verify       # 앱에 박힌 공개키로 검증
python3 ios/tools/validate_project.py          # 루트/번들 동일성 + 서명 + 개인키 0건

git add daily-art.json ios/Shared/daily-art.json daily-art.json.sig
git commit -m "data: season N ... (signed)"
```

- `sign_dataset.py` 기본값: 대상 `ios/Shared/daily-art.json`(없으면 루트), 서명 `daily-art.json.sig`,
  키는 환경변수 `DAILYART_SIGNING_KEY` — 키는 추측하지 않고 없으면 오류로 멈춥니다.
- **세 파일은 같은 커밋으로** 올립니다. 데이터만 먼저 또는 서명만 먼저 올라간 사이에 실행된 앱은 갱신을 거부하고
  캐시를 유지합니다(안전한 실패).
- 편집기·포매터가 개행·공백을 바꾸면 서명이 깨집니다. 고친 뒤에는 항상 `sign` → `verify` 를 다시 돕니다.
- `generated_at` 은 데이터를 바꿀 때마다 올립니다. 값이 같으면 앱은 “이미 가진 데이터”로 보고 캐시를 쓰지 않습니다.

### 3.3 음성 테스트

```bash
python3 ios/tools/sign_dataset.py selftest
```

JSON 1바이트 변조, 빈 JSON, 서명 1바이트 변조, 잘린 서명(63 B), 다른 키, 31 B 공개키, 상한 초과 서명 파일이
**모두 거부되어야** 통과입니다. 서명 로직을 건드렸다면 릴리스 전에 반드시 돌립니다.

### 3.4 키 교체

1. 새 키 생성 → `public-key` 로 값 확인
2. `DatasetSignature.swift` 의 `publicKeyBase64` 교체 → 새 키로 `sign`
3. **앱 업데이트와 데이터 서명을 같은 시점에** 맞춘다. 이전 릴리스 앱은 예전 공개키로 검증하므로, 앱 업데이트가
   퍼지기 전까지는 예전 키로도 서명이 유효해야 한다(그 전까지는 예전 키로 계속 서명하거나, 두 키를 모두
   받아들이는 과도기 릴리스를 먼저 낸다).
4. 개인키를 잃으면 기존 서명을 갱신할 수 없으므로 위 절차가 유일한 길이다.

### 3.5 시즌 운영

- 시즌 1: `2026-12-03 ~ 2027-01-01`, 30점. 시즌 2: `2027-01-02 ~ 2027-01-31`, 30점 — **이어붙이기 확정(2026-12-27)**.
  기존 30점을 보존한 채 뒤에 30점을 더해 총 60점, `range` 는 `2026-12-03 ~ 2027-01-31`, 위젯 `NO.` 는 31~60 이어가기
  (위젯 코드 변경 0).
- 새 시즌을 넣을 때: ① 작품별 권리 확인표 작성(§4.3) → ② 루트 JSON 에 기존 작품 보존 + 새 30점 추가(`generated_at`
  상향, `day` 오름차순·하루씩 연속 유지, `range.end` 를 마지막 `day` 로 확장) → ③ 번들 사본 동일하게 → ④ `sign`·`verify`·`validate`
  → ⑤ 세 파일 커밋·push. 자체 호스팅 이미지는 ① 이미지 커밋 push·40자리 커밋 SHA 확인 → ② 데이터 URL 주입의 2단계.
  세부 일정·검토 체크리스트는 `CURATION_GUIDE.md` §0.1.
- 앱 업데이트 없이 데이터만으로 시즌이 바뀝니다. 앱을 다시 배포할 필요는 없습니다.
- **데이터 만료일**: 현재 데이터는 **`2027-01-31`** 까지입니다. 그 뒤 `2027-02-01 00:00 KST`부터는 앱·위젯이
  `오늘 작품 준비 중` + 마지막 작품(NO. 60)으로 바뀌고 알림은 0건이 됩니다(정상 동작 — 데이터 부재). 만료 전에
  시즌 3 데이터를 이어 붙여 재서명합니다. `validate_project.py` 는 현재 날짜가 아니라 고정 기준일
  `DATA_COVERAGE_END` 와 데이터 `range.end` 의 일치만 검사하며, 갱신 절차는 `CURATION_GUIDE.md` §3.4 에 있습니다.

---

## 4. 콘텐츠 권리 · 출처 표기

### 4.1 원칙 (앱 `InfoSheetView` 와 같은 내용)

- **원본 작품의 권리**와 **이미지 파일의 권리**를 따로 확인합니다. 원본이 퍼블릭 도메인이어도 촬영·스캔 파일에는
  별도 조건이 붙을 수 있습니다.
- 원본: 작가 보호기간(대개 사후 70년, 국가·시기별 예외)과 공표 연도를 함께 확인하고, PD 가 확인된 작품만 싣습니다.
- 이미지 파일: 소장 기관이 공개한 파일의 라이선스를 **이미지마다** 확인합니다.
- **퍼블릭 도메인 · CC0**: 조건 없이 쓸 수 있어도 출처는 같은 방식으로 적습니다.
- **CC BY 4.0**: 출처 표시와 함께, 이미지를 바꿨다면 바꾼 사실도 표시해야 쓸 수 있습니다. 해당 작품은
  작품 상세 `출처 · 라이선스` 에 제공처·라이선스·원본 페이지 링크·라이선스 링크와 바꾼 내용(예: 원본을 긴 변
  1,600px로 축소)을 함께 적습니다(§4.2·`CURATION_GUIDE.md` §1.3).
- **공공누리(KOGL)**: 출처만 표시하면 되는 **제1유형만** 사용합니다. 상업적 이용을 막는 제2·제4유형은
  무료 앱이라도 쓰지 않고, 변경을 막는 제3유형은 원본을 그대로 둘 때만 씁니다.
- **변경 금지(ND) 자료**: 자르거나 색을 보정하지 않고 원본 비율 그대로 담습니다. 액자 안에서도 작품을 덧그리지 않습니다.
  크롭·색보정·프레임 합성은 제1유형·CC0·CC BY 4.0 자료에만 적용하고, CC BY 4.0 자료는 바꾼 내용을 함께 표기합니다.

### 4.2 데이터에 남기는 기록

`source` 객체가 작품별 근거를 들고 있습니다: `provider`, `license`, `rights_url`, `object_url`, `verified_at`,
`image_license`, `image_rights_url`, `api_record`, `verification`. `image.credit` 은 화면 크레딧으로 쓰입니다.
표기 위치는 세 곳입니다.

1. 작품 화면 맨 아래 `출처 · 라이선스` — 기관 · 라이선스 · 이미지 크레딧, `story.references` 링크
2. 명판 — 제목 · 작가 · 연도/재료 · 크기 · 소장처(기관 기록과 대조)
3. `정보 · 출처 원칙` 시트 — 위 원칙과 확인 방법, 문의 창구

**CC BY 4.0 자료의 표시 규칙 (2026-12-26, 시즌 2 대비)** — `source.image_license` 를 `CC BY 4.0` 으로 두고,
`source.license`(화면 표시)에도 `CC BY 4.0` 을 밝힙니다. `source.object_url` 에 원본 페이지,
`source.image_rights_url` 에 `https://creativecommons.org/licenses/by/4.0/` 를 넣고, `image.credit` 에
`CC BY 4.0` 과 바꾼 내용(예: `원본 이미지를 긴 변 1,600px로 축소`)을 적습니다. `story.references` 에는 원본 페이지와
라이선스 링크를 둡니다. 화면에는 `ContentView.sources`(`story.references` 링크와 `licenseText` = 제공처 · 라이선스 +
`image.credit`)와 명판(`PlacardView` — 작품명·작가)에 그대로 나타납니다. `validate_project.py` 가 CC BY 4.0 자료에만
이 요건을 검사합니다(시즌 1 에는 CC BY 4.0 자료가 없어 그대로 통과).

### 4.3 시즌 큐레이션 시 남길 표 (App Store 심사 대비)

작품마다: 작가 · 작품명 · 소장처 · 출처 URL · 라이선스 유형(PD · CC0 · CC BY 4.0 · 공공누리 제1~4유형) · 확인일 · 근거 링크.
`ios/README.md` §5 의 2번 항목과 같은 표입니다. 시즌 2 확정 라인업·권리 확인표는 `ios/docs/SEASON2_LINEUP.md`,
민감 작품 목록과 연령 등급 설문 검토 상태는 `ios/APP_STORE.md` §9 에 있습니다(2026-12-28 — 예술 누드는 곧바로 13+라는
단정을 하지 않고 App Store Connect 현행 연령 등급 설문 결과로 등급을 정합니다).

### 4.4 오류·권리 요청 처리

- 창구는 **공개 저장소 이슈**입니다. 앱 안에는 개인 전화번호·이메일을 넣지 않습니다(정적 검증이 확인).
- 권리자 요청이 확인되면 해당 작품을 데이터에서 내리고, 필요하면 대체 작품으로 바꿉니다. 데이터에서 빠지면
  지난 전시실·내 서랍 목록에서도 보이지 않습니다(앱 업데이트 불필요).
- 정정 이력은 커밋 메시지와 `source.verification`·`verified_at` 으로 남깁니다.

---

## 5. 개인정보 처리

| 항목 | 내용 |
| --- | --- |
| 수집 | 없음. 계정·이름·이메일·전화번호·생년월일·위치·연락처·사진·마이크·카메라·IDFA·기기 식별자·분석 이벤트·결제 정보 모두 수집하지 않음 |
| 추적·광고 | 없음 (`NSPrivacyTracking = false`, 추적 도메인 빈 배열) |
| 기기 내 저장 | `dailyart.favorites`, `dailyart.drawnDay`(App Group UserDefaults), `daily-art.cache.json`, 이미지 캐시, 위젯 미니멀 프리뷰(`Library/Caches/dailyart/widget_previews/{day}.jpg` — 긴 변 900px·300KB 이하, 하루치 1개, 백업 제외), 로컬 알림 예약 |
| 삭제 | 별 해제 시 해당 날짜 즉시 삭제, 새 날짜 프리뷰를 저장할 때 이전 프리뷰 삭제, 앱 삭제 시 함께 삭제 |
| 네트워크 | ① 데이터셋·서명 1회(GitHub raw) ② 작품 이미지(소장처 서버 또는 공개 GitHub 저장소 `raw.githubusercontent.com`) ③ 이용자가 누른 출처 링크(Safari) |
| 서버 푸시 | 없음. 07:30 알림은 기기 로컬 예약 |
| 아동 | 수집이 없으므로 아동 개인정보도 수집하지 않음. 계정·채팅·사용자 생성 콘텐츠 없음 |

`PrivacyInfo.xcprivacy` 는 **앱·위젯 두 타깃 모두**에 있고, 수집 데이터 유형 빈 배열, 추적 꺼짐,
UserDefaults 접근 사유 `CA92.1` 만 담습니다.

공개 문서는 두 곳이며 같은 내용을 유지합니다.

- 저장소 루트 `docs/index.html`(지원) · `docs/privacy.html`(개인정보 처리방침) — App Store Connect 에 등록하는 URL
- `ios/PRIVACY.md` — 같은 내용의 마크다운 원본

App Store Connect 개인정보 답변·심사 메모·`PRIVACY.md`·`PrivacyInfo.xcprivacy` 네 곳의 문구가 어긋나지 않게
`ios/README.md` §5 의 4번 항목으로 대조합니다.

지원 페이지에 공개한 연락 이메일과 GitHub 이슈는 **공개 창구**로 의도된 것이고, 앱 화면에는 넣지 않습니다.

---

## 6. 저장소 위생 규칙

공개 저장소이므로 다음은 절대 커밋하지 않습니다.

- 개인키·PEM·`.p8`·`.p12`·`.pfx`·키스토어 파일, `.env` 계열 파일
- 개인키 값이 담긴 필드, 인증서 본문
- GitHub 개인 액세스 토큰·AWS 액세스 키·OpenAI 류 API 키·Slack 토큰 등 서비스 자격 증명
  (검증 스크립트가 대표 패턴을 정규식으로 검사합니다)
- 개발자 로컬 절대 경로(예: 홈 디렉터리 전체 경로), 사내 URL, 개인 전화번호

막는 장치:

- `.gitignore`(루트·`ios/`)에 `.keys/`, `*.key`, `*.pem`, `*.p8`, `*.p12`, `.env`, `.env.*`
- `validate_project.py` 의 `check_no_private_keys()` — 저장소 전체 파일을 훑어 키 확장자·PEM 블록·개인키 필드를
  발견하면 실패
- `check_hardening()` — Swift 소스의 평문 `http://`·ATS 예외·토큰 패턴, Pages 의 `<script>`·인라인 핸들러·CSP 누락
- `check_info_sheet()` — 앱 안의 전화번호·이메일 패턴

커밋 전 습관:

```bash
python3 ios/tools/validate_project.py    # 실패하면 커밋하지 않는다
git diff --cached                        # 비밀값·로컬 경로가 섞이지 않았는지 눈으로 한 번
```

---

## 7. 로컬 개발 빌드 vs App Store 출시

### 7.1 로컬 개발 (무료 프로비저닝)

- Xcode 에 Apple ID(무료)로 로그인 → 두 타깃의 Team 을 같은 개인 팀으로 → 아이폰 연결 → Run.
- **7일마다 재설치**가 필요합니다. 위젯이 “읽을 수 없음”으로 보이면 App Group 서명이 풀린 것이므로 다시 설치합니다.
- **6일 주기로 미리 갱신합니다** — 만료를 기다리면 프로파일이 풀려 앱이 열리지 않습니다. 6일째 되는 날
  Mac 에서 `cd ios && git pull origin main && xcodegen generate` 로 최신 `main` 을 받은 뒤 Xcode 에서 **⌘R**(Run)로
  다시 설치합니다. (12/17 데일리 디벨롭 — `ios/README.md` §1·§4 3번과 같은 절차)
- App Group `group.com.dailyart.masterpiece` 가 **앱·위젯 두 타깃 모두**에 체크되어야 캐시를 공유합니다.
- 이 모드에서는 TestFlight·배포가 불가능합니다.

### 7.2 출시 준비 요약

| 항목 | 상태·조건 |
| --- | --- |
| 유료 Apple Developer Program | 필요(연 $99). 무료 계정으로는 업로드 불가 |
| Xcode / SDK | 2026-04-28 부터 업로드는 **Xcode 26 이상·iOS 26 SDK** 빌드 필수. 배포 타깃 iOS 17 은 그대로 가능 |
| App Group | 유료 팀으로 두 타깃 동일 그룹 등록 |
| AppIcon | 1024×1024, 알파 없는 RGB (`Assets.xcassets/AppIcon.appiconset`) |
| PrivacyInfo | 앱·위젯 두 타깃 |
| 필수 URL | 지원(루트 Pages) · 개인정보 처리방침(`/privacy.html`) — GitHub Pages `main` / `/docs` |
| 연령 등급 | **미정** — App Store Connect 현행 연령 등급 설문 결과로 정한다. 민감 작품 목록·연령 등급 설문 검토 상태는 `ios/APP_STORE.md` §9 (2026-12-28 정정) |
| 심사 메모 | 계정 없음, 07:30 알림은 선택, 원격 JSON·일부 이미지는 공개 GitHub 저장소, 작품은 PD · CC0 · CC BY 4.0 · 공공누리 제1유형 |
| 제출물 | 스크린샷 6.9형 6장(+6.5형 보조), 부제·설명·키워드 — `ios/APP_STORE.md` |

세부 체크리스트는 `ios/README.md` §4(실기 10항)·§5(심사 대비 4항)·§6(출시 전 목록)에 있습니다.
정적 검증은 **빌드·서명·실기 동작을 보증하지 않습니다.** Mac 빌드와 실기 확인이 마지막 관문입니다.

---

## 8. 사고 대응

| 상황 | 판단 | 조치 |
| --- | --- | --- |
| 데이터 오타·잘못된 작품 | 서명은 정상 | 데이터 수정 → `generated_at` 상향 → 재서명 → 커밋 |
| 앱이 “최신 작품을 불러오지 못해…” 표시 | 서명·구조·크기·롤백 중 하나 실패 | `detail` 확인(디버그) → `sign`/`verify`/`validate` 재실행. 앱은 캐시로 정상 동작 중이므로 급하지 않음 |
| 서명만 먼저 올라간 상태 | 데이터-서명 불일치 | 데이터 커밋을 따라 올려 맞춘다. 그 사이 앱은 갱신을 거부하고 기존 데이터 유지(안전) |
| 저장소 침해 의심 | 공격자는 서명을 만들 수 없음 | 저장소 잠금·비밀번호 변경·커밋 되돌리기. 앱은 서명 불일치로 자동 방어. 키 유출이 의심되면 §3.4 교체 |
| 개인키 유출 | 위조 가능 | 즉시 키 교체 절차(앱 업데이트 + 재서명) |
| 잘못된 데이터로 앱 크래시 | 서명이 맞아도 구조 문제 가능 | 해당 커밋 되돌리기 → 재서명. 실기 체크리스트 10번(서명 음성 테스트)으로 재현 |
| 권리 요청 | — | §4.4 |

운영 원칙 하나: **데이터를 되돌릴 때도 `generated_at` 은 올립니다.** 롤백 방지가 단조 증가에 기대므로,
과거 데이터를 그대로 다시 올리면 앱은 이를 다운그레이드로 보고 받지 않습니다.
