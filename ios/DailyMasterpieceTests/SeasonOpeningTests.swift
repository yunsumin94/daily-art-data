//
//  SeasonOpeningTests.swift
//  DailyMasterpieceTests — 시즌 2 개막(2027-01-02) 경계 '리허설' 테스트 (2026-12-31 제안 1 ⓐ)
//
//  실제 번들 데이터(60점 = 시즌 1 30 + 시즌 2 30, 2026-12-03 ~ 2027-01-31)를 고정 KST 시각으로
//  넘겨, 개막 자정 전후의 작품 선택(resolveEntry) · 07:30 알림 계획(NotificationScheduler.plan) ·
//  위젯 타임라인/열린 프리뷰(WidgetTimeline · WidgetPreviewStore) · 지난 전시실 개수 · 푸터 문구를
//  검증합니다. `Date()`(실행 시각)를 쓰지 않으므로 언제 돌려도 같은 결과가 나옵니다.
//
//  주의 — '지금 날짜가 데이터 만료(2027-01-31)에 가깝다'를 현재 시각으로 판정하는 가드는 넣지 않습니다.
//  시간이 지나면 저절로 깨지는 CI 실패 가드는 부적절하다는 GPT 검토(12/31)에 따라, 데이터 범위는
//  고정 기준일로만 확인하고 만료 뒤 갱신 절차는 문서(docs/CURATION_GUIDE.md §3.4 · README §6)에 둡니다.
//

import Foundation
import XCTest

@testable import DailyMasterpiece

final class SeasonOpeningTests: XCTestCase {
    private var dataset: Dataset!

    override func setUpWithError() throws {
        dataset = try XCTUnwrap(
            ArtworkStore.bundledDataset(),
            "앱 번들에 daily-art.json 이 없습니다 (60점 번들 데이터가 있어야 개막 경계를 리허설합니다)"
        )
    }

    // MARK: - 도우미

    /// 고정 KST 시각 — 기기·러너 시간대와 무관하게 같은 순간을 만듭니다.
    private func kst(_ day: String, _ hour: Int, _ minute: Int = 0) -> Date {
        guard let date = KST.dateTime(dayKey: day, hour: hour, minute: minute) else {
            XCTFail("KST 시각을 만들지 못했습니다: \(day) \(hour):\(minute)")
            return Date(timeIntervalSince1970: 0)
        }
        return date
    }

    /// 화면 아래 푸터 한 줄 — `ContentView` 의 `isPast`·`isPending` 과 같은 규칙입니다.
    private func footer(_ resolved: ResolvedEntry) -> String {
        FooterCopy.note(
            isPast: resolved.isPast,
            isPending: !resolved.exact && !resolved.isPast,
            index: resolved.index,
            total: resolved.total,
            shownDay: resolved.shownDay
        )
    }

    private func resolved(at now: Date, file: StaticString = #filePath, line: UInt = #line) throws -> ResolvedEntry {
        try XCTUnwrap(ArtworkStore.resolveEntry(in: dataset, now: now), "오늘 작품 해석이 비었습니다", file: file, line: line)
    }

    // MARK: - 데이터 범위 (고정 기준일 — 실행 시각과 무관)

    func testBundledDatasetCoversDocumentedSeasonRangeThroughJanuary31() {
        XCTAssertEqual(dataset.artworks.count, 60, "시즌 1 30 + 시즌 2 30 = 60점이어야 합니다")
        XCTAssertEqual(dataset.range.start, "2026-12-03")
        XCTAssertEqual(
            dataset.range.end,
            "2027-01-31",
            "문서화된 데이터 마지막 날(2027-01-31)입니다 — 다음 시즌을 이어 붙이면 검증기·문서의 만료일도 함께 고칩니다"
        )
        XCTAssertEqual(dataset.artworks.first?.day, "2026-12-03")
        XCTAssertEqual(dataset.artworks.last?.day, "2027-01-31")
        XCTAssertEqual(dataset.artworks[28].day, "2026-12-31")
        XCTAssertEqual(dataset.artworks[29].day, "2027-01-01")
        XCTAssertEqual(dataset.artworks[30].day, "2027-01-02")
        XCTAssertEqual(dataset.artworks[59].day, "2027-01-31")
    }

