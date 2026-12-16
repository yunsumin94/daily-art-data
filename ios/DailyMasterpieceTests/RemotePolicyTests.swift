//
//  RemotePolicyTests.swift
//  DailyMasterpieceTests — 수집·링크 정책과 롤백(다운그레이드) 방지
//
//  ① `RemoteFetchPolicy.validated` — 데이터셋 URL 은 https + `raw.githubusercontent.com`
//     고정, 자격증명·비표준 포트·프래그먼트 거부, 그리고 서명 URL 도 같은 정책
//  ② `URLLinkPolicy` — 화면이 여는 링크/이미지 URL 의 https·호스트 허용목록·길이·색상 표기
//     (호스트 허용목록은 소장처 4곳 + 시즌 2 의 Cleveland CDN·자체 호스팅 raw,
//      raw 는 자체 호스팅 저장소 경로 `/yunsumin94/daily-art-data/` 아래만)
//  ③ `DatasetValidator.freshness` — `generated_at` 이 기준선보다 과거면 롤백으로 거부
//  모두 순수 함수라 네트워크·저장소 없이 결정적으로 돕니다.
//

import Foundation
import XCTest

@testable import DailyMasterpiece

final class RemoteFetchPolicyTests: XCTestCase {
    private let datasetURLString = "https://raw.githubusercontent.com/yunsumin94/daily-art-data/main/daily-art.json"

    func testRemoteDatasetURLPassesPolicy() {
        XCTAssertEqual(
            RemoteFetchPolicy.validated(URL(string: datasetURLString))?.absoluteString,
            datasetURLString
        )
        XCTAssertEqual(
            RemoteFetchPolicy.validated(RemoteFetcher.remoteURL)?.host,
            "raw.githubusercontent.com",
            "앱이 실제로 쓰는 원격 주소가 자기 정책을 통과해야 합니다"
        )
    }

    func testPlainHTTPIsRejected() {
        XCTAssertNil(RemoteFetchPolicy.validated(
            URL(string: "http://raw.githubusercontent.com/yunsumin94/daily-art-data/main/daily-art.json")
        ))
    }

    func testOtherSchemesAreRejected() {
        XCTAssertNil(RemoteFetchPolicy.validated(URL(string: "file:///tmp/daily-art.json")))
        XCTAssertNil(RemoteFetchPolicy.validated(URL(string: "ftp://raw.githubusercontent.com/daily-art.json")))
        XCTAssertNil(RemoteFetchPolicy.validated(URL(string: "dailyart://day/2026-12-10")))
    }

    func testUnknownHostIsRejected() {
        XCTAssertNil(RemoteFetchPolicy.validated(URL(string: "https://example.com/daily-art.json")))
        // 접미사만 같은 유사 호스트도 호스트 '전체 일치'가 아니므로 거부됩니다.
        XCTAssertNil(RemoteFetchPolicy.validated(
            URL(string: "https://raw.githubusercontent.com.example.com/daily-art.json")
        ))
    }

    func testMixedCaseHostStillMatchesTheAllowList() {
        let url = RemoteFetchPolicy.validated(
            URL(string: "https://Raw.GitHubUserContent.com/yunsumin94/daily-art-data/main/daily-art.json")
        )
        XCTAssertEqual(url?.host?.lowercased(), "raw.githubusercontent.com")
    }

    func testCredentialsInURLAreRejected() {
        XCTAssertNil(RemoteFetchPolicy.validated(
            URL(string: "https://user:secret@raw.githubusercontent.com/daily-art.json")
        ))
        XCTAssertNil(RemoteFetchPolicy.validated(
            URL(string: "https://user@raw.githubusercontent.com/daily-art.json")
        ))
    }

    func testNonStandardPortIsRejected() {
        XCTAssertNil(RemoteFetchPolicy.validated(
            URL(string: "https://raw.githubusercontent.com:8443/daily-art.json")
        ))
        XCTAssertEqual(
            RemoteFetchPolicy.validated(URL(string: "https://raw.githubusercontent.com:443/daily-art.json"))?.host,
            "raw.githubusercontent.com",
            "443 을 명시한 주소는 허용됩니다"
        )
    }

