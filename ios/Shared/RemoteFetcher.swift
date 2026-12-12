//
//  RemoteFetcher.swift
//  하루 한 점 (Daily Masterpiece) — 원격 JSON 가져오기
//
//  앱이 실행될 때만 원격 daily-art.json 을 받아 검증한 뒤 App Group 캐시에
//  원자적으로 저장합니다. 위젯은 이 파일을 호출하지 않습니다(네트워크 0회).
//  검증에 실패하면 기존 캐시를 절대 덮어쓰지 않습니다.
//
//  수집 경계(RemoteFetchPolicy):
//   · `https` 만, 호스트는 허용목록 고정, 자격증명·비표준 포트 거부
//   · Content-Length 선확인 + 스트리밍 수신 누적 1 MiB 상한 (넘으면 즉시 중단)
//   · 데이터셋 구조·개수·길이·중복 상한 검사 (DatasetValidator)
//

import Foundation

enum RemoteFetchStatus: String {
    case ok       // 받아서 검증·캐시 성공
    case skipped  // 주소가 없거나 정책(https·호스트)을 통과하지 못함
    case invalid  // 받았지만 스키마·내용·크기 검증 실패
    case failed   // 네트워크·HTTP 오류
}

struct RemoteFetchResult {
    var status: RemoteFetchStatus
    var dataset: Dataset?
    var detail: String?

    /// 화면에 "최신 작품을 불러오지 못해…" 안내를 띄울지 판단합니다.
    /// (invalid·failed 만 true, 정상·건너뜀은 false)
    var isRemoteFailure: Bool {
        status == .invalid || status == .failed
    }
}

// MARK: - 수집 정책 (상수 1곳)

enum RemoteFetchPolicy {
    /// 원격 JSON 을 받아올 수 있는 호스트. 여기 없는 호스트는 요청 자체를 만들지 않습니다.
    static let allowedHosts: Set<String> = ["raw.githubusercontent.com"]

    /// 데이터셋 응답 상한. (현재 145 KB → 7배 여유)
    static let maxDatasetBytes = 1_048_576

    // 데이터셋 구조 상한 — 원격 데이터가 커져도 메모리·화면이 버티는 범위.
    static let maxArtworks = 400
    static let maxTitleLength = 200
    static let maxCreatorLength = 200
    static let maxDateDisplayLength = 200
    static let maxMediaLength = 200
    static let maxHeadlineLength = 400
    static let maxFactsLength = 4_000
    static let maxBodyLength = 10_000
    static let maxExtrasLength = 4_000
    static let maxReferenceLabelLength = 120
    static let maxReferences = 12
    static let maxArtworkIDLength = 80

    /// `https` + 호스트 고정 + 자격증명/비표준 포트/프래그먼트 거부.
    static func validated(_ url: URL?) -> URL? {
        guard let url,
              url.scheme?.lowercased() == "https",
              let host = url.host?.lowercased(),
              allowedHosts.contains(host),
              url.user == nil,
              url.password == nil,
              url.port == nil || url.port == 443,
              url.fragment == nil
        else { return nil }
        return url
    }
}

// MARK: - 검증

enum DatasetValidator {
    struct ValidationError: Error, CustomStringConvertible {
        var reason: String
        var description: String { reason }
    }

