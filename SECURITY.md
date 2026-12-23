# 보안 정책

`하루 한 점`(Daily Masterpiece)은 매일 한 점의 퍼블릭 도메인 작품을 보여 주는 iOS 앱과, 그 앱이 읽어 가는
공개 데이터셋(`daily-art.json`)으로 이루어져 있습니다. 이 저장소는 **공개 저장소**이며, 앱은 **계정도 개인정보
수집도 없이** 동작합니다. 이 문서는 무엇을 지원하고, 취약점을 어디로 알리면 되고, 앱이 어떤 경계로 스스로를
지키는지를 정리합니다.

- 보안 설계·서명 절차·사고 대응의 상세: [`ios/docs/POLICIES_AND_SECURITY.md`](ios/docs/POLICIES_AND_SECURITY.md)
- 데이터 갱신·큐레이션 절차: [`ios/docs/CURATION_GUIDE.md`](ios/docs/CURATION_GUIDE.md)
- 개인정보 처리방침: <https://yunsumin94.github.io/daily-art-data/privacy.html>

## 지원 범위

| 대상 | 지원 |
| --- | --- |
| `main` 브랜치 | ✅ 최신 커밋 |
| iOS 앱 | ✅ iOS 17.0 이상, `main` 의 `MARKETING_VERSION`(현재 `1.0.0`) |
| App Store 배포 빌드 | ✅ 최신 출시 빌드 1개 |
| 원격 데이터셋(`daily-art.json` + `.sig`) | ✅ `main` 에 서명되어 올라간 최신본만 |
| GitHub Pages(`docs/`) | ✅ 최신 커밋 |
| 이전 데이터셋·이전 빌드·포크 | ❌ 지원하지 않음 (데이터는 서명 갱신 시 교체되고, 앱은 최신 빌드 기준으로 고칩니다) |

아직 App Store 에 출시된 빌드가 없습니다. 출시 전에는 `main` 이 유일한 지원 대상입니다.

## 취약점 제보

**공개 이슈에 제로데이·익스플로잇·재현 코드를 올리지 마세요.** 아래 비공개 경로를 씁니다.

1. **GitHub 비공개 취약점 제보(권장)** — 저장소 **Security** 탭 → **Report a vulnerability**.
   GitHub Private Vulnerability Reporting 으로 접수되며, 저장소 관리자만 볼 수 있습니다.
2. **공개 지원 이메일** — **insz1375@naver.com** (지원 페이지 <https://yunsumin94.github.io/daily-art-data/> 에
   공개된 주소). 제목 앞에 `[SECURITY]` 를 붙여 주세요.

같이 알려 주시면 좋은 것:

- 영향 받는 대상과 버전(앱 빌드·커밋 해시·데이터셋 `generated_at` 중 해당하는 것)
- 재현 절차와 환경(iOS 버전·기기, 시뮬레이터 여부)
- 영향의 종류 — 데이터 위조·표시, 임의 링크 열기, 크래시·메모리 고갈, 개인정보 노출, 저장소 비밀값 유출 등
- 가능하면 최소 재현(PoC). 실제 작품 데이터나 다른 사람의 정보는 넣지 마세요.

## 응답

개인이 여가 시간에 운영하는 프로젝트입니다. 아래는 **목표**이며 보장이 아닙니다.

| 단계 | 목표 |
| --- | --- |
| 접수 확인 | 7일 이내 |
| 심각도 판단·수정 계획 회신 | 14일 이내 |
| 수정 배포 | 심각도에 따라 협의 (앱 업데이트는 App Store 심사 일정, 데이터 문제는 재서명·푸시로 며칠) |

- 공개 시점은 **수정이 배포된 뒤** 제보자와 상의해 정합니다. 원하시면 이 문서나 릴리스 노트에 크레딧을 남깁니다.
- 제보 내용은 취약점 처리 목적에만 쓰고 다른 곳에 공개하지 않습니다.
- 이미 공개된 이슈·블로그로 알려진 문제라도 알려 주시면 확인합니다.

## 범위

**신고 대상**

- iOS 앱·위젯 코드(`ios/DailyMasterpieceApp/`, `ios/DailyMasterpieceWidget/`, `ios/Shared/`)
- 원격 데이터 수용 경계 — 서명 검증, 스키마 검증, 크기·스킴·호스트 제한, 롤백 판정
- 이미지 파이프라인 — 크기·픽셀 상한, 다운샘플, 캐시 경계
- GitHub Pages 페이지(`docs/`) — CSP, 외부 요청 0건 원칙
- 저장소 위생 — 키·토큰·개인정보가 커밋되었을 가능성

**범위 밖**

- 작품의 저작권·출처 표기 오류 → 공개 저장소 이슈 또는 지원 페이지의 권리 문의 창구
  (처리 절차: [`ios/docs/POLICIES_AND_SECURITY.md`](ios/docs/POLICIES_AND_SECURITY.md) §4.4)
- iOS·App Store·SwiftUI/WidgetKit 등 Apple 플랫폼 자체의 문제 → Apple 에 제보
- 소장처(The Met, Art Institute of Chicago, Wikimedia, Library of Congress 등) 사이트의 문제
- 탈옥·루팅 기기, 기기 소유자가 직접 앱 번들을 변조한 환경
- 기기 도난·물리적 접근, 스크린샷·화면 녹화