    func testFragmentIsRejected() {
        XCTAssertNil(RemoteFetchPolicy.validated(
            URL(string: "https://raw.githubusercontent.com/daily-art.json#section")
        ))
    }

    func testMissingURLIsRejected() {
        XCTAssertNil(RemoteFetchPolicy.validated(nil))
    }

    func testSignatureURLInheritsTheSamePolicy() {
        let dataset = RemoteFetchPolicy.validated(URL(string: datasetURLString))
        let signature = RemoteFetchPolicy.validated(
            dataset?.appendingPathExtension(RemoteFetchPolicy.signatureExtension)
        )
        XCTAssertEqual(signature?.lastPathComponent, "daily-art.json.sig")
        XCTAssertEqual(signature?.host, "raw.githubusercontent.com")

        // 정책을 통과하지 못하는 주소는 서명 URL 까지 만들지 않습니다.
        XCTAssertNil(RemoteFetchPolicy.validated(URL(string: "http://raw.githubusercontent.com/daily-art.json")))
    }

    func testFetchPolicyLimitsStayInOnePlace() {
        XCTAssertEqual(RemoteFetchPolicy.maxSignatureBytes, DatasetSignature.maxSignatureFileBytes)
        XCTAssertEqual(RemoteFetchPolicy.allowedHosts, ["raw.githubusercontent.com"])
        XCTAssertGreaterThan(RemoteFetchPolicy.maxDatasetBytes, 148_927, "현재 데이터셋(약 145 KB)보다 커야 합니다")
    }
}

final class URLLinkPolicyTests: XCTestCase {
    func testSafeHTTPSAcceptsAnyHTTPSHost() {
        XCTAssertNotNil(URLLinkPolicy.safeHTTPS("https://ko.wikipedia.org/wiki/Vincent_van_Gogh"))
        XCTAssertNotNil(URLLinkPolicy.safeHTTPS("https://www.metmuseum.org/art/collection/search/436535"))
    }

    func testSafeHTTPSRejectsInsecureOrCredentialedURLs() {
        XCTAssertNil(URLLinkPolicy.safeHTTPS("http://www.metmuseum.org/art"))
        XCTAssertNil(URLLinkPolicy.safeHTTPS("file:///etc/passwd"))
        XCTAssertNil(URLLinkPolicy.safeHTTPS("tel:01012345678"))
        XCTAssertNil(URLLinkPolicy.safeHTTPS("javascript:alert(1)"))
        XCTAssertNil(URLLinkPolicy.safeHTTPS("https://user:pass@www.metmuseum.org/art"))
        XCTAssertNil(URLLinkPolicy.safeHTTPS(nil))
        XCTAssertNil(URLLinkPolicy.safeHTTPS(""))
        XCTAssertNil(URLLinkPolicy.safeHTTPS("   "))
    }

    func testSafeHTTPSEnforcesLengthLimit() {
        let base = "https://upload.wikimedia.org/"
        let padding = URLLinkPolicy.maxURLLength - base.count
        let atLimit = base + String(repeating: "a", count: padding)
        XCTAssertEqual(atLimit.count, URLLinkPolicy.maxURLLength)
        XCTAssertNotNil(URLLinkPolicy.safeImageURL(atLimit))
        XCTAssertNil(URLLinkPolicy.safeImageURL(atLimit + "a"))
    }

    func testSeasonTwoImageHostsAreAllowed() {
        // 시즌 2 확정 5점의 실제 이미지 경로 — 허용목록에서 빠지면 앱은 빈 액자를 띄웁니다.
        XCTAssertTrue(URLLinkPolicy.imageHosts.contains("openaccess-cdn.clevelandart.org"))
        XCTAssertTrue(URLLinkPolicy.imageHosts.contains("raw.githubusercontent.com"))
        XCTAssertEqual(
            URLLinkPolicy.safeImageURL("https://openaccess-cdn.clevelandart.org/1997.148/1997.148_print.jpg")?.host,
            "openaccess-cdn.clevelandart.org",
            "클리블랜드 미술관 CC0 원본(호랑이 가족도)이 표시되어야 합니다"
        )
        XCTAssertEqual(
            URLLinkPolicy.safeImageURL(
                "https://raw.githubusercontent.com/yunsumin94/daily-art-data/0123456789abcdef0123456789abcdef01234567/images/1997.148-1600.jpg"
            )?.host,
            "raw.githubusercontent.com",
            "공유마당·국립중앙박물관 자료의 1,600px 리사이즈본(자체 호스팅)이 표시되어야 합니다"
        )
    }