    static func validate(_ dataset: Dataset) throws {
        guard dataset.schemaVersion == ArtworkStore.schemaVersion else {
            throw ValidationError(reason: "schema_version")
        }
        guard !dataset.artworks.isEmpty else {
            throw ValidationError(reason: "artworks")
        }
        guard dataset.artworks.count <= RemoteFetchPolicy.maxArtworks else {
            throw ValidationError(reason: "artworks_count_\(dataset.artworks.count)")
        }
        guard isISO8601(dataset.generatedAt) else {
            throw ValidationError(reason: "generated_at")
        }
        guard KST.isValidDayKey(dataset.range.start),
              KST.isValidDayKey(dataset.range.end),
              dataset.range.start <= dataset.range.end else {
            throw ValidationError(reason: "range")
        }

        var seenDays = Set<String>()
        var seenIDs = Set<String>()
        for (index, item) in dataset.artworks.enumerated() {
            guard KST.isValidDayKey(item.day) else {
                throw ValidationError(reason: "day_\(index)")
            }
            guard seenDays.insert(item.day).inserted else {
                throw ValidationError(reason: "duplicate_day_\(item.day)")
            }

            let artworkID = item.artworkID.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !artworkID.isEmpty, artworkID.count <= RemoteFetchPolicy.maxArtworkIDLength else {
                throw ValidationError(reason: "id_\(index)")
            }
            guard seenIDs.insert(artworkID).inserted else {
                throw ValidationError(reason: "duplicate_id_\(artworkID)")
            }

            guard fits(item.title, RemoteFetchPolicy.maxTitleLength),
                  !item.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw ValidationError(reason: "title_\(index)")
            }
            guard fits(item.creator, RemoteFetchPolicy.maxCreatorLength),
                  fits(item.dateDisplay, RemoteFetchPolicy.maxDateDisplayLength),
                  fits(item.media, RemoteFetchPolicy.maxMediaLength) else {
                throw ValidationError(reason: "meta_\(index)")
            }

            guard item.story.body.count >= 20,
                  fits(item.story.body, RemoteFetchPolicy.maxBodyLength) else {
                throw ValidationError(reason: "story_\(index)")
            }
            guard fits(item.story.headline, RemoteFetchPolicy.maxHeadlineLength),
                  fits(item.story.facts, RemoteFetchPolicy.maxFactsLength),
                  fits(item.story.teaserHint, RemoteFetchPolicy.maxHeadlineLength) else {
                throw ValidationError(reason: "story_text_\(index)")
            }

            if let references = item.story.references {
                guard references.count <= RemoteFetchPolicy.maxReferences else {
                    throw ValidationError(reason: "references_\(index)")
                }
                for reference in references {
                    guard fits(reference.label, RemoteFetchPolicy.maxReferenceLabelLength),
                          !reference.label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                          reference.url.count <= URLLinkPolicy.maxURLLength else {
                        throw ValidationError(reason: "reference_\(index)")
                    }
                }
            }

            if let image = item.image {
                guard image.full != nil || image.thumbnail != nil else {
                    throw ValidationError(reason: "image_\(index)")
                }
                guard fits(image.full, URLLinkPolicy.maxURLLength),
                      fits(image.thumbnail, URLLinkPolicy.maxURLLength),
                      fits(image.fallback, URLLinkPolicy.maxURLLength),
                      fits(image.credit, RemoteFetchPolicy.maxExtrasLength) else {
                    throw ValidationError(reason: "image_field_\(index)")
                }
                // 이미지 주소는 https 만 — 스킴이 다르면 데이터셋을 받지 않습니다.
                for raw in [image.full, image.thumbnail, image.fallback] {
                    guard let raw, !raw.isEmpty else { continue }
                    guard URLLinkPolicy.safeHTTPS(raw) != nil else {
                        throw ValidationError(reason: "image_url_\(index)")
                    }
                }
            }

            if let extras = item.extras {
                guard fits(extras.textExcerpt, RemoteFetchPolicy.maxExtrasLength),
                      fits(extras.translationExcerpt, RemoteFetchPolicy.maxExtrasLength),
                      fits(extras.originalTitle, RemoteFetchPolicy.maxExtrasLength) else {
                    throw ValidationError(reason: "extras_\(index)")
                }
            }

            guard colorFits(item.image?.dominantColor),
                  colorFits(item.extras?.accentColor),
                  colorFits(item.extras?.dominantColor),
                  colorFits(item.extras?.backgroundColor) else {
                throw ValidationError(reason: "color_\(index)")
            }
            guard focalPointFits(item.image?.focalPoint),
                  focalPointFits(item.extras?.focalPoint) else {
                throw ValidationError(reason: "focal_point_\(index)")
            }
        }
    }

    private static func fits(_ value: String?, _ limit: Int) -> Bool {
        guard let value else { return true }
        return value.count <= limit
    }

    private static func colorFits(_ value: String?) -> Bool {
        guard let value, !value.isEmpty else { return true }
        return URLLinkPolicy.isHexColor(value)
    }

    private static func focalPointFits(_ value: [Double]?) -> Bool {
        guard let value else { return true }
        return value.count == 2 && value.allSatisfy { $0 >= 0 && $0 <= 1 }
    }

    /// `generated_at` 은 ISO 8601(예: 2026-12-07T09:40:00+09:00)이어야 합니다.
    static func isISO8601(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        if iso8601WithFraction.date(from: trimmed) != nil { return true }
        return iso8601Basic.date(from: trimmed) != nil
    }

    private static let iso8601Basic: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()

    private static let iso8601WithFraction: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    static func decodeAndValidate(_ data: Data) -> Dataset? {
        guard data.count <= RemoteFetchPolicy.maxDatasetBytes else { return nil }
        guard let dataset = try? JSONDecoder().decode(Dataset.self, from: data) else { return nil }
        guard (try? validate(dataset)) != nil else { return nil }
        return dataset
    }
}

// MARK: - 원격 받아오기

enum RemoteFetcher {
    static var remoteURL: URL? { URL(string: ArtworkStore.remoteURLString) }
    static let timeout: TimeInterval = 8

    /// 원격 JSON 1회 시도. 실패해도 캐시·번들 데이터는 그대로 남습니다.
    static func fetchAndCache(url: URL? = RemoteFetcher.remoteURL) async -> RemoteFetchResult {
        guard let url = RemoteFetchPolicy.validated(url) else {
            return RemoteFetchResult(status: .skipped, dataset: nil, detail: "url_policy")
        }

        var request = URLRequest(url: url)
        request.timeoutInterval = timeout
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = timeout
        configuration.timeoutIntervalForResource = timeout
        configuration.waitsForConnectivity = false
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.urlCache = nil
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }

        do {
            // 전체를 메모리에 올리기 전에 바이트를 세며 받습니다.
            let (bytes, response) = try await session.bytes(for: request)
            guard let http = response as? HTTPURLResponse else {
                return RemoteFetchResult(status: .failed, dataset: nil, detail: "no_response")
            }
            guard (200...299).contains(http.statusCode) else {
                return RemoteFetchResult(status: .failed, dataset: nil, detail: "http_\(http.statusCode)")
            }
            if http.expectedContentLength > Int64(RemoteFetchPolicy.maxDatasetBytes) {
                return RemoteFetchResult(status: .invalid, dataset: nil, detail: "too_large")
            }

            var data = Data()
            data.reserveCapacity(256 * 1024)
            for try await byte in bytes {
                data.append(byte)
                if data.count > RemoteFetchPolicy.maxDatasetBytes {
                    return RemoteFetchResult(status: .invalid, dataset: nil, detail: "too_large")
                }
            }

            guard let dataset = DatasetValidator.decodeAndValidate(data) else {
                return RemoteFetchResult(status: .invalid, dataset: nil, detail: "validation")
            }
            ArtworkStore.saveCache(dataset)
            return RemoteFetchResult(status: .ok, dataset: dataset, detail: nil)
        } catch {
            return RemoteFetchResult(status: .failed, dataset: nil, detail: error.localizedDescription)
        }
    }
}