    // MARK: - 2026-12-31 08:30 — 개막 이틀 전 아침 (NO. 29)

    func testOpeningEveMorningOnDecember31SelectsNo29AndSchedules31Notifications() throws {
        let now = kst("2026-12-31", 8, 30)
        let today = try resolved(at: now)

        XCTAssertTrue(today.exact)
        XCTAssertEqual(today.status.rawValue, ResolvedEntry.Status.today.rawValue)
        XCTAssertEqual(today.shownDay, "2026-12-31")
        XCTAssertEqual(today.index, 28)
        XCTAssertEqual(today.total, 60)
        XCTAssertEqual(today.artworkNumber, 29, "NO. 29 — 60")
        XCTAssertEqual(today.entry.artworkID, "wikisource-tennyson-bells")
        XCTAssertEqual(today.entry.genre, .literature)
        XCTAssertEqual(footer(today), "내일 00:00, 새 작품이 도착해요")

        // 오늘 07:30 은 이미 지났으므로 건너뛰고, 내일부터 마지막 날까지 31건.
        let planned = NotificationScheduler.plan(dataset: dataset, now: now, limit: NotificationScheduler.maxPending)
        XCTAssertEqual(planned.count, 31)
        XCTAssertEqual(planned.first?.identifier, "dailyart-2027-01-01")
        XCTAssertEqual(planned.first?.day, "2027-01-01")
        XCTAssertEqual(planned.last?.identifier, "dailyart-2027-01-31")
        XCTAssertEqual(planned.last?.day, "2027-01-31")
        XCTAssertEqual(
            planned.map(\.identifier),
            (1...31).map { String(format: "dailyart-2027-01-%02d", $0) },
            "내일부터 1/31까지 하루도 빠짐없이 예약합니다"
        )
        XCTAssertTrue(planned.allSatisfy { $0.title == "오늘의 작품이 도착했어요" })
        XCTAssertFalse(planned.contains { $0.day == "2026-12-31" }, "지난 07:30 알림은 다시 예약하지 않습니다")
    }

    func testNotificationPlanRespectsBudgetAndLimitAtOpeningEve() {
        let now = kst("2026-12-31", 8, 30)

        let five = NotificationScheduler.plan(dataset: dataset, now: now, limit: 5)
        XCTAssertEqual(
            five.map(\.day),
            ["2027-01-01", "2027-01-02", "2027-01-03", "2027-01-04", "2027-01-05"],
            "예산이 적으면 가까운 날짜부터 채웁니다"
        )
        XCTAssertTrue(NotificationScheduler.plan(dataset: dataset, now: now, limit: 0).isEmpty)
        XCTAssertEqual(
            NotificationScheduler.plan(dataset: dataset, now: now, limit: 60).count,
            31,
            "예산 60건(maxPending) 안에 남은 31건이 모두 들어갑니다"
        )
        XCTAssertTrue(NotificationScheduler.plan(dataset: .empty, now: now, limit: 60).isEmpty)
    }

    // MARK: - 2027-01-01 00:00 — 새해 자정 (NO. 30, 시즌 1 마지막 문학)

    func testNewYearsDayMidnightShowsNo30LiteratureWithExcerptPreview() throws {
        let now = kst("2027-01-01", 0, 0)
        let today = try resolved(at: now)

        XCTAssertTrue(today.exact)
        XCTAssertEqual(today.shownDay, "2027-01-01")
        XCTAssertEqual(today.index, 29)
        XCTAssertEqual(today.artworkNumber, 30, "NO. 30 — 60")
        XCTAssertEqual(today.entry.artworkID, "wikisource-browning-spring")
        XCTAssertEqual(today.entry.genre, .literature)
        XCTAssertEqual(
            footer(today),
            "내일 00:00, 새 작품이 도착해요",
            "1/1 은 시즌 1 마지막 날이 아닙니다 — '이번 시즌의 마지막' 문구는 1/31 에만"
        )

        // 문학은 이미지 파일 없이 발췌 글로 위젯 열린 프리뷰를 그립니다.
        let excerpt = WidgetExcerpt.snippet(from: today.entry.extras?.textExcerpt)
        XCTAssertFalse(excerpt.isEmpty, "NO. 30 은 발췌가 있어야 위젯에서 열린 상태로 보입니다")
        XCTAssertEqual(
            WidgetPreviewStore.openedPreviewKind(
                isOpened: true,
                genre: today.entry.genre,
                hasPreviewImage: false,
                excerpt: excerpt
            ),
            .literature
        )
        XCTAssertFalse(WidgetPreviewStore.usesPreviewImage(for: .literature))
    }