    func testRawImageHostIsLimitedToOwnRepositoryPath() {
        // raw.githubusercontent.com 은 GitHub 전체 저장소를 내주므로 이 저장소 경로 아래만 받습니다.
        XCTAssertNil(
            URLLinkPolicy.safeImageURL("https://raw.githubusercontent.com/someone-else/repo/main/x.jpg"),
            "다른 사용자·저장소의 파일은 표시하면 안 됩니다"
        )
        XCTAssertNil(
            URLLinkPolicy.safeImageURL("https://raw.githubusercontent.com/yunsumin94/another-repo/main/x.jpg")
        )
        XCTAssertNil(
            URLLinkPolicy.safeImageURL("https://raw.githubusercontent.com/yunsumin94/daily-art-data-evil/main/x.jpg")
        )
        XCTAssertEqual(
            URLLinkPolicy.safeImageURL(
                "https://raw.githubusercontent.com/yunsumin94/daily-art-data/0123456789abcdef0123456789abcdef01234567/images/x.jpg"
            )?.absoluteString,
            "https://raw.githubusercontent.com/yunsumin94/daily-art-data/0123456789abcdef0123456789abcdef01234567/images/x.jpg",
            "자체 호스팅 저장소의 커밋 SHA 고정 이미지는 표시되어야 합니다"
        )
    }

    func testUnregisteredHostIsStillBlocked() {
        // 허용목록은 호스트 '전체 일치'만 통과합니다 — 접미사·유사 호스트·다른 소장처는 거부됩니다.
        XCTAssertNil(URLLinkPolicy.safeImageURL("https://openaccess-cdn.clevelandart.org.example.com/1997.148_print.jpg"))
        XCTAssertNil(URLLinkPolicy.safeImageURL("https://gongu.copyright.or.kr/data/1997.148.jpg"))
        XCTAssertNil(URLLinkPolicy.safeImageURL("https://openaccess-cdn.clevelandart.org:8443/1997.148_print.jpg"))
        XCTAssertNil(URLLinkPolicy.safeImageURL("http://openaccess-cdn.clevelandart.org/1997.148_print.jpg"))
        XCTAssertNil(URLLinkPolicy.safeImageURL("https://user:pass@raw.githubusercontent.com/x.jpg"))
        XCTAssertNil(URLLinkPolicy.safeImageURL("https://example.com/image.jpg"))
    }

    func testImageURLsAreLimitedToImageHosts() {
        for host in URLLinkPolicy.imageHosts {
            let raw = host == "raw.githubusercontent.com"
                ? "https://\(host)/yunsumin94/daily-art-data/0123456789abcdef0123456789abcdef01234567/image.jpg"
                : "https://\(host)/image.jpg"
            XCTAssertNotNil(
                URLLinkPolicy.safeImageURL(raw),
                "이미지 허용 호스트가 거부되었습니다: \(host)"
            )
        }
        XCTAssertNil(URLLinkPolicy.safeImageURL("https://example.com/image.jpg"))
        XCTAssertNil(URLLinkPolicy.safeImageURL("http://upload.wikimedia.org/image.jpg"))
        // 이미지가 아닌 링크는 safeHTTPS 로 열리지만 이미지로는 받지 않습니다.
        XCTAssertNotNil(URLLinkPolicy.safeHTTPS("https://ko.wikipedia.org/wiki/x"))
        XCTAssertNil(URLLinkPolicy.safeHTTPS("https://ko.wikipedia.org/wiki/x", hosts: URLLinkPolicy.imageHosts))
    }

    func testArtworkImageCandidatesSkipDisallowedURLs() {
        let image = ArtworkImage(
            full: "http://upload.wikimedia.org/insecure.jpg",
            thumbnail: "https://upload.wikimedia.org/thumb.jpg",
            fallback: "http://example.com/fallback.jpg",
            credit: "테스트",
            dominantColor: "#C9A24A",
            focalPoint: [0.5, 0.5]
        )
        XCTAssertEqual(image.candidateURLs.map(\.absoluteString), ["https://upload.wikimedia.org/thumb.jpg"])
        XCTAssertEqual(image.displayURL, image.candidateURLs.first)
        XCTAssertNil(image.fallbackURL)
    }

