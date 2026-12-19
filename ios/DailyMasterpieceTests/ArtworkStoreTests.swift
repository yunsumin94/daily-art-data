//
//  ArtworkStoreTests.swift
//  DailyMasterpieceTests — 로컬 번들 데이터·날짜별 작품 해석·폴백
//
//  화면과 위젯이 보는 '오늘의 작품'은 기기 시간대와 무관하게 KST 날짜로 정해집니다.
//  여기서는 ① 번들 daily-art.json 이 실제로 앱 번들에 실려 검증을 통과하는지,
//  ② resolveEntry 의 exact/before/gap/after 와 과거·미래 날짜 규칙,
//  ③ 지난 전시실·내 서랍 목록이 오늘/미래를 어떻게 다루는지를 확인합니다.
//  App Group 캐시(디스크)는 건드리지 않습니다.
//

import Foundation
import XCTest

@testable import DailyMasterpiece

final class ArtworkResolutionTests: XCTestCase {
    private let dataset = TestData.dataset(["2026-12-10", "2026-12-11", "2026-12-12"])

    // MARK: - 오늘의 작품

    func testTodayIsAnExactMatch() throws {
        let resolved = try XCTUnwrap(
            ArtworkStore.resolveEntry(in: dataset, now: TestData.kstDate("2026-12-11"))
        )
        XCTAssertEqual(resolved.dayKey, "2026-12-11")
        XCTAssertEqual(resolved.shownDay, "2026-12-11")
        XCTAssertEqual(resolved.status.rawValue, ResolvedEntry.Status.today.rawValue)
        XCTAssertTrue(resolved.exact)
        XCTAssertFalse(resolved.isPast)
        XCTAssertEqual(resolved.index, 1)
        XCTAssertEqual(resolved.total, 3)
        XCTAssertEqual(resolved.artworkNumber, 2)
    }

    func testBeforeTheFirstDayShowsTheFirstEntryWithoutClaimingToday() throws {
        let resolved = try XCTUnwrap(
            ArtworkStore.resolveEntry(in: dataset, now: TestData.kstDate("2026-12-01"))
        )
        XCTAssertEqual(resolved.status.rawValue, ResolvedEntry.Status.before.rawValue)
        XCTAssertEqual(resolved.shownDay, "2026-12-10")
        XCTAssertEqual(resolved.index, 0)
        XCTAssertFalse(resolved.exact, "없는 날짜를 오늘처럼 위장하지 않습니다")
    }

    func testGapInsideTheSeasonKeepsTheLatestPastEntry() throws {
        // 12-11 에는 작품이 없고 12-14 에 다음 작품이 있는 경우 — 순환하지 않고 12-10 을 유지합니다.
        let gapped = TestData.dataset(["2026-12-10", "2026-12-14"])
        let resolved = try XCTUnwrap(
            ArtworkStore.resolveEntry(in: gapped, now: TestData.kstDate("2026-12-11"))
        )
        XCTAssertEqual(resolved.status.rawValue, ResolvedEntry.Status.gap.rawValue)
        XCTAssertEqual(resolved.shownDay, "2026-12-10")
        XCTAssertFalse(resolved.exact)
    }

    func testAfterTheLastDayKeepsTheLastEntry() throws {
        let resolved = try XCTUnwrap(
            ArtworkStore.resolveEntry(in: dataset, now: TestData.kstDate("2026-12-20"))
        )
        XCTAssertEqual(resolved.status.rawValue, ResolvedEntry.Status.after.rawValue)
        XCTAssertEqual(resolved.shownDay, "2026-12-12")
        XCTAssertEqual(resolved.index, 2)
        XCTAssertFalse(resolved.exact)
    }

    func testEmptyDatasetHasNoEntry() {
        XCTAssertNil(ArtworkStore.resolveEntry(in: .empty))
        XCTAssertTrue(Dataset.empty.artworks.isEmpty)
    }

