# 하루 한 점 — 개인정보 처리방침

최종 갱신: 2026-12-31

「하루 한 점」(Daily Masterpiece, 이하 "앱")은 이용자의 개인정보를 수집하지 않습니다.
이 문서는 앱이 무엇을 하지 않고, 무엇이 기기 안에만 남는지를 설명합니다.

> 이 문서는 마크다운 원본입니다. App Store Connect 에 등록하는 공개 주소는 GitHub Pages 판
> **https://yunsumin94.github.io/daily-art-data/privacy.html** 이고, 내용은 이 문서와 같습니다.
> (저장소의 `docs/privacy.html`)

## 1. 수집하지 않는 것

앱은 다음을 수집·전송·보관하지 않습니다.

- 계정, 이름, 이메일, 전화번호, 생년월일
- 위치, 연락처, 사진, 마이크, 카메라
- 광고 식별자(IDFA), 기기 고유 식별자, 사용 기록·분석 이벤트
- 결제 정보 (앱에는 인앱 결제가 없습니다)

로그인 절차가 없으며, 광고와 추적(App Tracking)을 사용하지 않습니다.
어떤 개인정보도 제3자에게 제공하거나 판매하지 않습니다.

## 2. 기기 안에만 저장되는 것

아래 항목은 앱과 위젯이 함께 쓰는 App Group 저장 공간(`group.com.dailyart.masterpiece`)에만 남고, 외부로 전송되지 않습니다.

- 내 서랍에 담은 작품 날짜 (UserDefaults, `dailyart.favorites`)
- 오늘의 카드를 뽑은 날짜 (UserDefaults, `dailyart.drawnDay`)
- 오늘의 작품 캐시(`daily-art.cache.json`)와 내려받은 작품 이미지
- 위젯 미니멀 프리뷰 이미지 (`Library/Caches/dailyart/widget_previews/{day}.jpg`, App Group 컨테이너) — 오늘의 카드를 뽑아 작품이 도착했을 때만, 앱이 이미 받아 둔 작품 이미지를 긴 변 900px 이하·300KB 이하 JPEG 한 장으로 줄여 저장합니다. 하루치 1개만 남기고 새 날짜를 저장할 때 이전 파일은 지우며, iCloud·iTunes 백업에서 제외됩니다. 그림이 없는 문학 작품은 이미지 파일 없이 앱 데이터의 발췌 글을 위젯에 보여 줍니다
- 알림 예약 상태(로컬)

앱을 삭제하면 위 데이터도 함께 삭제됩니다. 앱 안에서 별표를 해제하면 해당 날짜는 즉시 지워지고, 새 날짜의 위젯 프리뷰를 저장하면 이전 날짜 프리뷰 파일은 지워집니다.

## 3. 네트워크 요청

앱은 작품을 보여 주기 위해 다음 주소에 접속합니다.

- 작품 데이터: `https://raw.githubusercontent.com/yunsumin94/daily-art-data/main/daily-art.json` 와 그 서명 파일 `daily-art.json.sig` (공개 데이터셋과, 받은 데이터가 위·변조되지 않았는지 확인하는 Ed25519 서명)
- 작품 이미지: 각 작품의 소장처(The Met, Cleveland Museum of Art, Art Institute of Chicago, Wikimedia 등) 이미지 주소, 또는 공개 GitHub 저장소(`yunsumin94/daily-art-data`)의 이미지 파일(`raw.githubusercontent.com`). 일부 작품 이미지는 공개 GitHub 저장소에서 제공됩니다
- 작품 출처 링크: 이용자가 직접 눌렀을 때 Safari 로 열리며, 외부 사이트에 연결됩니다

이 요청에는 인터넷 연결에 필요한 일반적인 정보(IP 주소, 접속 시각, 기기·앱의 User-Agent)가 해당 서버에 전달될 수 있습니다. 앱은 이 정보를 저장하거나 별도로 수집하지 않으며, 각 서버의 처리 방식은 해당 기관(또는 GitHub)의 정책을 따릅니다.

## 4. 알림

매일 07:30 알림은 기기에서 직접 예약하는 로컬 알림입니다. 서버 푸시를 쓰지 않으며, 알림 내용에 개인정보가 담기지 않습니다. 알림 권한을 허용하지 않아도 앱의 모든 기능을 사용할 수 있습니다.

## 5. 아동

앱은 개인정보를 수집하지 않으므로 아동의 개인정보도 수집하지 않습니다. 계정·채팅·사용자 생성 콘텐츠가 없습니다.

## 6. 방침의 변경

이 방침이 바뀌면 이 문서를 갱신하고 최종 갱신일을 표시합니다. 개인정보 수집이 추가되는 경우에는 앱 업데이트 전에 별도로 안내합니다.

## 7. 호스팅 주체 · 운영자

- 운영 주체: 개인 개발자 윤수민
- 연락처: insz1375@naver.com
- 정식 주소: https://yunsumin94.github.io/daily-art-data/privacy.html

이 방침 페이지는 **GitHub Pages(`github.io`)** 로 호스팅되는 정적 페이지입니다(저장소 `docs/privacy.html`). 스크립트·쿠키·분석 도구를 쓰지 않고 개인정보를 수집하지 않습니다. 다만 페이지를 열면 호스팅 사업자인 GitHub 가 접속 IP 주소·접속 시각·User-Agent 같은 일반적인 서버 기록을 처리할 수 있고, 그 처리는 GitHub 의 개인정보처리방침을 따릅니다. 앱은 이 페이지를 자동으로 열지 않으며, 이용자가 앱 안의 링크를 직접 눌렀을 때만 Safari 로 열립니다.

## 8. 문의

- 이메일: insz1375@naver.com
- GitHub 이슈: https://github.com/yunsumin94/daily-art-data/issues

---

## English summary

The app collects no personal data. There are no accounts, ads, analytics, or tracking. Favorites, the dates each day's card was drawn, the artwork cache, a downscaled widget preview image (Library/Caches/dailyart/widget_previews/{day}.jpg — long side 900px or less, 300KB or less, one day only, excluded from backups), and notification schedules are stored only on the device (shared with the widget through an App Group) and are removed when the app is deleted. The app fetches a public artwork dataset from GitHub and artwork images from museum servers or the app's public GitHub repository (raw.githubusercontent.com/yunsumin94/daily-art-data); those servers may receive ordinary connection information such as an IP address. Notifications are scheduled locally on the device. The policy page is hosted on GitHub Pages (`github.io`) by the individual developer Yun Sumin, insz1375@naver.com; the page sets no cookies and runs no scripts. Contact: insz1375@naver.com or https://github.com/yunsumin94/daily-art-data/issues
