//
//  TestSupport.swift
//  DailyMasterpieceTests — 테스트 공용 도우미
//
//  단위 테스트는 네트워크·App Group 저장소를 건드리지 않습니다.
//  날짜는 항상 KST 로 만들어 기기 시간대(러너 시간대)에 결과가 흔들리지 않게 합니다.
//

import Foundation
import XCTest

@testable import DailyMasterpiece

/// 손으로 만드는 데이터셋·작품 (실데이터에 기대지 않는 결정적 픽스처).
enum TestData {
    /// `ArtworkStore.schemaVersion`(1.0) 과 같은 값입니다.
    static let schemaVersion = "1.0"

    static func entry(
        day: String,
        artworkID: String? = nil,
        title: String = "테스트 작품",
        body: String = String(repeating: "본문 ", count: 8)
    ) -> ArtworkEntry {
        ArtworkEntry(
            schedule: Schedule(day: day, timezone: "Asia/Seoul"),
            artworkID: artworkID ?? "test-\(day)",
            genre: .painting,
            title: title,
            creator: "테스트 작가",
            dateStart: 1889,
            dateEnd: 1890,
            dateDisplay: "1889",
            media: "캔버스에 유채",
            source: nil,
            image: nil,
            story: Story(
                teaserHint: nil,
                headline: "머리글",
                facts: "사실 한 줄",
                body: body,
                author: nil,
                reviewed: nil,
                references: nil
            ),
            extras: nil
        )
    }

    static func dataset(
        _ days: [String],
        generatedAt: String = "2026-12-10T09:00:00+09:00"
    ) -> Dataset {
        Dataset(
            schemaVersion: schemaVersion,
            generatedAt: generatedAt,
            timezone: "Asia/Seoul",
            range: Dataset.DateRange(start: days.first ?? "", end: days.last ?? ""),
            artworks: days.map { entry(day: $0) }
        )
    }

    /// KST 기준 날짜의 정오. (`Date()` 를 직접 쓰지 않아 테스트가 결정적입니다)
    static func kstDate(_ day: String, hour: Int = 12) -> Date {
        guard let date = KST.date(from: day, hour: hour) else {
            XCTFail("KST 날짜를 만들지 못했습니다: \(day)")
            return Date(timeIntervalSince1970: 0)
        }
        return date
    }

    /// `last`(포함)에서 거꾸로 `count` 일치의 날짜 키 — 오름차순.
    /// 상한·경계를 보는 테스트에서 30일보다 긴 시즌을 만들 때 씁니다.
    static func days(endingAt last: String, count: Int) -> [String] {
        guard count > 0, let end = KST.date(from: last) else {
            XCTFail("날짜 범위를 만들지 못했습니다: \(last) · \(count)일")
            return []
        }
        return (0..<count).reversed().compactMap { offset in
            KST.calendar.date(byAdding: .day, value: -offset, to: end).map { KST.dayKey(from: $0) }
        }
    }
}

/// 번들 리소스 접근 — 테스트는 호스트 앱(DailyMasterpiece) 번들을 씁니다.
enum TestBundles {
    /// 앱 번들에 들어 있는 `daily-art.json` 의 **원문 바이트**.
    /// (서명 검증 대상은 디코딩한 모델이 아니라 파일 바이트 그대로입니다)
    static func appDatasetData() throws -> Data {
        let url = try XCTUnwrap(
            Bundle.main.url(forResource: "daily-art", withExtension: "json"),
            "앱 번들에 daily-art.json 이 없습니다 — Bundle.main 이 테스트 호스트 앱인지(TEST_HOST) 확인하세요"
        )
        return try Data(contentsOf: url)
    }

    /// 테스트 번들에 넣어 둔 `daily-art.json.sig` 픽스처.
    /// (저장소 루트의 서명 파일을 바이트 그대로 복사한 것 — `validate_project.py` 가 동일 여부를 검사합니다)
    static func signatureFixtureData() throws -> Data {
        let bundle = Bundle(for: BundleToken.self)
        let url = bundle.url(forResource: "daily-art.json", withExtension: "sig")
            ?? bundle.url(forResource: "daily-art.json.sig", withExtension: nil)
        return try Data(contentsOf: try XCTUnwrap(url, "테스트 번들에 daily-art.json.sig 픽스처가 없습니다"))
    }
}

/// 테스트 번들을 찾기 위한 토큰 클래스.
private final class BundleToken {}

/// 서드파티 헬퍼 없이 통과/거부를 확인하는 단언 (실패 시 이유를 그대로 보여 줍니다).
enum TestAssertions {
    static func datasetIsValid(
        _ dataset: Dataset,
        _ message: String = "",
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        do {
            try DatasetValidator.validate(dataset)
        } catch {
            XCTFail("데이터셋이 검증을 통과해야 합니다\(suffix(message)): \(error)", file: file, line: line)
        }
    }

    static func datasetIsRejected(
        _ dataset: Dataset,
        _ message: String = "",
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        do {
            try DatasetValidator.validate(dataset)
            XCTFail("검증이 이 데이터셋을 거부해야 합니다\(suffix(message))", file: file, line: line)
        } catch {
            return
        }
    }

    private static func suffix(_ message: String) -> String {
        message.isEmpty ? "" : " (\(message))"
    }
}