    func testNewYearsDayMorningPlans30NotificationsFromJanuary2() {
        // 1/1 00:00 — 오늘 07:30 포함 31건(1/1~1/31)
        XCTAssertEqual(
            NotificationScheduler.plan(dataset: dataset, now: kst("2027-01-01", 0, 0), limit: 60).count,
            31
        )
        // 1/1 08:00 — 오늘 07:30 이 지나 1/2~1/31 30건
        let planned = NotificationScheduler.plan(dataset: dataset, now: kst("2027-01-01", 8, 0), limit: 60)
        XCTAssertEqual(planned.count, 30)
        XCTAssertEqual(planned.first?.identifier, "dailyart-2027-01-02")
        XCTAssertEqual(planned.last?.identifier, "dailyart-2027-01-31")
    }

    // MARK: - 2027-01-02 00:00 — 시즌 2 개막 자정 (NO. 31)

    func testSeasonTwoOpeningMidnightSelectsNo31() throws {
        let now = kst("2027-01-02", 0, 0)
        let today = try resolved(at: now)

        XCTAssertTrue(today.exact, "개막 자정부터 새 시즌 작품이 정확히 오늘로 선택됩니다")
        XCTAssertEqual(today.status.rawValue, ResolvedEntry.Status.today.rawValue)
        XCTAssertEqual(today.shownDay, "2027-01-02")
        XCTAssertEqual(today.index, 30)
        XCTAssertEqual(today.total, 60)
        XCTAssertEqual(today.artworkNumber, 31, "NO. 31 — 60 (시즌 번호 리셋 없이 이어가기)")
        XCTAssertEqual(today.entry.artworkID, "cleveland-1997.148")
        XCTAssertEqual(today.entry.genre, .painting)
        XCTAssertEqual(today.entry.title, "호랑이 가족도")
        XCTAssertEqual(footer(today), "내일 00:00, 새 작품이 도착해요")

        // 위젯 봉투의 번호·날짜 줄과 VoiceOver 라벨.
        XCTAssertEqual(WidgetAccessibility.dateTail(number: 31, dayKey: "2027-01-02", pending: false), "NO. 31 · 1월 2일")
        XCTAssertEqual(
            WidgetAccessibility.label(genre: .painting, number: 31, dayKey: "2027-01-02", pending: false),
            "하루 한 점. 오늘의 그림 한 점이 도착했어요. NO. 31 · 1월 2일."
        )
    }

    func testSeasonTwoOpeningMidnightSchedules30Notifications() {
        let planned = NotificationScheduler.plan(dataset: dataset, now: kst("2027-01-02", 0, 0), limit: 60)

        XCTAssertEqual(planned.count, 30, "개막 자정에는 1/2~1/31 30건")
        XCTAssertEqual(
            planned.map(\.identifier),
            (2...31).map { String(format: "dailyart-2027-01-%02d", $0) }
        )
        XCTAssertEqual(planned.first?.body, Genre.painting.notificationTeaser, "개막 첫 알림 본문은 회화 티저")
        XCTAssertFalse(planned.contains { $0.day == "2027-01-01" }, "시즌 1 마지막 날 알림은 지나갔습니다")
    }