## 앱 보안 설계 요약

| 경계 | 구현 |
| --- | --- |
| 원격 데이터 | `https` 전용, 호스트 `raw.githubusercontent.com` 고정, 자격증명·비표준 포트·프래그먼트 거부, 스트리밍 **1 MiB** 상한, 8초 타임아웃, `ephemeral` 세션(쿠키·URLCache 없음) |
| 무결성 | **Ed25519 detached 서명 필수** — 앱에 내장한 공개키로 JSON 원문 바이트를 검증. 서명이 없거나 틀리면 데이터를 받지 않고 기존 캐시·번들 유지 |
| 롤백 방지 | `generated_at` 이 캐시·번들의 최댓값보다 과거면 거부. 같으면 쓰기 생략, 기준선이 기기 시계보다 1일 이상 미래면 손상으로 제외 |
| 스키마 | `schema_version 1.0`, 작품 1~400점, `day`·`artwork_id` 중복 금지, 필드 길이 상한, 색상 `#RRGGBB`, 좌표 0~1 |
| 외부 링크 | `https` 만, 443 포트, 2,048자 이하. 이미지 호스트는 `URLLinkPolicy.imageHosts` 허용목록 8곳뿐(Met 이미지 `images`·`images2`, `www.artic.edu`, `commons.wikimedia.org`, `upload.wikimedia.org` + Wikimedia Commons 축소판·클리블랜드 CC0 CDN·자체 호스팅 raw). `raw.githubusercontent.com` 은 `/yunsumin94/daily-art-data/` 경로만, `thumb.wikimedia.org` 는 `/wikipedia/commons/thumb/` 경로만, Met 이미지 두 호스트(`images.metmuseum.org`·`images2.metmuseum.org`)는 `/CRDImages/` 경로만 받고, 데이터셋 이미지 URL 은 40자리 커밋 SHA 로 고정. 이미지 리다이렉트는 홉마다 `safeImageURL` 로 다음 주소를 다시 검사해 허용 밖이면 끊습니다 |
| 이미지 | 12 MiB·40 MP 상한을 디코드 전에 확인하고 2,048 px 로 다운샘플. 캐시는 200 MiB·백업 제외 |
| 저장 | App Group 캐시는 원자적 교체, 파일 보호 등급 적용, 읽을 때도 같은 검증 통과 |
| 전송 | ATS 예외 없음(`NSAllowsArbitraryLoads`·`NSExceptionDomains` 미사용), 평문 `http://` 리터럴 0건 |
| 위젯 | 네트워크 요청 **0회** — App Group 캐시(없으면 번들)만 읽음 |
| 개인정보 | 수집 없음. 계정·광고·추적·분석 도구 없음. 저장은 기기 안 `dailyart.favorites`·`dailyart.drawnDay`·캐시·로컬 알림 예약뿐 |
| 비밀값 | 서명 개인키는 저장소 바깥에만. 저장소에 키·PEM·토큰이 없는지 정적 검증이 확인 |

**서명은 TLS 를 대체하지 않고 보완합니다.** GitHub·CDN·기기 어디에서 바이트가 바뀌어도 앱은 서명이 맞는
데이터만 받습니다.

### 알려진 한계

- **인증서 피닝(certificate pinning)은 하지 않았습니다.** 전송 구간은 ATS 기본값(TLS)에 맡기고, 데이터
  무결성은 서명으로 따로 보장합니다.
- 서버 푸시가 없습니다. 07:30 알림은 기기 안에서 예약하는 로컬 알림입니다.
- 앱은 원격 데이터를 받지 못해도 번들 데이터로 계속 동작합니다(안전한 실패). 다만 이때는 새 시즌 데이터가
  보이지 않습니다.
- 데이터는 공개 저장소의 `main` 에서만 받습니다. 저장소가 탈취되면 공격자는 데이터를 바꿀 수 있지만
  **서명을 만들 수는 없으므로** 앱은 이를 거부합니다. 서명 개인키가 유출된 경우에만 위조가 가능하며,
  그때는 키 교체 절차(앱 업데이트 + 재서명)를 따릅니다.

## 저장소 위생

이 저장소에는 개인키·PEM·`.p8`·`.p12`·자격 증명 파일·토큰·개인 전화번호·개발자 로컬 절대 경로를 올리지
않습니다. `python3 ios/tools/validate_project.py` 가 다음을 확인하며, 하나라도 걸리면 실패합니다.

- 개인키로 보이는 확장자(`*.key`·`*.pem`·`*.p8`·`*.p12` 등), PEM 개인키 블록, 개인키 값 필드
- Swift 소스의 평문 `http://`, ATS 예외 키, 대표적인 토큰 패턴(GitHub·AWS·Slack·API 시크릿)
- 앱 화면 안의 전화번호·이메일 패턴
- Pages 의 `<script>`·인라인 이벤트 핸들러·CSP 누락

## 신고해 주신 분께

이 프로젝트는 한 사람이 만드는 작은 앱입니다. 오탈자·링크 오류 같은 내용은 공개 이슈로, 보안 문제는 위의
비공개 경로로 알려 주세요. 모두 읽고 답변드립니다.
