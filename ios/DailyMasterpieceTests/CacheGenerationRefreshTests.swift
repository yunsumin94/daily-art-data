//
//  CacheGenerationRefreshTests.swift
//  DailyMasterpieceTests — 재설치 뒤 옛 캐시 함정 방지 (2026-12-30)
//
//  위젯은 네트워크 없이 `ArtworkStore.loadDataset()` 으로 캐시 → 번들 순서로 읽습니다.
//  새 번들(60점, generated_at 2026-12-30)로 재설치했는데 App Group 캐시가 옛 30점
//  (generated_at 2026-12-25)이면, 기준선 max(캐시, 번들)이 번들과 같아져
//  `DatasetValidator.freshness` 가 `.unchanged` 를 돌려주고 캐시 저장을 건너뜁니다.
//  그래서 `.unchanged` 여도 캐시 세대가 과거면 다시 저장하도록 판단하는 순수 함수를 검증합니다.
//  실제 App Group 디스크·네트워크는 건드리지 않습니다.
//

import Foundation
import XCTest

@testable import DailyMasterpiece

final class CacheGenerationRefreshTests: XCTestCase {
    /// 옛 30점 캐시(2026-12-25 21:05) — `generatedAtBaseline` 의 `cache`.
    private let cacheDate = TestData.kstDate("2026-12-25", hour: 21)
    /// 새 60점 번들(2026-12-30 08:00) — `generatedAtBaseline` 의 `latest`.
    private let bundleDate = TestData.kstDate("2026-12-30", hour: 8)
    /// 원격 60점(번들과 같은 세대).
    private let candidateRaw = "2026-12-30T08:00:00+09:00"

    // MARK: - 시나리오: 번들 2026-12-30 / 캐시 2026-12-25 / 원격 2026-12-30

    func testUnchangedWithOlderCacheRequestsRefresh() {
        // 기준선 = max(캐시 12-25, 번들 12-30) = 12-30, hasCache = true → .unchanged
        XCTAssertEqual(
            DatasetValidator.freshness(
                candidate: candidateRaw,
                baseline: bundleDate,
                hasCache: true
            ).rawValue,
            DatasetValidator.Freshness.unchanged.rawValue
        )
        // 그런데 캐시 세대(12-25)가 후보(12-30)보다 과거이므로 다시 저장해야 합니다.
        XCTAssertTrue(
            DatasetValidator.shouldRefreshCache(candidate: candidateRaw, cached: cacheDate)
        )
    }

    func testRefreshStaleCacheSavesOnceAndReportsRefreshed() {
        var saveCount = 0
        let detail = RemoteFetcher.refreshStaleCache(candidate: candidateRaw, cached: cacheDate) {
            saveCount += 1
            return true
        }
        XCTAssertEqual(saveCount, 1)
        XCTAssertEqual(detail, RemoteFetcher.cacheRefreshedDetail)
        XCTAssertEqual(detail, "cache_refreshed")
    }

    // MARK: - 동일 데이터 재저장 금지

    func testSameGenerationCacheIsNotRewritten() {
        XCTAssertFalse(
            DatasetValidator.shouldRefreshCache(candidate: candidateRaw, cached: bundleDate)
        )
        var saveCount = 0
        let detail = RemoteFetcher.refreshStaleCache(candidate: candidateRaw, cached: bundleDate) {
            saveCount += 1
            return true
        }
        XCTAssertEqual(saveCount, 0, "같은 세대면 다시 쓰지 않습니다")
        XCTAssertNil(detail)
    }

    // MARK: - 롤백 방지와의 관계

    func testOlderCandidateIsNeverSavedAsRefresh() {
        // 캐시(12-30)보다 과거인 후보(12-25)는 freshness 가 rollback 으로 거부합니다.
        XCTAssertEqual(
            DatasetValidator.freshness(
                candidate: "2026-12-25T21:05:00+09:00",
                baseline: bundleDate,
                hasCache: true
            ).rawValue,
            DatasetValidator.Freshness.rollback.rawValue
        )
        // 방어적으로도 shouldRefreshCache 는 저장 방향으로 판단하지 않습니다.
        XCTAssertFalse(
            DatasetValidator.shouldRefreshCache(
                candidate: "2026-12-25T21:05:00+09:00",
                cached: bundleDate
            )
        )
    }

