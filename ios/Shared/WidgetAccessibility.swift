//
//  WidgetAccessibility.swift
//  하루 한 점 (Daily Masterpiece) — 홈 화면 위젯의 VoiceOver 문구 (앱·위젯 공용)
//
//  2026-12-18 데일리 디벨롭 제안 2.
//  1안 위젯은 글자까지 전부 `Canvas` 로 그려서 접근성 요소가 하나도 없습니다.
//  (WWDC21 — Canvas 는 도형의 집합이라 기본 접근성 요소가 없고, 라벨을 주면 요소가 생깁니다.
//   HIG — 래스터화된 글자에는 접근성 대체 수단이 필요합니다.)
//  그래서 `HoyWidgetCard`·`HoyTintedCard` 에 `.accessibilityElement(children: .ignore)` 와
//  아래 라벨·힌트를 붙입니다. 위젯은 커스텀 접근성 액션이 동작하지 않아(WWDC24) 라벨·힌트만 씁니다.
//
//  봉투 톤 유지 — 봉투(아직 안 뽑은 상태)에서는 작품 제목·작가명 없이 도착 안내 + 작품 번호·날짜만 읽습니다.
//  2026-12-26 — 오늘의 카드를 뽑아 위젯이 작품을 보여 주는 '열린 상태'에서는 `openedLabel` 로
//  작품 제목과 장르를 읽습니다. 문구 생성은 순수 함수라 단위 테스트(`WidgetAccessibilityTests`)로 고정합니다.
//

import Foundation

enum WidgetAccessibility {
    /// 위젯 이름 — 앱·위젯이 같은 값을 씁니다.
    static let brand = "하루 한 점"

    /// 탭했을 때 무슨 일이 일어나는지는 라벨이 아니라 hint 로 안내합니다.
    static let hint = "탭하면 오늘의 작품을 엽니다"

    /// 준비 중(미오픈·시즌 전) 위젯의 도착 안내.
    static let pendingSentence = "오늘의 작품을 준비 중이에요"

    /// VoiceOver 가 한 번에 읽는 라벨.
    ///  예) `하루 한 점. 오늘의 글 한 편이 도착했어요. NO. 16 · 12월 18일.`
    ///  준비 중이면 작품 번호 없이 `하루 한 점. 오늘의 작품을 준비 중이에요. 1월 1일.`
    static func label(genre: Genre, number: Int, dayKey: String, pending: Bool) -> String {
        var parts: [String] = [brand + "."]
        parts.append(pending ? pendingSentence + "." : arrivalSentence(for: genre))
        if let tail = dateTail(number: number, dayKey: dayKey, pending: pending) {
            parts.append(tail)
        }
        var sentence = parts.joined(separator: " ")
        if !sentence.hasSuffix(".") { sentence += "." }
        return sentence
    }

    /// 열린 상태(오늘의 카드를 뽑은 뒤) VoiceOver 가 한 번에 읽는 라벨 — 도착 안내 대신 작품 제목과 장르.
    ///  예) `하루 한 점. 회화 「별이 빛나는 밤」.`
    /// 제목이 비어 있으면 도착 안내로 조용히 되돌아갑니다.
    static func openedLabel(title: String, genre: Genre) -> String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return brand + ". " + arrivalSentence(for: genre) }
        return "\(brand). \(genre.koreanLabel) 「\(trimmed)」."
    }

    /// 장르별 도착 문구 (`Genre.arrivalMain` 의 두 줄을 한 문장으로 폅니다).
    static func arrivalSentence(for genre: Genre) -> String {
        let lines = genre.arrivalMain
            .split(separator: "\n", omittingEmptySubsequences: true)
            .map { String($0).trimmingCharacters(in: .whitespaces) }
        return lines.joined(separator: " ")
    }

    /// `12월 18일` — 날짜 키를 읽을 수 없으면 nil 입니다.
    static func monthDayLabel(_ dayKey: String) -> String? {
        guard let parts = KST.components(of: dayKey),
              let month = parts.month,
              let day = parts.day else { return nil }
        return "\(month)월 \(day)일"
    }

    /// 작품 번호 · 날짜 줄. 준비 중이면 번호 없이 날짜만, 읽을 값이 없으면 nil 입니다.
    static func dateTail(number: Int, dayKey: String, pending: Bool) -> String? {
        let date = monthDayLabel(dayKey)
        if pending { return date }
        guard number > 0, let date else { return nil }
        return "NO. \(String(format: "%02d", number)) · \(date)"
    }
}