    func testSeasonTwoOpeningMidnightPastRoomShows30WithoutLoadMore() {
        let now = kst("2027-01-02", 0, 0)
        let allPast = ArtworkStore.pastEntries(in: dataset, now: now, limit: nil)
        let capped = ArtworkStore.pastEntries(in: dataset, now: now)

        XCTAssertEqual(allPast.count, 30, "개막 자정의 지난 전시실은 시즌 1 30점(12/03~01/01)")
        XCTAssertEqual(capped.count, 30, "기본 상한 30점과 같습니다")
        XCTAssertEqual(allPast.first?.day, "2027-01-01")
        XCTAssertEqual(allPast.last?.day, "2026-12-03")
        XCTAssertFalse(allPast.contains { $0.day == "2027-01-02" }, "오늘(NO. 31)은 지난 전시실에 들어오지 않습니다")

        let shown = ArtworkStore.pastRoomShownCount(expandedTo: ArtworkStore.pastRoomLimit, total: allPast.count)
        XCTAssertEqual(shown, 30)
        XCTAssertEqual(ArtworkStore.pastRoomLoadMoreCount(total: allPast.count, shown: shown), 0, "더 보기 버튼이 없습니다")
        XCTAssertEqual(
            ArtworkStore.pastRoomSummaryText(total: allPast.count, shown: shown),
            "지나간 날의 작품을 다시 꺼내 봅니다. 최근 30점."
        )
    }

    // MARK: - 2027-01-02 08:00 — 개막일 아침

    func testSeasonTwoOpeningMorning() throws {
        let now = kst("2027-01-02", 8, 0)
        let today = try resolved(at: now)

        XCTAssertTrue(today.exact)
        XCTAssertEqual(today.shownDay, "2027-01-02")
        XCTAssertEqual(today.artworkNumber, 31)
        XCTAssertEqual(today.entry.artworkID, "cleveland-1997.148")
        XCTAssertEqual(footer(today), "내일 00:00, 새 작품이 도착해요")

        let planned = NotificationScheduler.plan(dataset: dataset, now: now, limit: 60)
        XCTAssertEqual(planned.count, 29, "개막일 07:30 이 지나 1/3~1/31 29건")
        XCTAssertEqual(planned.first?.day, "2027-01-03")
        XCTAssertEqual(planned.last?.day, "2027-01-31")

        XCTAssertEqual(ArtworkStore.pastEntries(in: dataset, now: now, limit: nil).count, 30)
    }

    // MARK: - 2027-01-03 — 지난 전시실 31점 + 더 보기 1점

    func testJanuaryThirdPastRoomShows31WithOneMore() throws {
        let now = kst("2027-01-03", 8, 0)
        let today = try resolved(at: now)

        XCTAssertEqual(today.shownDay, "2027-01-03")
        XCTAssertEqual(today.artworkNumber, 32, "NO. 32 — 60")
        XCTAssertEqual(today.entry.artworkID, "met-65397")

        let allPast = ArtworkStore.pastEntries(in: dataset, now: now, limit: nil)
        XCTAssertEqual(allPast.count, 31, "12/03~01/02 = 31점")
        XCTAssertEqual(allPast.first?.day, "2027-01-02")
        XCTAssertEqual(allPast.last?.day, "2026-12-03")

        let shown = ArtworkStore.pastRoomShownCount(expandedTo: ArtworkStore.pastRoomLimit, total: allPast.count)
        XCTAssertEqual(shown, 30)
        XCTAssertEqual(ArtworkStore.pastRoomLoadMoreCount(total: allPast.count, shown: shown), 1, "남은 1점 더 보기")
        XCTAssertEqual(
            ArtworkStore.pastRoomSummaryText(total: allPast.count, shown: shown),
            "지나간 날의 작품을 다시 꺼내 봅니다. 지금까지 31점 중 최근 30점."
        )

        let expanded = ArtworkStore.pastRoomExpandedCount(current: shown, total: allPast.count)
        XCTAssertEqual(expanded, 31)
        XCTAssertEqual(ArtworkStore.pastRoomLoadMoreCount(total: allPast.count, shown: expanded), 0)
        XCTAssertEqual(
            ArtworkStore.pastRoomSummaryText(total: allPast.count, shown: expanded),
            "지나간 날의 작품을 다시 꺼내 봅니다. 지금까지 31점."
        )
    }

    // MARK: - 2027-01-31 — 시즌 마지막 날 (NO. 60)