    // MARK: - 특정 날짜 열기 (지난 전시실·딥링크)

    func testPastDayIsOpenedAsPast() throws {
        let resolved = try XCTUnwrap(
            ArtworkStore.resolveEntry(in: dataset, dayKey: "2026-12-10", now: TestData.kstDate("2026-12-12"))
        )
        XCTAssertEqual(resolved.status.rawValue, ResolvedEntry.Status.past.rawValue)
        XCTAssertTrue(resolved.isPast)
        XCTAssertTrue(resolved.exact)
        XCTAssertEqual(resolved.shownDay, "2026-12-10")
        XCTAssertEqual(resolved.dayKey, "2026-12-12", "기준일(오늘)은 그대로 둡니다")
    }

    func testTodayOpenedByDayKeyIsToday() throws {
        let resolved = try XCTUnwrap(
            ArtworkStore.resolveEntry(in: dataset, dayKey: "2026-12-12", now: TestData.kstDate("2026-12-12"))
        )
        XCTAssertEqual(resolved.status.rawValue, ResolvedEntry.Status.today.rawValue)
        XCTAssertFalse(resolved.isPast)
    }

    func testFutureDayIsRefused() {
        XCTAssertNil(ArtworkStore.resolveEntry(in: dataset, dayKey: "2026-12-13", now: TestData.kstDate("2026-12-12")))
    }

    func testMissingOrMalformedDayKeyIsRefused() {
        XCTAssertNil(ArtworkStore.resolveEntry(in: dataset, dayKey: "2026-12-09", now: TestData.kstDate("2026-12-12")))
        XCTAssertNil(ArtworkStore.resolveEntry(in: dataset, dayKey: "2026-12-1", now: TestData.kstDate("2026-12-12")))
        XCTAssertNil(ArtworkStore.resolveEntry(in: dataset, dayKey: "", now: TestData.kstDate("2026-12-12")))
    }

    // MARK: - 목록

    func testPastEntriesExcludeTodayAndFutureInDescendingOrder() {
        let withFuture = TestData.dataset(["2026-12-09", "2026-12-10", "2026-12-11", "2026-12-12", "2026-12-13"])
        let items = ArtworkStore.pastEntries(in: withFuture, now: TestData.kstDate("2026-12-11"))
        XCTAssertEqual(items.map(\.day), ["2026-12-10", "2026-12-09"])
    }

    func testPastEntriesRespectTheLimit() {
        let many = TestData.dataset(["2026-12-01", "2026-12-02", "2026-12-03", "2026-12-04"])
        let items = ArtworkStore.pastEntries(in: many, now: TestData.kstDate("2026-12-10"), limit: 2)
        XCTAssertEqual(items.map(\.day), ["2026-12-04", "2026-12-03"])
    }

    func testDrawerEntriesIncludeTodayButNotFuture() {
        let withFuture = TestData.dataset(["2026-12-09", "2026-12-10", "2026-12-11", "2026-12-12"])
        let items = ArtworkStore.drawerEntries(
            in: withFuture,
            now: TestData.kstDate("2026-12-11"),
            favorites: ["2026-12-09", "2026-12-10", "2026-12-11", "2026-12-12"]
        )
        XCTAssertEqual(items.map(\.day), ["2026-12-11", "2026-12-10", "2026-12-09"])
    }

    // MARK: - 내 서랍 30점 상한 제거 (2026-12-16 ⓐ)