    func testImageCandidatesAreDeduplicatedInOrder() {
        let same = "https://upload.wikimedia.org/x.jpg"
        let image = ArtworkImage(
            full: same,
            thumbnail: same,
            fallback: nil,
            credit: nil,
            dominantColor: nil,
            focalPoint: nil
        )
        XCTAssertEqual(image.candidateURLs.count, 1)
    }

    func testHexColorNotation() {
        XCTAssertTrue(URLLinkPolicy.isHexColor("#C9A24A"))
        XCTAssertTrue(URLLinkPolicy.isHexColor("#000000"))
        XCTAssertFalse(URLLinkPolicy.isHexColor("C9A24A"))
        XCTAssertFalse(URLLinkPolicy.isHexColor("#C9A24"))
        XCTAssertFalse(URLLinkPolicy.isHexColor("#C9A24AA"))
        XCTAssertFalse(URLLinkPolicy.isHexColor("#GGGGGG"))
        XCTAssertFalse(URLLinkPolicy.isHexColor(""))
    }
}

final class RollbackGuardTests: XCTestCase {
    private let baseline = TestData.kstDate("2026-12-11")

    func testNewerDatasetIsAccepted() {
        XCTAssertEqual(
            DatasetValidator.freshness(candidate: "2026-12-12T09:00:00+09:00", baseline: baseline).rawValue,
            DatasetValidator.Freshness.accept.rawValue
        )
    }

    func testOlderDatasetIsRejectedAsRollback() {
        XCTAssertEqual(
            DatasetValidator.freshness(candidate: "2026-12-10T09:00:00+09:00", baseline: baseline).rawValue,
            DatasetValidator.Freshness.rollback.rawValue
        )
        // 1초만 과거여도 거부합니다(다운그레이드 공격으로 봅니다).
        XCTAssertEqual(
            DatasetValidator.freshness(candidate: "2026-12-11T11:59:59+09:00", baseline: baseline).rawValue,
            DatasetValidator.Freshness.rollback.rawValue
        )
    }

    func testSameTimestampWithCacheIsUnchanged() {
        XCTAssertEqual(
            DatasetValidator.freshness(candidate: "2026-12-11T12:00:00+09:00", baseline: baseline, hasCache: true).rawValue,
            DatasetValidator.Freshness.unchanged.rawValue
        )
    }

    func testSameTimestampWithoutCacheIsAccepted() {
        XCTAssertEqual(
            DatasetValidator.freshness(candidate: "2026-12-11T12:00:00+09:00", baseline: baseline, hasCache: false).rawValue,
            DatasetValidator.Freshness.accept.rawValue
        )
    }

    func testMissingBaselineAcceptsAnythingParsable() {
        XCTAssertEqual(
            DatasetValidator.freshness(candidate: "2020-01-01T00:00:00+09:00", baseline: nil).rawValue,
            DatasetValidator.Freshness.accept.rawValue
        )
    }

    func testUnparsableTimestampIsRejected() {
        for raw in ["", "   ", "어제", "2026-12-11", "2026-13-01T00:00:00+09:00"] {
            XCTAssertEqual(
                DatasetValidator.freshness(candidate: raw, baseline: baseline).rawValue,
                DatasetValidator.Freshness.rollback.rawValue,
                "파싱할 수 없는 generated_at 은 받지 않습니다: \(raw)"
            )
        }
    }

    func testGeneratedAtFormats() {
        XCTAssertTrue(DatasetValidator.isISO8601("2026-12-07T09:40:00+09:00"))
        XCTAssertTrue(DatasetValidator.isISO8601("2026-12-07T00:40:00Z"))
        XCTAssertTrue(DatasetValidator.isISO8601("2026-12-07T09:40:00.250+09:00"))
        XCTAssertFalse(DatasetValidator.isISO8601("2026-12-07"))
        XCTAssertFalse(DatasetValidator.isISO8601("2026-12-07 09:40:00"))
        XCTAssertFalse(DatasetValidator.isISO8601(""))
        XCTAssertNil(DatasetValidator.generatedAtDate(""))
    }