    func testFinalDayAtNotificationTimeSelectsNo60WithSeasonLastFooterAndZeroNotifications() throws {
        // 07:29 — 마지막 날 07:30 알림만 남았을 때 1건.
        let before = NotificationScheduler.plan(dataset: dataset, now: kst("2027-01-31", 7, 29), limit: 60)
        XCTAssertEqual(before.map(\.identifier), ["dailyart-2027-01-31"])

        // 07:30 정각 — 알림 시각이 지나 0건. 작품은 NO. 60, 푸터는 시즌 마지막 문구.
        let now = kst("2027-01-31", 7, 30)
        let today = try resolved(at: now)

        XCTAssertTrue(today.exact)
        XCTAssertEqual(today.shownDay, "2027-01-31")
        XCTAssertEqual(today.index, 59)
        XCTAssertEqual(today.total, 60)
        XCTAssertEqual(today.artworkNumber, 60, "NO. 60 — 60")
        XCTAssertEqual(today.entry.artworkID, "wikisource-kim-youngrang-moran")
        XCTAssertEqual(today.entry.genre, .literature)
        XCTAssertEqual(footer(today), FooterCopy.lastDay)
        XCTAssertEqual(footer(today), "이번 시즌의 마지막 작품이에요 · 지난 전시실에서 다시 만나요")
        XCTAssertTrue(NotificationScheduler.plan(dataset: dataset, now: now, limit: 60).isEmpty, "마지막 알림이 지나면 0건")
    }

    func testFinalDayMorningAfterNotification() throws {
        let now = kst("2027-01-31", 8, 0)
        let today = try resolved(at: now)

        XCTAssertEqual(today.shownDay, "2027-01-31")
        XCTAssertEqual(today.artworkNumber, 60)
        XCTAssertEqual(footer(today), FooterCopy.lastDay)
        XCTAssertTrue(NotificationScheduler.plan(dataset: dataset, now: now, limit: 60).isEmpty)

        let allPast = ArtworkStore.pastEntries(in: dataset, now: now, limit: nil)
        XCTAssertEqual(allPast.count, 59, "시즌 1·2 중 지난 59점")
        XCTAssertEqual(allPast.first?.day, "2027-01-30")
        XCTAssertEqual(
            ArtworkStore.pastRoomSummaryText(total: allPast.count, shown: allPast.count),
            "지나간 날의 작품을 다시 꺼내 봅니다. 지금까지 59점."
        )
    }

    // MARK: - 2027-02-01 00:00 — 데이터 만료(.after) → '오늘 작품 준비 중'

    func testAfterSeasonExpiryShowsPendingWithLastArtworkAndNoNotifications() throws {
        let now = kst("2027-02-01", 0, 0)
        let today = try resolved(at: now)

        XCTAssertFalse(today.exact, "데이터가 끝난 뒤에는 오늘 작품으로 위장하지 않습니다")
        XCTAssertEqual(today.status.rawValue, ResolvedEntry.Status.after.rawValue)
        XCTAssertEqual(today.shownDay, "2027-01-31", "마지막 작품(NO. 60)을 준비 중 상태로 보여 줍니다")
        XCTAssertEqual(today.index, 59)
        XCTAssertEqual(today.artworkNumber, 60)
        XCTAssertFalse(today.isPast)
        XCTAssertEqual(footer(today), "새 작품이 도착하면 다시 열어 주세요")
        XCTAssertEqual(footer(today), FooterCopy.pending)
        XCTAssertTrue(NotificationScheduler.plan(dataset: dataset, now: now, limit: 60).isEmpty, "만료 뒤 알림은 0건")

        let allPast = ArtworkStore.pastEntries(in: dataset, now: now, limit: nil)
        XCTAssertEqual(allPast.count, 60, "지난 전시실에는 60점 전부")
        XCTAssertEqual(
            ArtworkStore.pastRoomSummaryText(total: allPast.count, shown: 60),
            "지나간 날의 작품을 다시 꺼내 봅니다. 지금까지 60점."
        )
        XCTAssertFalse(
            WidgetPreviewStore.isOpened(drawnDay: "2027-01-31", dayKey: today.shownDay, pending: true, now: now),
            "준비 중인 날에는 뽑은 기록이 있어도 위젯이 열리지 않습니다"
        )
    }