    // MARK: - 캐시 없음·손상된 캐시

    func testMissingOrUnreadableCacheRequestsRefresh() {
        // 캐시가 없거나(cached nil) 손상돼 시각을 못 읽으면 옛 세대와 같습니다 — 다시 저장합니다.
        XCTAssertTrue(
            DatasetValidator.shouldRefreshCache(candidate: candidateRaw, cached: nil)
        )
    }

    func testCorruptedCachedTimestampIsTreatedAsStale() {
        // 후보 시각 자체를 읽지 못하면 저장하지 않습니다 (검증을 통과한 값에만 쓰는 방어선).
        XCTAssertFalse(
            DatasetValidator.shouldRefreshCache(candidate: "어제", cached: cacheDate)
        )
    }

    func testCorruptedCachedDatasetFallsBackToBundleAndIsAccepted() {
        // `decodeAndValidate` 가 거부하는 손상 캐시는 `cachedDataset()` 이 지우고 번들로 폴백합니다.
        // 그때 기준선의 캐시 시각은 nil, hasCache 는 false → 원격 12-30 은 그대로 accept.
        XCTAssertNil(DatasetValidator.decodeAndValidate(Data("{".utf8)))
        XCTAssertNil(ArtworkStore.decode(Data("not json".utf8)))

        let baseline = ArtworkStore.GeneratedAtBaseline(latest: bundleDate, hasCache: false, cache: nil)
        XCTAssertNil(baseline.cache)
        XCTAssertEqual(
            DatasetValidator.freshness(
                candidate: candidateRaw,
                baseline: baseline.latest,
                hasCache: baseline.hasCache
            ).rawValue,
            DatasetValidator.Freshness.accept.rawValue
        )
    }

    // MARK: - 저장 성공 후에만 최신으로 간주

    func testFailedCacheSaveDoesNotReportRefreshed() {
        // `saveCache` 가 false(디스크 실패 등)면 "cache_refreshed" 를 돌려주지 않습니다.
        // 캐시는 옛 세대로 남으므로 다음 실행에서 다시 시도합니다.
        var saveCount = 0
        let detail = RemoteFetcher.refreshStaleCache(candidate: candidateRaw, cached: cacheDate) {
            saveCount += 1
            return false
        }
        XCTAssertEqual(saveCount, 1)
        XCTAssertNil(detail)
    }

    // MARK: - 60점 번들 (2026-12-30 주입)

    func testBundledDatasetIsSixtyArtworksThroughJanuary31() throws {
        let bundled = try XCTUnwrap(ArtworkStore.bundledDataset())
        XCTAssertEqual(bundled.artworks.count, 60)
        XCTAssertEqual(bundled.range.start, "2026-12-03")
        XCTAssertEqual(bundled.range.end, "2027-01-31")
        XCTAssertEqual(bundled.artworks.first?.day, "2026-12-03")
        XCTAssertEqual(bundled.artworks.last?.day, "2027-01-31")
        XCTAssertEqual(bundled.artworks[30].day, "2027-01-02", "NO. 31 = 시즌 2 첫 작품")
        XCTAssertEqual(bundled.artworks[30].artworkID, "cleveland-1997.148")
        TestAssertions.datasetIsValid(bundled, "60점 번들")
    }

    func testBundledDatasetGenerationIsNewerThanPreviousSeason1() throws {
        let bundled = try XCTUnwrap(ArtworkStore.bundledDataset())
        let generated = try XCTUnwrap(DatasetValidator.generatedAtDate(bundled.generatedAt))
        let previous = try XCTUnwrap(DatasetValidator.generatedAtDate("2026-12-25T21:05:00+09:00"))
        XCTAssertGreaterThan(generated, previous)
    }
}
