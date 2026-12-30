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
//  무결성(P2):
//   · `daily-art.json.sig` (Ed25519 detached, base64) 를 **같은 정책·상한**으로 함께 받아
//     JSON 원문 바이트에 대한 서명을 검증합니다 (DatasetSignature, CryptoKit). 서명이 없거나
//     틀리면 `.invalid` 로 거부하고 캐시·번들은 건드리지 않습니다 — 서명 필수.
//   · `generated_at` 이 현재 캐시·번들보다 과거인 데이터셋은 거부합니다(다운그레이드/롤백 차단).
//
//  날짜 불변식(2026-12-25, GPT 합의 ⓑ):
//   · `schedule.day` 는 입력 순서대로 엄격 오름차순, 하루씩 연속(빈 날 없음), `range.start/end` 는
//     첫·마지막 `day` 와 정확히 일치해야 합니다. 잘못된 데이터는 자동 정렬로 고치지 않고 거부하며,
//     그때 앱은 마지막 정상 캐시 데이터를 유지합니다(RemoteFetcher invalid → 캐시 보존).
//
//  캐시 세대 갱신(2026-12-30):
//   · `.unchanged`(candidate == 기준선)여도 캐시의 `generated_at` 이 candidate 보다 과거면 캐시를 다시 저장합니다
//     (새 번들로 재설치했는데 App Group 캐시가 옛 세대인 경우 위젯이 옛 캐시를 읽는 것 방지).
//     저장에 성공했을 때만 detail `cache_refreshed` — 앱은 이를 받아 위젯 타임라인을 새로 그립니다.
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

    /// 서명 파일(`daily-art.json.sig`) 상한. base64 88자 + 개행 여유.
    static let maxSignatureBytes = DatasetSignature.maxSignatureFileBytes

    /// 서명 파일의 확장자. `daily-art.json` → `daily-art.json.sig`
    static let signatureExtension = "sig"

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

    enum Freshness: String {
        case accept      // 새 데이터 — 캐시를 교체합니다
        case unchanged   // generated_at 이 캐시와 같음 — 교체 생략
        case rollback    // generated_at 이 과거 — 다운그레이드 공격으로 보고 거부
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
        var previousDay: String?
        for (index, item) in dataset.artworks.enumerated() {
            guard KST.isValidDayKey(item.day) else {
                throw ValidationError(reason: "day_\(index)")
            }
            guard seenDays.insert(item.day).inserted else {
                throw ValidationError(reason: "duplicate_day_\(item.day)")
            }
            // 2026-12-25 — 입력 순서 기준 엄격 오름차순·하루씩 연속. `YYYY-MM-DD` 고정 폭이라 문자열 비교가 날짜 순서와 같습니다.
            if let previousDay {
                guard item.day > previousDay else {
                    throw ValidationError(reason: "day_order_\(index)")
                }
                guard KST.dayDiff(from: previousDay, to: item.day) == 1 else {
                    throw ValidationError(reason: "day_gap_\(index)")
                }
            }
            previousDay = item.day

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
                      fits(extras.originalTitle, RemoteFetchPolicy.maxExtrasLength),
                      fits(extras.excerptLabel, RemoteFetchPolicy.maxExtrasLength) else {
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

        // `range` 는 첫 `day` 와 마지막 `day` 와 정확히 같아야 합니다 (2026-12-25).
        guard let firstDay = dataset.artworks.first?.day,
              let lastDay = dataset.artworks.last?.day,
              dataset.range.start == firstDay,
              dataset.range.end == lastDay else {
            throw ValidationError(reason: "range_mismatch")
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
        generatedAtDate(raw) != nil
    }

    static func generatedAtDate(_ raw: String) -> Date? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let date = iso8601WithFraction.date(from: trimmed) { return date }
        return iso8601Basic.date(from: trimmed)
    }

    /// 롤백 방지 — 새 데이터셋의 `generated_at` 이 현재 캐시·번들의 기준 시각보다
    /// 과거면 받지 않습니다. 같으면 이미 가진 데이터이므로 쓰기를 생략합니다.
    static func freshness(candidate rawCandidate: String, baseline: Date?, hasCache: Bool = false) -> Freshness {
        // `validate` 를 통과한 값이지만, 방어적으로 파싱 실패는 받지 않습니다.
        guard let candidate = generatedAtDate(rawCandidate) else { return .rollback }
        guard let baseline else { return .accept }
        if candidate < baseline { return .rollback }
        if candidate == baseline && hasCache { return .unchanged }
        return .accept
    }

    /// `.unchanged`(candidate == 기준선)여도 **캐시 세대가 새 데이터보다 과거**면 캐시를 다시 저장해야 합니다. (2026-12-30)
    /// 예: 새 번들(60점 · generated_at 2026-12-30)로 재설치했는데 App Group 캐시가 옛 30점(2026-12-25)인 경우.
    /// 기준선은 `max(캐시, 번들)` 이라 candidate == 번들 → `.unchanged` 가 되고, 그대로 두면 위젯은
    /// 캐시(옛 30점)를 계속 읽습니다. 캐시가 없거나 손상돼 시각을 못 읽어도 저장합니다.
    /// 같거나 더 새 세대면 다시 쓰지 않습니다(롤백은 `freshness` 가 먼저 거부).
    static func shouldRefreshCache(candidate rawCandidate: String, cached cacheDate: Date?) -> Bool {
        guard let candidate = generatedAtDate(rawCandidate) else { return false }
        guard let cacheDate else { return true }
        return cacheDate < candidate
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

    /// 서명 검증을 마친 원문 바이트를 받아 구조 검증 후 데이터셋을 돌려줍니다.
    static func decodeAndValidate(_ data: Data) -> Dataset? {
        guard data.count <= RemoteFetchPolicy.maxDatasetBytes else { return nil }
        guard let dataset = try? JSONDecoder().decode(Dataset.self, from: data) else { return nil }
        guard (try? validate(dataset)) != nil else { return nil }
        return dataset
    }
}

// MARK: - 원격 받아오기

/// 다운로드 도중의 실패. 상태·사유 문자열로 바꾸는 일은 호출부가 합니다.
enum RemoteFetchFailure: Error {
    case noResponse
    case http(Int)
    case tooLarge
    case transport(String)
}

enum RemoteFetcher {
    static var remoteURL: URL? { URL(string: ArtworkStore.remoteURLString) }
    static let timeout: TimeInterval = 8

    /// `.unchanged` 였지만 옛 캐시를 새 세대로 교체·저장한 경우의 `detail`. (2026-12-30)
    static let cacheRefreshedDetail = "cache_refreshed"

    /// `.unchanged` 일 때 캐시가 옛 세대면 다시 저장합니다.
    /// **저장에 성공했을 때만** `cacheRefreshedDetail` 을 돌려주고, 저장하지 않았거나 실패하면 nil 입니다
    /// (캐시가 옛 세대로 남으므로 다음 실행에서 다시 시도).
    static func refreshStaleCache(candidate rawCandidate: String, cached cacheDate: Date?, save: () -> Bool) -> String? {
        guard DatasetValidator.shouldRefreshCache(candidate: rawCandidate, cached: cacheDate) else { return nil }
        return save() ? cacheRefreshedDetail : nil
    }

    /// 원격 JSON + 서명 1회 시도. 실패해도 캐시·번들 데이터는 그대로 남습니다.
    static func fetchAndCache(url: URL? = RemoteFetcher.remoteURL) async -> RemoteFetchResult {
        guard let url = RemoteFetchPolicy.validated(url) else {
            return RemoteFetchResult(status: .skipped, dataset: nil, detail: "url_policy")
        }
        guard let signatureURL = RemoteFetchPolicy.validated(url.appendingPathExtension(RemoteFetchPolicy.signatureExtension)) else {
            return RemoteFetchResult(status: .skipped, dataset: nil, detail: "signature_url_policy")
        }

        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = timeout
        configuration.timeoutIntervalForResource = timeout
        configuration.waitsForConnectivity = false
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.urlCache = nil
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }

        do {
            let payload = try await download(
                url,
                session: session,
                limit: RemoteFetchPolicy.maxDatasetBytes,
                accept: "application/json"
            )

            // 서명은 데이터셋과 같은 출처·같은 정책·같은 방식(스트리밍 상한)으로 받습니다.
            let signatureFile: Data
            do {
                signatureFile = try await download(
                    signatureURL,
                    session: session,
                    limit: RemoteFetchPolicy.maxSignatureBytes,
                    accept: "text/plain"
                )
            } catch let failure as RemoteFetchFailure {
                return signatureFailure(failure)
            }

            // ① 무결성: JSON 원문 바이트에 대한 Ed25519 서명. 서명이 없으면 받지 않습니다.
            let verification = DatasetSignature.verify(payload: payload, signatureFile: signatureFile)
            guard verification == .valid else {
                return RemoteFetchResult(status: .invalid, dataset: nil, detail: DatasetSignature.detail(for: verification))
            }

            // ② 구조·개수·길이·중복 검사 (서명된 바이트에 대해서만).
            guard let dataset = DatasetValidator.decodeAndValidate(payload) else {
                return RemoteFetchResult(status: .invalid, dataset: nil, detail: "validation")
            }

            // ③ 롤백 방지: 캐시·번들의 generated_at 보다 과거면 다운그레이드로 보고 거부합니다.
            let baseline = ArtworkStore.generatedAtBaseline()
            switch DatasetValidator.freshness(
                candidate: dataset.generatedAt,
                baseline: baseline.latest,
                hasCache: baseline.hasCache
            ) {
            case .rollback:
                return RemoteFetchResult(status: .invalid, dataset: nil, detail: "rollback")
            case .unchanged:
                // `.unchanged` = candidate == max(캐시, 번들). 번들이 캐시보다 새 세대면(재설치 뒤 옛 캐시)
                // 같은 데이터라도 캐시를 다시 저장해 위젯이 새 데이터를 읽게 합니다. (2026-12-30)
                let refreshed = refreshStaleCache(candidate: dataset.generatedAt, cached: baseline.cache) {
                    ArtworkStore.saveCache(dataset)
                }
                return RemoteFetchResult(status: .ok, dataset: dataset, detail: refreshed ?? "unchanged")
            case .accept:
                ArtworkStore.saveCache(dataset)
                return RemoteFetchResult(status: .ok, dataset: dataset, detail: nil)
            }
        } catch let failure as RemoteFetchFailure {
            return datasetFailure(failure)
        } catch {
            return RemoteFetchResult(status: .failed, dataset: nil, detail: error.localizedDescription)
        }
    }

    // MARK: - 다운로드 (전체 적재 전 누적 바이트 상한)

    private static func download(
        _ url: URL,
        session: URLSession,
        limit: Int,
        accept: String
    ) async throws -> Data {
        var request = URLRequest(url: url)
        request.timeoutInterval = timeout
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue(accept, forHTTPHeaderField: "Accept")

        do {
            let (bytes, response) = try await session.bytes(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw RemoteFetchFailure.noResponse
            }
            guard (200...299).contains(http.statusCode) else {
                throw RemoteFetchFailure.http(http.statusCode)
            }
            if http.expectedContentLength > Int64(limit) {
                throw RemoteFetchFailure.tooLarge
            }

            var data = Data()
            data.reserveCapacity(min(limit, 256 * 1024))
            for try await byte in bytes {
                data.append(byte)
                if data.count > limit {
                    throw RemoteFetchFailure.tooLarge
                }
            }
            return data
        } catch let failure as RemoteFetchFailure {
            throw failure
        } catch {
            throw RemoteFetchFailure.transport(error.localizedDescription)
        }
    }

    // MARK: - 실패 사유

    private static func datasetFailure(_ failure: RemoteFetchFailure) -> RemoteFetchResult {
        switch failure {
        case .noResponse:
            return RemoteFetchResult(status: .failed, dataset: nil, detail: "no_response")
        case .http(let code):
            return RemoteFetchResult(status: .failed, dataset: nil, detail: "http_\(code)")
        case .tooLarge:
            return RemoteFetchResult(status: .invalid, dataset: nil, detail: "too_large")
        case .transport(let detail):
            return RemoteFetchResult(status: .failed, dataset: nil, detail: detail)
        }
    }

    /// 서명 파일이 없으면(404) 서명 없는 데이터셋이므로 **받지 않습니다**(서명 필수).
    private static func signatureFailure(_ failure: RemoteFetchFailure) -> RemoteFetchResult {
        switch failure {
        case .noResponse:
            return RemoteFetchResult(status: .failed, dataset: nil, detail: "signature_no_response")
        case .http(404), .http(410):
            return RemoteFetchResult(status: .invalid, dataset: nil, detail: "signature_missing")
        case .http(let code):
            return RemoteFetchResult(status: .failed, dataset: nil, detail: "signature_http_\(code)")
        case .tooLarge:
            return RemoteFetchResult(status: .invalid, dataset: nil, detail: "signature_too_large")
        case .transport(let detail):
            return RemoteFetchResult(status: .failed, dataset: nil, detail: "signature_\(detail)")
        }
    }
}