    // MARK: - 위젯 타임라인 (오늘 + 다음 이틀, 주입한 now)

    func testWidgetTimelineFromOpeningEveCoversTodayAndNextTwoDays() throws {
        let now = kst("2026-12-31", 8, 30)
        let slots = WidgetTimeline.slots(now: now, dataset: dataset)

        XCTAssertEqual(slots.count, 3, "오늘 + 다음 이틀")
        XCTAssertEqual(slots.map(\.dayKey), ["2026-12-31", "2027-01-01", "2027-01-02"])
        XCTAssertEqual(slots.map { $0.resolved?.artworkNumber ?? 0 }, [29, 30, 31])
        XCTAssertEqual(slots.map(\.pending), [false, false, false])
        XCTAssertEqual(slots[0].date.timeIntervalSince1970, now.timeIntervalSince1970, accuracy: 0.5, "오늘 엔트리는 now 그대로")
        XCTAssertEqual(slots[1].date.timeIntervalSince1970, kst("2027-01-01", 0, 0).timeIntervalSince1970, accuracy: 0.5)
        XCTAssertEqual(slots[2].date.timeIntervalSince1970, kst("2027-01-02", 0, 0).timeIntervalSince1970, accuracy: 0.5)
        XCTAssertEqual(slots[2].resolved?.entry.artworkID, "cleveland-1997.148")

        let refresh = WidgetTimeline.refreshDate(after: now)
        XCTAssertEqual(refresh.timeIntervalSince1970, kst("2027-01-01", 0, 1).timeIntervalSince1970, accuracy: 0.5, "다음 날 00:01 KST")
    }

    func testWidgetTimelineAtOpeningMidnightStartsAtNo31() {
        let now = kst("2027-01-02", 0, 0)
        let slots = WidgetTimeline.slots(now: now, dataset: dataset)

        XCTAssertEqual(slots.count, 3)
        XCTAssertEqual(slots.map(\.dayKey), ["2027-01-02", "2027-01-03", "2027-01-04"])
        XCTAssertEqual(slots.map { $0.resolved?.artworkNumber ?? 0 }, [31, 32, 33])
        XCTAssertEqual(slots.map(\.pending), [false, false, false])
        XCTAssertEqual(slots[0].date.timeIntervalSince1970, now.timeIntervalSince1970, accuracy: 0.5)
        XCTAssertEqual(slots[1].date.timeIntervalSince1970, kst("2027-01-03", 0, 0).timeIntervalSince1970, accuracy: 0.5)
        XCTAssertEqual(slots[2].date.timeIntervalSince1970, kst("2027-01-04", 0, 0).timeIntervalSince1970, accuracy: 0.5)
        XCTAssertEqual(
            WidgetTimeline.refreshDate(after: now).timeIntervalSince1970,
            kst("2027-01-03", 0, 1).timeIntervalSince1970,
            accuracy: 0.5
        )
    }

    func testWidgetPreviewTransitionsFromLiteratureToOpeningPainting() throws {
        // 1/1 00:00 — 문학 NO. 30. 그날 카드를 뽑았으면 발췌 글로 열린 프리뷰.
        let newYear = kst("2027-01-01", 0, 0)
        let newYearEntry = try resolved(at: newYear)
        XCTAssertTrue(
            WidgetPreviewStore.isOpened(drawnDay: "2027-01-01", dayKey: newYearEntry.shownDay, pending: false, now: newYear)
        )
        let excerpt = WidgetExcerpt.snippet(from: newYearEntry.entry.extras?.textExcerpt)
        XCTAssertEqual(
            WidgetPreviewStore.openedPreviewKind(
                isOpened: true,
                genre: newYearEntry.entry.genre,
                hasPreviewImage: false,
                excerpt: excerpt
            ),
            .literature
        )

        // 1/2 00:00 — 개막 회화 NO. 31. 어제 뽑은 기록으로는 열리지 않고(자정에 봉투로),
        // 오늘 카드를 뽑으면 저장된 프리뷰 이미지로 연립니다.
        let opening = kst("2027-01-02", 0, 0)
        let openingEntry = try resolved(at: opening)
        XCTAssertFalse(
            WidgetPreviewStore.isOpened(drawnDay: "2027-01-01", dayKey: openingEntry.shownDay, pending: false, now: opening),
            "어제(1/1) 뽑은 기록은 개막 자정부터 닫힙니다"
        )
        let opened = WidgetPreviewStore.isOpened(
            drawnDay: "2027-01-02",
            dayKey: openingEntry.shownDay,
            pending: false,
            now: opening
        )
        XCTAssertTrue(opened)
        XCTAssertTrue(WidgetPreviewStore.usesPreviewImage(for: openingEntry.entry.genre))
        XCTAssertEqual(
            WidgetPreviewStore.openedPreviewKind(isOpened: opened, genre: .painting, hasPreviewImage: true, excerpt: ""),
            .artwork
        )
        XCTAssertEqual(
            WidgetPreviewStore.openedPreviewKind(isOpened: opened, genre: .painting, hasPreviewImage: false, excerpt: ""),
            .sealed,
            "그림이 아직 도착하지 않았으면 봉투입니다"
        )
    }