    func testDrawerKeepsFavoritesOlderThanThePastRoomLimit() {
        // 오늘까지 45일 — 최근 30점 밖으로 밀려난 날짜가 생기는 길이의 시즌.
        let days = TestData.days(endingAt: "2026-12-16", count: 45)
        let dataset = TestData.dataset(days)
        XCTAssertGreaterThan(dataset.artworks.count, ArtworkStore.pastRoomLimit)

        // 오래된 두 점(11-02, 11-03)은 최근 30점(11-17~12-16) 밖입니다.
        let favorites: Set<String> = [days[0], days[1], days[43], days[44]]
        let items = ArtworkStore.drawerEntries(
            in: dataset,
            now: TestData.kstDate("2026-12-16"),
            favorites: favorites
        )

        XCTAssertEqual(items.map(\.day), [days[44], days[43], days[1], days[0]])
        XCTAssertEqual(items.count, favorites.count, "내 서랍 개수는 담아 둔 날짜 수와 같아야 합니다")
        XCTAssertTrue(
            items.contains { $0.day == days[0] },
            "최근 30점 밖으로 밀려난 즐겨찾기가 내 서랍에서 사라지면 안 됩니다"
        )
        XCTAssertFalse(items.contains { $0.day == days[10] }, "즐겨찾기하지 않은 날짜는 들어오지 않습니다")
    }

    func testPastRoomStillCapsAtThePastRoomLimit() {
        let days = TestData.days(endingAt: "2026-12-16", count: 45)
        let dataset = TestData.dataset(days)
        let items = ArtworkStore.pastEntries(in: dataset, now: TestData.kstDate("2026-12-16"))

        XCTAssertEqual(items.count, ArtworkStore.pastRoomLimit, "지난 전시실 '전체'는 설계대로 30점까지입니다")
        XCTAssertEqual(items.first?.day, "2026-12-15", "지난 전시실은 오늘을 빼고 최신순입니다")
        XCTAssertEqual(items.last?.day, "2026-11-16", "최신 30점의 마지막 날짜입니다")
        XCTAssertFalse(items.contains { $0.day == "2026-11-02" })
    }

    // MARK: - 지난 전시실 '이전 30점 더 보기' (2026-12-19 ㉡)

    func testPastEntriesWithoutLimitReturnsEveryPastArtwork() {
        // 11-02~12-16, 45일 — 오늘(12-16)을 뺀 지난 작품 44점.
        let days = TestData.days(endingAt: "2026-12-16", count: 45)
        let dataset = TestData.dataset(days)
        let now = TestData.kstDate("2026-12-16")

        let capped = ArtworkStore.pastEntries(in: dataset, now: now)
        let all = ArtworkStore.pastEntries(in: dataset, now: now, limit: nil)

        XCTAssertEqual(capped.count, ArtworkStore.pastRoomLimit, "기본 상한(한 장 뽑기 풀)은 30점 그대로입니다")
        XCTAssertEqual(all.count, 44, "상한 없는 전체는 오늘을 뺀 44점입니다")
        XCTAssertEqual(all.prefix(30).map(\.day), capped.map(\.day), "더 보기는 기본 30점에서 이어집니다")
        XCTAssertEqual(all.last?.day, days.first)
        XCTAssertEqual(all.map(\.day), all.map(\.day).sorted(by: >), "최신순입니다")
        XCTAssertFalse(all.contains { $0.day == "2026-12-16" }, "오늘은 지난 전시실에 들어오지 않습니다")
    }

    func testPastRoomLoadsThirtyAtATimeUntilEveryPastArtworkIsShown() {
        // 11-01~12-16, 46일 — 오늘(12-16)을 뺀 지난 작품 45점 (30 + 15).
        let days = TestData.days(endingAt: "2026-12-16", count: 46)
        let dataset = TestData.dataset(days)
        let now = TestData.kstDate("2026-12-16")
        let all = ArtworkStore.pastEntries(in: dataset, now: now, limit: nil)
        XCTAssertEqual(all.count, 45)

        var shown = ArtworkStore.pastRoomShownCount(expandedTo: ArtworkStore.pastRoomLimit, total: all.count)
        XCTAssertEqual(shown, 30, "처음에는 최근 30점만 보입니다")
        XCTAssertEqual(ArtworkStore.pastRoomLoadMoreCount(total: all.count, shown: shown), 15, "남은 15점을 더 보여 줍니다")

        shown = ArtworkStore.pastRoomExpandedCount(current: shown, total: all.count)
        XCTAssertEqual(shown, 45, "한 번 더 누르면 남은 15점까지 모두 펼쳐집니다")
        XCTAssertEqual(ArtworkStore.pastRoomLoadMoreCount(total: all.count, shown: shown), 0, "다 펼치면 버튼이 사라집니다")
        XCTAssertEqual(Array(all.prefix(shown)), all)
    }

