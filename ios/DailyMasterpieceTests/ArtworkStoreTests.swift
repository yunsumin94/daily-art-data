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
        let items = ArtworkStore.drawerEntries(in: withFuture, now: TestData.kstDate("2026-12-11"))
        XCTAssertEqual(items.map(\.day), ["2026-12-11", "2026-12-10", "2026-12-09"])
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