    func testTimezoneIndependentComparison() {
        // 같은 순간을 다른 표기로 적어도 같은 시각으로 비교되어야 합니다.
        XCTAssertEqual(
            DatasetValidator.generatedAtDate("2026-12-11T03:00:00Z"),
            DatasetValidator.generatedAtDate("2026-12-11T12:00:00+09:00")
        )
    }
}

final class DatasetValidationTests: XCTestCase {
    func testHandcraftedDatasetPassesValidation() throws {
        let dataset = TestData.dataset(["2026-12-10", "2026-12-11"])
        TestAssertions.datasetIsValid(dataset)
        XCTAssertNotNil(DatasetValidator.decodeAndValidate(try JSONEncoder().encode(dataset)))
    }

    func testWrongSchemaVersionIsRejected() {
        var dataset = TestData.dataset(["2026-12-10"])
        dataset.schemaVersion = "2.0"
        TestAssertions.datasetIsRejected(dataset)
    }

    func testEmptyArtworkListIsRejected() {
        let dataset = TestData.dataset([])
        TestAssertions.datasetIsRejected(dataset)
    }

    func testDuplicateDayIsRejected() {
        var dataset = TestData.dataset(["2026-12-10", "2026-12-11"])
        dataset.artworks[1].schedule.day = "2026-12-10"
        TestAssertions.datasetIsRejected(dataset)
        dataset.artworks[1].schedule.day = "2026-12-11"
        TestAssertions.datasetIsValid(dataset)
    }

    func testDuplicateArtworkIDIsRejected() {
        var dataset = TestData.dataset(["2026-12-10", "2026-12-11"])
        dataset.artworks[1].artworkID = dataset.artworks[0].artworkID
        TestAssertions.datasetIsRejected(dataset)
    }

    func testInvalidDayKeyIsRejected() {
        var dataset = TestData.dataset(["2026-12-10"])
        dataset.artworks[0].schedule.day = "2026-02-30"
        dataset.range.end = "2026-02-30"
        TestAssertions.datasetIsRejected(dataset)
    }

    func testImageURLsMustBeHTTPS() {
        var dataset = TestData.dataset(["2026-12-10"])
        dataset.artworks[0].image = ArtworkImage(
            full: "http://upload.wikimedia.org/insecure.jpg",
            thumbnail: nil,
            fallback: nil,
            credit: nil,
            dominantColor: nil,
            focalPoint: nil
        )
        TestAssertions.datasetIsRejected(dataset)

        dataset.artworks[0].image = ArtworkImage(
            full: "https://upload.wikimedia.org/secure.jpg",
            thumbnail: nil,
            fallback: nil,
            credit: nil,
            dominantColor: nil,
            focalPoint: nil
        )
        TestAssertions.datasetIsValid(dataset)
    }

    func testInvalidColorAndFocalPointAreRejected() {
        var dataset = TestData.dataset(["2026-12-10"])
        dataset.artworks[0].image = ArtworkImage(
            full: "https://upload.wikimedia.org/secure.jpg",
            thumbnail: nil,
            fallback: nil,
            credit: nil,
            dominantColor: "orange",
            focalPoint: nil
        )
        TestAssertions.datasetIsRejected(dataset)

        dataset.artworks[0].image?.dominantColor = "#C9A24A"
        dataset.artworks[0].image?.focalPoint = [1.5, 0.5]
        TestAssertions.datasetIsRejected(dataset)

        dataset.artworks[0].image?.focalPoint = [0.5, 0.5]
        TestAssertions.datasetIsValid(dataset)
    }

    func testTooShortStoryBodyIsRejected() {
        var dataset = TestData.dataset(["2026-12-10"])
        dataset.artworks[0].story.body = "짧음"
        TestAssertions.datasetIsRejected(dataset)
    }

    func testBrokenJSONIsRejected() {
        XCTAssertNil(DatasetValidator.decodeAndValidate(Data("{".utf8)))
        XCTAssertNil(DatasetValidator.decodeAndValidate(Data()))
        XCTAssertNil(DatasetValidator.decodeAndValidate(Data(repeating: 0x20, count: RemoteFetchPolicy.maxDatasetBytes + 1)))
    }
}