    func testWidgetTimelineDuringExpiryShowsPendingSlotsWithLastArtwork() throws {
        let now = kst("2027-02-01", 0, 0)
        let slots = WidgetTimeline.slots(now: now, dataset: dataset)

        XCTAssertEqual(slots.count, 3)
        XCTAssertEqual(slots.map(\.pending), [true, true, true], "만료 뒤에는 사흘 엔트리 모두 준비 중")
        XCTAssertEqual(slots.map(\.dayKey), ["2027-01-31", "2027-01-31", "2027-01-31"])
        XCTAssertEqual(slots.map { $0.resolved?.artworkNumber ?? 0 }, [60, 60, 60])
        XCTAssertEqual(slots.map { $0.resolved?.status.rawValue ?? "none" }, ["after", "after", "after"])
        XCTAssertEqual(
            WidgetAccessibility.dateTail(number: 0, dayKey: slots[0].dayKey, pending: true),
            "1월 31일",
            "준비 중에는 작품 번호 없이 날짜만 읽습니다"
        )
    }

    // MARK: - 알림 제안 카드 — 데이터 마지막 날(2027-01-31)에는 숨김 (2027-01-01 제안 2 ⓐ)

    /// `ContentView.notificationPromptMode` 와 같은 규칙입니다.
    private func promptMode(
        _ resolved: ResolvedEntry,
        promptRevealed: Bool = true,
        promptDismissed: Bool = false,
        promptConfirmed: Bool = false,
        hasDrawn: Bool = true,
        canAsk: Bool = false,
        isDenied: Bool = false
    ) -> NotificationPromptCard.Mode? {
        NotificationPromptPolicy.mode(
            isPast: resolved.isPast,
            isPending: !resolved.exact && !resolved.isPast,
            isLastDay: NotificationPromptPolicy.isLastDay(index: resolved.index, total: resolved.total),
            promptRevealed: promptRevealed,
            promptDismissed: promptDismissed,
            promptConfirmed: promptConfirmed,
            hasDrawn: hasDrawn,
            canAsk: canAsk,
            isDenied: isDenied
        )
    }

    func testFinalDayHidesNotificationPromptCard() throws {
        let today = try resolved(at: kst("2027-01-31", 7, 30))
        XCTAssertEqual(today.index, 59)
        XCTAssertEqual(today.total, 60)
        XCTAssertTrue(NotificationPromptPolicy.isLastDay(index: today.index, total: today.total))

        XCTAssertNil(promptMode(today, canAsk: true), "마지막 날에는 '내일 아침 7시 30분' 알림 제안 카드를 띄우지 않습니다")
        XCTAssertNil(promptMode(today, isDenied: true), "마지막 날에는 거부 안내로 '내일 아침' 알림을 약속하지 않습니다")
        XCTAssertNil(promptMode(today, promptConfirmed: true, canAsk: true), "마지막 날에는 예약 확인 문구도 띄우지 않습니다")
        XCTAssertNil(promptMode(today, promptRevealed: false, canAsk: true))

        // 같은 날 저녁도 마지막 날입니다.
        let evening = try resolved(at: kst("2027-01-31", 23, 59))
        XCTAssertEqual(evening.index, 59)
        XCTAssertNil(promptMode(evening, canAsk: true))
    }

