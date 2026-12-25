//
//  RemotePolicyTests.swift
//  DailyMasterpieceTests — 수집·링크 정책과 롤백(다운그레이드) 방지
//
//  ① `RemoteFetchPolicy.validated` — 데이터셋 URL 은 https + `raw.githubusercontent.com`
//     고정, 자격증명·비표준 포트·프래그먼트 거부, 그리고 서명 URL 도 같은 정책
//  ② `URLLinkPolicy` — 화면이 여는 링크/이미지 URL 의 https·호스트 허용목록·길이·색상 표기
//     (호스트 허용목록 8곳 — Met 이미지 `images`·`images2`(둘 다 `/CRDImages/` 경로만) +
//      `www.artic.edu`·`commons.wikimedia.org`·`upload.wikimedia.org` + Wikimedia Commons 축소판 + 시즌 2 의 Cleveland CDN·자체 호스팅 raw,
//      raw 는 자체 호스팅 저장소 경로 `/yunsumin94/daily-art-data/` 아래만,
//      thumb.wikimedia.org 는 Commons 축소판 경로 `/wikipedia/commons/thumb/` 아래만)
//  ②' `ImageRedirectPolicy`·`ImageRedirectGuard` — 리다이렉트 홉마다 다음 주소를 `safeImageURL` 로 다시 검사
//  ③ `DatasetValidator.freshness` — `generated_at` 이 기준선보다 과거면 롤백으로 거부
//  ④ `DatasetValidator.validate` — `day` 엄격 오름차순·하루씩 연속(빈 날 없음)·`range` 일치 (2026-12-25)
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

    func testWikimediaThumbHostIsAllowedOnlyOnCommonsThumbPath() {
        // 2026-12-22 — Wikimedia Commons `Special:FilePath` 가 301 로 넘겨주는 축소판 호스트.
        XCTAssertTrue(URLLinkPolicy.imageHosts.contains("thumb.wikimedia.org"))
        XCTAssertEqual(URLLinkPolicy.imageHosts.count, 8, "허용목록은 8곳입니다 (문서의 '8곳' 서술과 함께 갱신)")
        let thumb = "https://thumb.wikimedia.org/wikipedia/commons/thumb/b/bc/Migrant_Mother_%28LOC_fsa.8b29516%29.jpg/1280px-Migrant_Mother_%28LOC_fsa.8b29516%29.jpg?utm_source=commons.wikimedia.org"
        XCTAssertEqual(
            URLLinkPolicy.safeImageURL(thumb)?.host,
            "thumb.wikimedia.org",
            "Commons 축소판(HTTPS·Commons thumb 경로)은 표시되어야 합니다"
        )
        XCTAssertNil(
            URLLinkPolicy.safeImageURL("http://thumb.wikimedia.org/wikipedia/commons/thumb/b/bc/x.jpg"),
            "평문 http 는 거부합니다"
        )
        XCTAssertNil(
            URLLinkPolicy.safeImageURL("https://thumb.wikimedia.org/image.jpg"),
            "호스트가 같아도 Commons 축소판 경로가 아니면 거부합니다"
        )
        XCTAssertNil(
            URLLinkPolicy.safeImageURL("https://thumb.wikimedia.org/wikipedia/en/thumb/b/bc/x.jpg")
        )
        XCTAssertNil(
            URLLinkPolicy.safeImageURL("https://thumb.wikimedia.org.example.com/wikipedia/commons/thumb/b/bc/x.jpg"),
            "유사 호스트는 거부합니다"
        )
    }

    func testMetImageHostsAreAllowedOnlyOnCRDImagesPath() {
        // 2026-12-23 — Met 의 모든 이미지가 `images.metmuseum.org` → 302 → `images2.metmuseum.org/CRDImages/…`.
        XCTAssertTrue(URLLinkPolicy.imageHosts.contains("images.metmuseum.org"))
        XCTAssertTrue(URLLinkPolicy.imageHosts.contains("images2.metmuseum.org"))
        XCTAssertEqual(
            URLLinkPolicy.safeImageURL("https://images.metmuseum.org/CRDImages/ad/original/DP-29006-001.jpg")?.host,
            "images.metmuseum.org",
            "Met 시작 주소(HTTPS·`/CRDImages/` 경로)는 허용되어야 합니다"
        )
        XCTAssertEqual(
            URLLinkPolicy.safeImageURL("https://images2.metmuseum.org/CRDImages/ad/web-large/DP-29006-001.jpg")?.host,
            "images2.metmuseum.org",
            "Met 리다이렉트 도착지(HTTPS·`/CRDImages/` 경로)는 허용되어야 합니다"
        )
        XCTAssertNil(
            URLLinkPolicy.safeImageURL("http://images2.metmuseum.org/CRDImages/ad/original/DP-29006-001.jpg"),
            "평문 http 는 거부합니다"
        )
        XCTAssertNil(
            URLLinkPolicy.safeImageURL("https://images2.metmuseum.org/ad/original/DP-29006-001.jpg"),
            "호스트가 같아도 `/CRDImages/` 경로가 아니면 거부합니다"
        )
        XCTAssertNil(
            URLLinkPolicy.safeImageURL("https://images.metmuseum.org/ad/original/DP-29006-001.jpg"),
            "최초 호스트 `images.metmuseum.org` 에도 같은 경로 제한을 적용합니다"
        )
        XCTAssertNil(
            URLLinkPolicy.safeImageURL("https://images2.metmuseum.org.example.com/CRDImages/ad/original/x.jpg"),
            "유사 호스트는 거부합니다"
        )
    }

    func testNonMetImageHostsAreUnaffectedByTheMetPathGuard() {
        // Met 경로 가드가 다른 소장처까지 좁히지 않는지 — `www.artic.edu` 등은 경로 제한 없이 그대로 동작합니다.
        XCTAssertEqual(
            URLLinkPolicy.safeImageURL("https://www.artic.edu/iiif/2/1adf2696-8489-499b-cad2-821d7fde4b33/full/843,/0/default.jpg")?.host,
            "www.artic.edu",
            "시카고 미술관 IIIF 주소는 `/CRDImages/` 없이도 허용되어야 합니다"
        )
        XCTAssertEqual(
            URLLinkPolicy.safeImageURL("https://upload.wikimedia.org/wikipedia/commons/4/4c/Vincent_van_Gogh_%281853-1890%29_-_Sunflowers_-_VGM_F458.jpg")?.host,
            "upload.wikimedia.org"
        )
        XCTAssertNil(
            URLLinkPolicy.safeImageURL("https://example.com/CRDImages/image.jpg"),
            "허용목록 밖 호스트는 Met 경로를 흉내 내도 거부합니다"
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
            let raw: String
            switch host {
            case "raw.githubusercontent.com":
                raw = "https://\(host)/yunsumin94/daily-art-data/0123456789abcdef0123456789abcdef01234567/image.jpg"
            case "thumb.wikimedia.org":
                raw = "https://\(host)/wikipedia/commons/thumb/b/bc/image.jpg"
            case "images.metmuseum.org", "images2.metmuseum.org":
                raw = "https://\(host)/CRDImages/ad/original/image.jpg"
            default:
                raw = "https://\(host)/image.jpg"
            }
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

final class ImageRedirectPolicyTests: XCTestCase {
    private let start = URL(string: "https://commons.wikimedia.org/wiki/Special:FilePath/Migrant_Mother_%28LOC_fsa.8b29516%29.jpg?width=1200")!
    private let thumb = URL(string: "https://thumb.wikimedia.org/wikipedia/commons/thumb/b/bc/Migrant_Mother_%28LOC_fsa.8b29516%29.jpg/1280px-Migrant_Mother_%28LOC_fsa.8b29516%29.jpg?utm_source=commons.wikimedia.org")!

    /// `ImageRedirectGuard` 의 실제 delegate 메서드를 불러 결정(따를 요청 / nil)을 돌려받습니다.
    private func guardDecision(for url: URL, from origin: URL? = nil) -> URLRequest? {
        let source = origin ?? start
        let session = URLSession.shared
        let task = session.dataTask(with: source)
        let response = HTTPURLResponse(url: source, statusCode: 301, httpVersion: nil, headerFields: nil)!
        var decided: URLRequest?
        var calls = 0
        ImageRedirectGuard().urlSession(
            session,
            task: task,
            willPerformHTTPRedirection: response,
            newRequest: URLRequest(url: url)
        ) { allowed in
            calls += 1
            decided = allowed
        }
        XCTAssertEqual(calls, 1, "리다이렉트 결정은 한 번만 내려야 합니다")
        return decided
    }

    func testAllowedWikimediaThumbHopIsFollowed() {
        // 오늘 실제 체인: commons.wikimedia.org → (301) → thumb.wikimedia.org/wikipedia/commons/thumb/…
        XCTAssertEqual(guardDecision(for: thumb)?.url, thumb)
        XCTAssertEqual(
            ImageRedirectPolicy.followedRequest(for: URLRequest(url: thumb), responseURL: start)?.url,
            thumb
        )
    }

    func testRedirectToDisallowedHostIsBlocked() {
        let outside = URL(string: "https://example.com/image.jpg")!
        XCTAssertNil(guardDecision(for: outside), "허용목록 밖 호스트로의 리다이렉트는 따라가면 안 됩니다")
        XCTAssertNil(
            ImageRedirectPolicy.followedRequest(for: URLRequest(url: outside), responseURL: start)
        )
        let otherRawRepo = URL(string: "https://raw.githubusercontent.com/someone-else/repo/main/x.jpg")!
        XCTAssertNil(guardDecision(for: otherRawRepo), "raw 경로 제한도 홉마다 그대로 적용됩니다")
    }

    func testRedirectToInsecureOrWrongWikimediaPathIsBlocked() {
        XCTAssertNil(guardDecision(for: URL(string: "http://thumb.wikimedia.org/wikipedia/commons/thumb/b/bc/x.jpg")!))
        XCTAssertNil(guardDecision(for: URL(string: "https://thumb.wikimedia.org/image.jpg")!))
        XCTAssertNil(guardDecision(for: URL(string: "https://thumb.wikimedia.org/w/index.php?title=Special:Redirect/file/x.jpg")!))
    }

    func testAllowedMetRedirectHopIsFollowed() {
        // 2026-12-23 실제 체인: images.metmuseum.org → (302) → images2.metmuseum.org/CRDImages/…
        let metStart = URL(string: "https://images.metmuseum.org/CRDImages/ad/original/DP-29006-001.jpg")!
        let met2 = URL(string: "https://images2.metmuseum.org/CRDImages/ad/original/DP-29006-001.jpg")!
        XCTAssertEqual(guardDecision(for: met2, from: metStart)?.url, met2)
        XCTAssertEqual(
            ImageRedirectPolicy.followedRequest(for: URLRequest(url: met2), responseURL: metStart)?.url,
            met2
        )
        // 반대 방향(images2 → images)도 같은 두 호스트 안이면 따라갑니다.
        XCTAssertEqual(guardDecision(for: metStart, from: met2)?.url, metStart)
    }

    func testMetRedirectToOutsideCRDImagesPathIsBlocked() {
        let metStart = URL(string: "https://images.metmuseum.org/CRDImages/ad/original/DP-29006-001.jpg")!
        let wrongPath = URL(string: "https://images2.metmuseum.org/ad/original/DP-29006-001.jpg")!
        XCTAssertNil(guardDecision(for: wrongPath, from: metStart), "Met 리다이렉트라도 `/CRDImages/` 밖 경로는 차단합니다")
        XCTAssertNil(
            ImageRedirectPolicy.followedRequest(for: URLRequest(url: wrongPath), responseURL: metStart)
        )
        XCTAssertNil(
            guardDecision(for: URL(string: "https://images.metmuseum.org/other/DP-29006-001.jpg")!, from: metStart)
        )
        XCTAssertNil(
            guardDecision(for: URL(string: "http://images2.metmuseum.org/CRDImages/ad/original/DP-29006-001.jpg")!, from: metStart)
        )
    }

    func testNonMetRedirectsAreUnaffectedByTheMetPathGuard() {
        // Met 가 아닌 허용 호스트는 같은 가드로 막히지 않아야 합니다. (www.artic.edu → 200 직접, 경로 제한 없음)
        let artic = URL(string: "https://www.artic.edu/iiif/2/1adf2696-8489-499b-cad2-821d7fde4b33/full/843,/0/default.jpg")!
        XCTAssertEqual(guardDecision(for: artic)?.url, artic)
        // 허용목록 밖 호스트 리다이렉트는 여전히 차단합니다.
        XCTAssertNil(guardDecision(for: URL(string: "https://example.com/CRDImages/image.jpg")!))
    }

    func testRelativeRedirectIsResolvedAgainstResponseURL() {
        let relative = URLRequest(url: URL(string: "/w/index.php?title=Special:Redirect/file/Migrant_Mother.jpg&width=1200")!)
        let followed = ImageRedirectPolicy.followedRequest(for: relative, responseURL: start)
        XCTAssertEqual(followed?.url?.scheme, "https")
        XCTAssertEqual(followed?.url?.host, "commons.wikimedia.org")

        // 응답 주소 기준으로 풀었을 때 다른 호스트로 가는 상대 주소는 차단합니다.
        let offHost = URLRequest(url: URL(string: "//evil.example/image.jpg")!)
        XCTAssertNil(ImageRedirectPolicy.followedRequest(for: offHost, responseURL: start))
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

    // MARK: - 2026-12-25 — day 순서·연속·range 일치 (GPT 합의 ⓑ: 자동 정렬 없이 거부)

    /// `DatasetValidator.validate` 가 던진 사유(`ValidationError.reason`)를 돌려줍니다. 통과하면 실패합니다.
    private func validationReason(
        _ dataset: Dataset,
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> String? {
        do {
            try DatasetValidator.validate(dataset)
            XCTFail("검증이 이 데이터셋을 거부해야 합니다", file: file, line: line)
            return nil
        } catch let error as DatasetValidator.ValidationError {
            return error.reason
        } catch {
            XCTFail("DatasetValidator.ValidationError 가 아닌 오류: \(error)", file: file, line: line)
            return nil
        }
    }

    func testOutOfOrderDaysAreRejected() {
        // 12/10·12/11 을 뒤바꾼 역순 — 정렬해 고치지 않고 거부합니다.
        var dataset = TestData.dataset(["2026-12-10", "2026-12-11", "2026-12-12"])
        dataset.artworks[0].schedule.day = "2026-12-11"
        dataset.artworks[1].schedule.day = "2026-12-10"
        XCTAssertEqual(validationReason(dataset), "day_order_1")
        TestAssertions.datasetIsRejected(dataset, "12/10·12/11 이 뒤바뀐 역순 데이터")
    }

    func testDayGapIsRejected() {
        // range 는 첫·마지막 day 와 맞지만 12/11 이 빠졌습니다 (빈 날).
        let gapped = TestData.dataset(["2026-12-10", "2026-12-12"])
        XCTAssertEqual(validationReason(gapped), "day_gap_1")
        TestAssertions.datasetIsRejected(gapped, "12/11 이 빠진 빈 날")
    }

    func testRangeMustMatchFirstAndLastDay() {
        var startMismatch = TestData.dataset(["2026-12-10", "2026-12-11"])
        startMismatch.range.start = "2026-12-09"
        XCTAssertEqual(validationReason(startMismatch), "range_mismatch")

        var endMismatch = TestData.dataset(["2026-12-10", "2026-12-11"])
        endMismatch.range.end = "2026-12-12"
        XCTAssertEqual(validationReason(endMismatch), "range_mismatch")

        var reversedRange = TestData.dataset(["2026-12-10", "2026-12-11"])
        reversedRange.range = Dataset.DateRange(start: "2026-12-11", end: "2026-12-10")
        XCTAssertEqual(validationReason(reversedRange), "range")

        TestAssertions.datasetIsValid(TestData.dataset(["2026-12-10", "2026-12-11"]))
    }

    func testSixtyDaySeasonPassesValidation() {
        // 시즌 2 를 이어 붙인 60점(하루씩 연속, range 일치)도 그대로 통과해야 합니다.
        let days = TestData.days(endingAt: "2027-01-31", count: 60)
        let dataset = TestData.dataset(days)
        XCTAssertEqual(days.count, 60)
        TestAssertions.datasetIsValid(dataset, "60점 시즌 2 이어 붙이기")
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