    func testPastRoomPaginatesSixtyFivePastArtworksByThirty() {
        // 10-12~12-16, 66일 — 오늘(12-16)을 뺀 지난 작품 65점 (30 + 30 + 5).
        let days = TestData.days(endingAt: "2026-12-16", count: 66)
        let dataset = TestData.dataset(days)
        let now = TestData.kstDate("2026-12-16")
        let all = ArtworkStore.pastEntries(in: dataset, now: now, limit: nil)
        XCTAssertEqual(all.count, 65)
        XCTAssertEqual(
            Array(all.prefix(ArtworkStore.pastRoomLimit)),
            ArtworkStore.pastEntries(in: dataset, now: now),
            "첫 화면 30점은 기본 조회와 같습니다"
        )

        var shown = ArtworkStore.pastRoomShownCount(expandedTo: ArtworkStore.pastRoomLimit, total: all.count)
        XCTAssertEqual(shown, 30)
        XCTAssertEqual(ArtworkStore.pastRoomLoadMoreCount(total: all.count, shown: shown), 30, "30점씩 더 봅니다")

        shown = ArtworkStore.pastRoomExpandedCount(current: shown, total: all.count)
        XCTAssertEqual(shown, 60)
        XCTAssertEqual(ArtworkStore.pastRoomLoadMoreCount(total: all.count, shown: shown), 5, "마지막에는 남은 5점")

        shown = ArtworkStore.pastRoomExpandedCount(current: shown, total: all.count)
        XCTAssertEqual(shown, 65)
        XCTAssertEqual(Array(all.prefix(shown)), all, "끝까지 펼치면 전체 목록과 같습니다")
        XCTAssertEqual(ArtworkStore.pastRoomLoadMoreCount(total: all.count, shown: shown), 0)
        XCTAssertEqual(ArtworkStore.pastRoomShownCount(expandedTo: 120, total: all.count), 65, "전체 수를 넘기지 않습니다")
    }

    func testPastRoomSummaryKeepsTheExistingCopyUpToThirtyAndCountsWhenExpanded() {
        XCTAssertEqual(
            ArtworkStore.pastRoomSummaryText(total: 12, shown: 12),
            "지나간 날의 작품을 다시 꺼내 봅니다. 지금까지 12점."
        )
        XCTAssertEqual(
            ArtworkStore.pastRoomSummaryText(total: 30, shown: 30),
            "지나간 날의 작품을 다시 꺼내 봅니다. 최근 30점.",
            "30점 이하는 기존 문구 그대로입니다"
        )
        XCTAssertEqual(
            ArtworkStore.pastRoomSummaryText(total: 45, shown: 30),
            "지나간 날의 작품을 다시 꺼내 봅니다. 지금까지 45점 중 최근 30점."
        )
        XCTAssertEqual(
            ArtworkStore.pastRoomSummaryText(total: 45, shown: 45),
            "지나간 날의 작품을 다시 꺼내 봅니다. 지금까지 45점."
        )
    }

    func testDrawerDropsFutureEntriesEvenWhenFavorited() {
        let withFuture = TestData.dataset(["2026-12-09", "2026-12-10", "2026-12-11", "2026-12-12", "2026-12-13"])
        let items = ArtworkStore.drawerEntries(
            in: withFuture,
            now: TestData.kstDate("2026-12-11"),
            favorites: ["2026-12-13", "2026-12-12", "2026-12-11", "2026-12-10"]
        )
        XCTAssertEqual(
            items.map(\.day),
            ["2026-12-11", "2026-12-10"],
            "오늘 이후 날짜는 즐겨찾기여도 내 서랍에 그리지 않습니다"
        )
    }

