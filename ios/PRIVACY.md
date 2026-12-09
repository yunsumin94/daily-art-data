# 하루 한 점 — 개인정보 처리방침

최종 갱신: 2026-12-09

「하루 한 점」(Daily Masterpiece, 이하 "앱")은 이용자의 개인정보를 수집하지 않습니다.
이 문서는 앱이 무엇을 하지 않고, 무엇이 기기 안에만 남는지를 설명합니다.

## 1. 수집하지 않는 것

앱은 다음을 수집·전송·보관하지 않습니다.

- 계정, 이름, 이메일, 전화번호, 생년월일
- 위치, 연락처, 사진, 마이크, 카메라
- 광고 식별자(IDFA), 기기 고유 식별자, 사용 기록·분석 이벤트
- 결제 정보 (앱에는 인앱 결제가 없습니다)

로그인 절차가 없으며, 광고와 추적(App Tracking)을 사용하지 않습니다.
어떤 개인정보도 제3자에게 제공하거나 판매하지 않습니다.

## 2. 기기 안에만 저장되는 것

아래 항목은 앱과 위젯이 함께 쓰는 App Group 저장 공간에만 남고, 외부로 전송되지 않습니다.

- 내 서랍에 담은 작품 날짜
- 오늘의 카드를 뽑은 날짜
- 오늘의 작품 캐시(JSON)와 내려받은 작품 이미지
- 알림 예약 상태(로컬)

앱을 삭제하면 위 데이터도 함께 삭제됩니다. 앱 안에서 별표를 해제하면 해당 날짜는 즉시 지워집니다.

## 3. 네트워크 요청

앱은 작품을 보여 주기 위해 다음 주소에 접속합니다.

- 작품 데이터: `https://raw.githubusercontent.com/yunsumin94/daily-art-data/main/daily-art.json` (공개 데이터셋)
- 작품 이미지: 각 작품의 소장처(The Met, Art Institute of Chicago, Wikimedia 등) 이미지 주소
- 작품 출처 링크: 이용자가 직접 눌렀을 때 Safari 로 열립니다

이 요청에는 인터넷 연결에 필요한 일반적인 정보(IP 주소, 접속 시각, 기기·앱의 User-Agent)가 해당 서버에 전달될 수 있습니다. 앱은 이 정보를 저장하거나 별도로 수집하지 않으며, 각 서버의 처리 방식은 해당 기관의 정책을 따릅니다.

## 4. 알림

매일 07:30 알림은 기기에서 직접 예약하는 로컬 알림입니다. 서버 푸시를 쓰지 않으며, 알림 내용에 개인정보가 담기지 않습니다. 알림 권한을 허용하지 않아도 앱의 모든 기능을 사용할 수 있습니다.

## 5. 아동

앱은 개인정보를 수집하지 않으므로 아동의 개인정보도 수집하지 않습니다. 계정·채팅·사용자 생성 콘텐츠가 없습니다.

## 6. 방침의 변경

이 방침이 바뀌면 이 문서를 갱신하고 최종 갱신일을 표시합니다. 개인정보 수집이 추가되는 경우에는 앱 업데이트 전에 별도로 안내합니다.

## 7. 문의

https://github.com/yunsumin94/daily-art-data/issues

---

## English summary

The app collects no personal data. There are no accounts, ads, analytics, or tracking. Favorites, the dates each day's card was drawn, the artwork cache, and notification schedules are stored only on the device (shared with the widget through an App Group) and are removed when the app is deleted. The app fetches a public artwork dataset from GitHub and artwork images from museum servers; those servers may receive ordinary connection information such as an IP address. Notifications are scheduled locally on the device. Contact: https://github.com/yunsumin94/daily-art-data/issues
