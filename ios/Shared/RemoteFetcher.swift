//
//  RemoteFetcher.swift
//  하루 한 점 (Daily Masterpiece) — 원격 JSON 가져오기
//
//  앱이 실행될 때만 원격 daily-art.json 을 받아 검증한 뒤 App Group 캐시에
//  원자적으로 저장합니다. 위젯은 이 파일을 호출하지 않습니다(네트워크 0회).
//  검증에 실패하면 기존 캐시를 절대 덮어쓰지 않습니다.
//

import Foundation

enum RemoteFetchStatus: String {
    case ok       // 받아서 검증·캐시 성공
    case skipped  // 주소가 없거나 http(s)가 아님
    case invalid  // 받았지만 스키마·내용 검증 실패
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

        var seenDays = Set<String>()
        for (index, item) in dataset.artworks.enumerated() {
            guard KST.isValidDayKey(item.day) else {
                throw ValidationError(reason: "day_\(index)")
            }
            guard seenDays.insert(item.day).inserted else {
                throw ValidationError(reason: "duplicate_day_\(item.day)")
            }
            guard !item.artworkID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw ValidationError(reason: "id_\(index)")
            }
            guard !item.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw ValidationError(reason: "title_\(index)")
            }
            guard item.story.body.count >= 20 else {
                throw ValidationError(reason: "story_\(index)")
            }
            if let image = item.image, image.full == nil, image.thumbnail == nil {
                throw ValidationError(reason: "image_\(index)")
            }
        }
    }

    static func decodeAndValidate(_ data: Data) -> Dataset? {
        guard let dataset = try? JSONDecoder().decode(Dataset.self, from: data) else { return nil }
        guard (try? validate(dataset)) != nil else { return nil }
        return dataset
    }
}

enum RemoteFetcher {
    static var remoteURL: URL? { URL(string: ArtworkStore.remoteURLString) }
    static let timeout: TimeInterval = 8

    /// 원격 JSON 1회 시도. 실패해도 캐시·번들 데이터는 그대로 남습니다.
    static func fetchAndCache(url: URL? = RemoteFetcher.remoteURL) async -> RemoteFetchResult {
        guard let url, let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http" else {
            return RemoteFetchResult(status: .skipped, dataset: nil, detail: "no_remote_url")
        }

        var request = URLRequest(url: url)
        request.timeoutInterval = timeout
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("application/json, text/plain, */*", forHTTPHeaderField: "Accept")

        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = timeout
        configuration.timeoutIntervalForResource = timeout
        configuration.waitsForConnectivity = false
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        let session = URLSession(configuration: configuration)

        do {
            let (data, response) = try await session.data(for: request)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                return RemoteFetchResult(status: .failed, dataset: nil, detail: "http_\(http.statusCode)")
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
