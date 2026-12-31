//
//  WidgetTimeline.swift
//  하루 한 점 (Daily Masterpiece) — 위젯 타임라인 계획 (앱·위젯 공용)
//
//  2026-12-31 데일리 디벨롭 제안 1 ⓐ — 시즌 2 개막(2027-01-02) 경계 '리허설' 테스트.
//  위젯 타임라인이 보여 줄 날짜(오늘 + 다음 이틀)와 그 날짜의 작품 선택을 순수 함수로 꺼내
//  `now` 를 주입할 수 있게 합니다. `DailyArtProvider.getTimeline` 이 이 함수를 그대로 쓰므로
//  테스트가 고정 KST 시각으로 검증하는 경로와 위젯이 실제로 그리는 경로가 같습니다.
//
//  프로덕션 동작은 그대로입니다 — 기본 `now` 는 호출하는 쪽(DailyArtProvider)이 `Date()` 를 넘기고,
//  날짜 규칙(오늘 = now, 다음 이틀 = 그날 00:00 KST, 다음 갱신 = 다음 날 00:01 KST)도 기존과 같습니다.
//

import Foundation

enum WidgetTimeline {
    /// 타임라인 엔트리 수 — 오늘 + 다음 이틀(자정 갱신이 지연돼도 카드가 하루 늦게 바뀌지 않게).
    static let dayCount = 3

    /// 위젯 타임라인 엔트리 하나의 계산 결과 — 그 시각에 보여 줄 날짜와 작품.
    struct Slot {
        /// 엔트리 시각 (오늘은 `now` 그대로, 다음 날들은 그날 00:00 KST)
        let date: Date
        /// 위젯이 열어 둘 봉투·딥링크의 날짜 키 — 작품이 있으면 `resolved.shownDay`(준비 중이면 마지막 작품 날짜,
        /// 데이터가 비었으면 그 시각의 날짜 KST)
        let dayKey: String
        /// 그 시각의 오늘 작품 해석 (`resolveEntry`). 데이터가 비었으면 nil
        let resolved: ResolvedEntry?
        /// 오늘 날짜의 작품이 없어 '준비 중' 상태인지 (`!resolved.exact`)
        let pending: Bool
    }

    /// 엔트리 시각 — 오늘(offset 0)은 `now` 그대로, 그 뒤는 그 날 00:00 KST.
    /// (2026-12-31 이전 `DailyArtProvider.getTimeline` 의 루프와 같은 규칙)
    static func entryDates(now: Date, count: Int = dayCount) -> [Date] {
        let calendar = KST.calendar
        return (0..<max(0, count)).compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: offset, to: now) else { return nil }
            return offset == 0 ? now : calendar.startOfDay(for: day)
        }
    }

    /// 한 시각의 슬롯 — `now` 시점의 오늘 작품을 KST 규칙(`ArtworkStore.resolveEntry`)으로 고릅니다.
    static func slot(for date: Date, dataset: Dataset) -> Slot {
        let resolved = ArtworkStore.resolveEntry(in: dataset, now: date)
        return Slot(
            date: date,
            dayKey: resolved?.shownDay ?? KST.dayKey(from: date),
            resolved: resolved,
            pending: resolved.map { !$0.exact } ?? true
        )
    }

    /// 타임라인 전체 — `now` 부터 오늘 + 다음 이틀의 슬롯.
    static func slots(now: Date, dataset: Dataset, count: Int = dayCount) -> [Slot] {
        entryDates(now: now, count: count).map { slot(for: $0, dataset: dataset) }
    }

    /// 다음 타임라인 갱신 시각 — 다음 날 00:01 KST.
    static func refreshDate(after now: Date) -> Date {
        KST.nextMidnight(after: now)
    }
}