    func testNeighborsWalkBetweenCollectedDays() {
        let nav = ArtworkStore.neighbors(in: dataset, dayKey: "2026-12-11", now: TestData.kstDate("2026-12-12"))
        XCTAssertEqual(nav.prev, "2026-12-10")
        XCTAssertEqual(nav.next, "2026-12-12", "오늘(12-12)까지는 다음 날짜로 갈 수 있습니다")

        let first = ArtworkStore.neighbors(in: dataset, dayKey: "2026-12-10", now: TestData.kstDate("2026-12-12"))
        XCTAssertNil(first.prev)
        XCTAssertEqual(first.next, "2026-12-11", "지난 전시실에서도 '다음 날짜' 로 이동할 수 있어야 합니다")

        let unknown = ArtworkStore.neighbors(in: dataset, dayKey: "2026-12-01", now: TestData.kstDate("2026-12-12"))
        XCTAssertNil(unknown.prev)
        XCTAssertNil(unknown.next)
    }

    func testNeighborsNeverLinkAFutureDay() {
        // 오늘 12-11 인데 다음 작품이 12-15 에만 있는 경우 — 미래 날짜는 링크하지 않습니다.
        let sparse = TestData.dataset(["2026-12-09", "2026-12-10", "2026-12-15"])
        let nav = ArtworkStore.neighbors(in: sparse, dayKey: "2026-12-10", now: TestData.kstDate("2026-12-11"))
        XCTAssertEqual(nav.prev, "2026-12-09")
        XCTAssertNil(nav.next)
    }

    // MARK: - 번들 폴백

    func testBundledDatasetIsPackagedAndValid() throws {
        let bundled = try XCTUnwrap(
            ArtworkStore.bundledDataset(),
            "앱 번들에 daily-art.json 이 없습니다 (오프라인 첫 실행 폴백이 비어 버립니다)"
        )
        XCTAssertFalse(bundled.artworks.isEmpty)
        XCTAssertEqual(bundled.schemaVersion, ArtworkStore.schemaVersion)
        XCTAssertNotNil(DatasetValidator.generatedAtDate(bundled.generatedAt))
        TestAssertions.datasetIsValid(bundled, "번들 데이터도 원격 데이터와 같은 검증을 통과해야 합니다")
    }

    func testBundledDatasetIsResolvableForAnyDay() throws {
        let bundled = try XCTUnwrap(ArtworkStore.bundledDataset())
        let resolved = try XCTUnwrap(ArtworkStore.resolveEntry(in: bundled, now: Date()))
        XCTAssertEqual(resolved.total, bundled.artworks.count)
        XCTAssertEqual(resolved.artworksIndexIsInRange, true)
    }

    func testDecodeRejectsGarbage() {
        XCTAssertNil(ArtworkStore.decode(Data("not json".utf8)))
        XCTAssertNil(ArtworkStore.decode(Data()))
    }

    // MARK: - 내 서랍 정규화

    func testFavoriteDaysAreDeduplicatedAndSorted() {
        XCTAssertEqual(
            ArtworkStore.normalizeFavoriteDays(["2026-12-11", "2026-12-10", "2026-12-11", "bad", "2026-13-01"]),
            ["2026-12-10", "2026-12-11"]
        )
        XCTAssertEqual(ArtworkStore.normalizeFavoriteDays([]), [])
    }
}

private extension ResolvedEntry {
    /// 인덱스가 목록 범위 안에 있는지 (테스트 가독용).
    var artworksIndexIsInRange: Bool {
        index >= 0 && index < total && artworkNumber == index + 1
    }
}