    func testDayBeforeFinalDayStillOffersNotificationPrompt() throws {
        // 1/30 07:30 — 내일(1/31) 작품이 있으므로 기존처럼 제안 카드를 띄웁니다.
        let penultimate = try resolved(at: kst("2027-01-30", 7, 30))
        XCTAssertEqual(penultimate.index, 58)
        XCTAssertEqual(penultimate.total, 60)
        XCTAssertFalse(NotificationPromptPolicy.isLastDay(index: penultimate.index, total: penultimate.total))
        XCTAssertEqual(promptMode(penultimate, canAsk: true), .ask)
        XCTAssertEqual(promptMode(penultimate, isDenied: true), .denied)
        XCTAssertNil(promptMode(penultimate, canAsk: false, isDenied: false), "이미 허용된 상태에서는 제안하지 않습니다")
        XCTAssertNil(promptMode(penultimate, promptRevealed: false, canAsk: true), "카드를 뽑기 전에는 제안하지 않습니다")
        XCTAssertNil(promptMode(penultimate, promptDismissed: true, canAsk: true), "'나중에'를 누르면 다시 띄우지 않습니다")
        XCTAssertEqual(promptMode(penultimate, promptConfirmed: true, canAsk: true), .scheduled)
    }

    func testNewYearsDayAndSeasonOpeningStillOfferNotificationPrompt() throws {
        // 2027-01-01 (NO. 30, 시즌 1 마지막 날이지만 데이터 마지막 날은 아님) — 내일 1/2 작품이 있어 카드를 띄웁니다.
        let newYear = try resolved(at: kst("2027-01-01", 8, 0))
        XCTAssertEqual(newYear.index, 29)
        XCTAssertEqual(newYear.total, 60)
        XCTAssertFalse(NotificationPromptPolicy.isLastDay(index: newYear.index, total: newYear.total))
        XCTAssertEqual(promptMode(newYear, canAsk: true), .ask)
        XCTAssertEqual(promptMode(newYear, isDenied: true), .denied)

        // 1/2 개막일 (NO. 31) — 내일 1/3 작품이 있어 카드를 띄웁니다.
        let opening = try resolved(at: kst("2027-01-02", 8, 0))
        XCTAssertEqual(opening.index, 30)
        XCTAssertFalse(NotificationPromptPolicy.isLastDay(index: opening.index, total: opening.total))
        XCTAssertEqual(promptMode(opening, canAsk: true), .ask)

        // 2/1 00:00 — 데이터 만료 뒤 준비 중 상태(.after)에는 카드를 띄우지 않습니다.
        let expired = try resolved(at: kst("2027-02-01", 0, 0))
        XCTAssertNil(promptMode(expired, canAsk: true))
    }

    func testNotificationPromptCopyMatchesCardCopy() {
        XCTAssertEqual(NotificationPromptCopy.headline(for: .ask), "내일 아침 7시 30분, 새 작품이 도착하면 알려드릴까요?")
        XCTAssertEqual(NotificationPromptCopy.headline(for: .denied), "알림이 꺼져 있어요.")
        XCTAssertEqual(NotificationPromptCopy.headline(for: .scheduled), "알림을 켰어요.")
        XCTAssertEqual(NotificationPromptCopy.detail(for: .ask), "매일 아침 한 점의 작품과 이야기를 전해 드립니다.")
        XCTAssertEqual(NotificationPromptCopy.detail(for: .denied), "iPhone 설정에서 알림을 켜면 내일 아침 7시 30분에 새 작품을 알려드려요.")
        XCTAssertEqual(NotificationPromptCopy.detail(for: .scheduled), "내일 아침 7시 30분, 새 작품과 이야기를 전해 드릴게요.")
        XCTAssertEqual(NotificationPromptCopy.primaryTitle(for: .ask), "알림 받기")
        XCTAssertEqual(NotificationPromptCopy.primaryTitle(for: .denied), "설정에서 알림 켜기")
        XCTAssertEqual(NotificationPromptCopy.primaryTitle(for: .scheduled), "알림 받기")
    }
}
