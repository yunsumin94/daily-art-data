//
//  ArtworkImageView.swift
//  하루 한 점 (Daily Masterpiece) — 작품 이미지·라이트박스
//
//  · 캐시(메모리 NSCache + App Group 디스크)에서 먼저 찾고, 없으면 받아옵니다.
//  · full → thumbnail → fallback 순서로 2차 폴백까지 시도합니다.
//  · 주소는 `URLLinkPolicy.safeImageURL` 통과분만( https + 이미지 호스트 ),
//    리다이렉트 홉마다 다음 주소를 같은 정책으로 다시 검사합니다(허용 밖이면 차단).
//    받은 바이트는 12 MB·40 MP 상한 안에서만, 디코드는 ImageIO 다운샘플(2048px)로 합니다.
//  · 실패해도 이야기 본문은 그대로 읽을 수 있도록 자리만 안내로 바꿉니다.
//

import SwiftUI
import UIKit
import ImageIO
import CryptoKit

// MARK: - 수집 정책 (이미지)

enum ImageFetchPolicy {
    /// 한 장의 응답 바이트 상한.
    static let maxBytes = 12 * 1024 * 1024
    /// 디코드 전에 거르는 픽셀 수 상한 (40 MP).
    static let maxPixels = 40_000_000
    /// 다운샘플 최대 변 (2048px) — 화면·라이트박스에 충분하고 메모리는 고정.
    static let maxPixelSize: CGFloat = 2_048

    static let requestTimeout: TimeInterval = 15
    static let resourceTimeout: TimeInterval = 20

    static let memoryCountLimit = 24
    static let memoryCostLimit = 64 * 1024 * 1024
    static let diskLimitBytes = 200 * 1024 * 1024
}

// MARK: - 리다이렉트 홉 가드

/// 이미지 리다이렉트 홉 정책 — 데이터의 첫 주소만 허용목록으로 검사하면 리다이렉트를 따라
/// 허용목록 밖 호스트에 닿을 수 있습니다. (2026-12-22: Wikimedia Commons
/// `commons.wikimedia.org/wiki/Special:FilePath/…` → `thumb.wikimedia.org`,
/// 2026-12-23: Met `images.metmuseum.org` → `images2.metmuseum.org`)
/// 그래서 홉마다 다음 주소를 `URLLinkPolicy.safeImageURL` 로 다시 검사합니다.
enum ImageRedirectPolicy {
    /// 리다이렉트로 따라갈 다음 요청. `Location` 이 상대 주소면 응답 주소 기준으로 풀고,
    /// `URLLinkPolicy.safeImageURL` 을 통과할 때만 그대로 돌려줍니다. 허용 밖이면 nil(차단).
    static func followedRequest(for request: URLRequest, responseURL: URL?) -> URLRequest? {
        guard let candidate = request.url else { return nil }
        let resolved: URL
        if candidate.scheme == nil, let responseURL,
           let absolute = URL(string: candidate.relativeString, relativeTo: responseURL)?.absoluteURL {
            resolved = absolute
        } else {
            resolved = candidate
        }
        guard let allowed = URLLinkPolicy.safeImageURL(resolved.absoluteString) else { return nil }
        var safe = request
        safe.url = allowed
        return safe
    }
}

/// `URLSessionTaskDelegate` — 리다이렉트 홉마다 `ImageRedirectPolicy` 로 다음 주소를 검사하고,
/// 허용 밖이면 리다이렉트를 따르지 않고(task 취소) 차단합니다.
final class ImageRedirectGuard: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        guard let allowed = ImageRedirectPolicy.followedRequest(for: request, responseURL: response.url) else {
            task.cancel()
            completionHandler(nil)
            return
        }
        completionHandler(allowed)
    }
}

// MARK: - 이미지 로더 (캐시)

@MainActor
final class ArtworkImageLoader {
    static let shared = ArtworkImageLoader()

    private let memory = NSCache<NSString, UIImage>()
    private let session: URLSession
    private var didPrepareDirectory = false

    private init() {
        // 쿠키·URLCache 를 두지 않습니다. 디스크 캐시는 아래 자체 구현 하나만 씁니다.
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = ImageFetchPolicy.requestTimeout
        configuration.timeoutIntervalForResource = ImageFetchPolicy.resourceTimeout
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.urlCache = nil
        configuration.httpMaximumConnectionsPerHost = 2
        // 리다이렉트 홉 가드 — 세션이 delegate 를 붙잡으므로 수명은 이 싱글턴과 같습니다.
        session = URLSession(configuration: configuration, delegate: ImageRedirectGuard(), delegateQueue: nil)
        memory.countLimit = ImageFetchPolicy.memoryCountLimit
        memory.totalCostLimit = ImageFetchPolicy.memoryCostLimit
    }

    func image(for url: URL) async -> UIImage? {
        guard URLLinkPolicy.safeImageURL(url.absoluteString) != nil else { return nil }
        let key = url.absoluteString as NSString
        if let cached = memory.object(forKey: key) { return cached }

        if let disk = loadFromDisk(url) {
            memory.setObject(disk, forKey: key, cost: Self.cost(of: disk))
            return disk
        }

        guard let downloaded = await download(url) else { return nil }
        memory.setObject(downloaded.image, forKey: key, cost: downloaded.cost)
        saveToDisk(downloaded.data, url)
        return downloaded.image
    }

    // MARK: 받아오기

    private func download(_ url: URL) async -> (image: UIImage, data: Data, cost: Int)? {
        var request = URLRequest(url: url)
        request.timeoutInterval = ImageFetchPolicy.requestTimeout
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("image/*", forHTTPHeaderField: "Accept")

        do {
            let (data, response) = try await session.data(for: request)
            if let http = response as? HTTPURLResponse {
                guard (200...299).contains(http.statusCode) else { return nil }
                if http.expectedContentLength > Int64(ImageFetchPolicy.maxBytes) { return nil }
            }
            guard data.count <= ImageFetchPolicy.maxBytes else { return nil }
            guard let image = Self.downsampled(from: data) else { return nil }
            return (image, data, Self.cost(of: image))
        } catch {
            return nil
        }
    }

    /// 헤더만 읽어 픽셀 수를 확인한 뒤 줄여서 디코드합니다 (원본 전체 디코드 회피).
    private static func downsampled(from data: Data) -> UIImage? {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        // CFDictionary 는 NSDictionary 와 toll-free 브리징이라 `as? NSDictionary` 는
        // "항상 성공하는 조건부 다운캐스트" 경고를 냅니다. Swift 사전으로 바로 브리징합니다.
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int,
              width > 0, height > 0,
              width <= ImageFetchPolicy.maxPixels / height
        else { return nil }

        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: ImageFetchPolicy.maxPixelSize,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        guard let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }
        return UIImage(cgImage: thumbnail)
    }

    private static func cost(of image: UIImage) -> Int {
        guard let cgImage = image.cgImage else { return 0 }
        return max(0, cgImage.bytesPerRow * cgImage.height)
    }

    // MARK: 디스크 캐시

    private func directory() -> URL? {
        let base: URL?
        if let container = ArtworkStore.containerURL() {
            base = container.appendingPathComponent("Caches/Artworks", isDirectory: true)
        } else {
            base = FileManager.default
                .urls(for: .cachesDirectory, in: .userDomainMask)
                .first?
                .appendingPathComponent("Artworks", isDirectory: true)
        }
        guard let url = base else { return nil }
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        if !didPrepareDirectory {
            didPrepareDirectory = true
            var mutable = url
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try? mutable.setResourceValues(values)
        }
        return url
    }

    private func fileURL(for url: URL) -> URL? {
        guard let directory = directory() else { return nil }
        let digest = SHA256.hash(data: Data(url.absoluteString.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
        return directory.appendingPathComponent(digest).appendingPathExtension("img")
    }

    private func loadFromDisk(_ url: URL) -> UIImage? {
        guard let fileURL = fileURL(for: url) else { return nil }
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: fileURL.path),
              let size = attributes[.size] as? NSNumber,
              size.intValue > 0,
              size.intValue <= ImageFetchPolicy.maxBytes,
              let data = try? Data(contentsOf: fileURL, options: .mappedIfSafe) else { return nil }
        return Self.downsampled(from: data)
    }

    private func saveToDisk(_ data: Data, _ url: URL) {
        guard data.count <= ImageFetchPolicy.maxBytes, let fileURL = fileURL(for: url) else { return }
        try? data.write(
            to: fileURL,
            options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
        )
        trimDiskCacheIfNeeded()
    }

    /// 200 MB 를 넘으면 수정일이 오래된 파일부터 지웁니다.
    private func trimDiskCacheIfNeeded() {
        guard let directory = directory() else { return }
        let keys: Set<URLResourceKey> = [.fileSizeKey, .contentModificationDateKey, .isRegularFileKey]
        guard let entries = try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: Array(keys),
            options: [.skipsHiddenFiles]
        ) else { return }

        var total = 0
        var files: [(url: URL, size: Int, modified: Date)] = []
        for entry in entries {
            guard let values = try? entry.resourceValues(forKeys: keys),
                  values.isRegularFile == true,
                  let size = values.fileSize,
                  let modified = values.contentModificationDate else { continue }
            total += size
            files.append((entry, size, modified))
        }
        guard total > ImageFetchPolicy.diskLimitBytes else { return }

        for file in files.sorted(by: { $0.modified < $1.modified }) {
            guard total > ImageFetchPolicy.diskLimitBytes else { break }
            try? FileManager.default.removeItem(at: file.url)
            total -= file.size
        }
    }
}

// MARK: - 이미지 표시

struct ArtworkImageView: View {
    let image: ArtworkImage
    let title: String
    var onOpen: (UIImage) -> Void = { _ in }

    @State private var uiImage: UIImage?
    @State private var didFail = false

    var body: some View {
        Group {
            if let uiImage {
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFit()
                    .contentShape(Rectangle())
                    .onTapGesture { onOpen(uiImage) }
                    .accessibilityLabel(title)
                    .accessibilityAddTraits(.isImage)
            } else if didFail {
                ImageFailureView()
            } else {
                PlateLoadingView()
            }
        }
        .frame(maxWidth: .infinity)
        .task(id: image.full ?? image.thumbnail ?? "") {
            await load()
        }
    }

    @MainActor
    private func load() async {
        uiImage = nil
        didFail = false
        for url in image.candidateURLs {
            if let loaded = await ArtworkImageLoader.shared.image(for: url) {
                uiImage = loaded
                return
            }
        }
        didFail = true
    }
}

/// 이미지를 불러오는 동안 — 종이 위에서 숨 쉬는 한 줄.
struct PlateLoadingView: View {
    @State private var breathing = false

    var body: some View {
        ZStack {
            Palette.paperLight
            Text("작품을 불러오는 중")
                .font(Typography.serif(11.5))
                .tracking(1.6)
                .foregroundStyle(Palette.metaGray)
                .opacity(breathing ? 0.85 : 0.45)
        }
        .frame(maxWidth: .infinity, minHeight: 240)
        .onAppear {
            withAnimation(.easeInOut(duration: 2.4).repeatForever(autoreverses: true)) {
                breathing = true
            }
        }
    }
}

/// 이미지가 끝내 오지 않았을 때 — 이야기는 계속 읽을 수 있게.
struct ImageFailureView: View {
    var body: some View {
        VStack(spacing: 8) {
            Text("이미지를 불러오지 못했어요")
                .font(Typography.serif(14))
                .foregroundStyle(Palette.ink)
            Text("연결을 확인한 뒤 다시 열어 주세요.\n이야기는 아래에서 이어집니다.")
                .font(Typography.sans(11))
                .lineSpacing(6)
                .multilineTextAlignment(.center)
                .foregroundStyle(Palette.inkMuted)
        }
        .padding(22)
        .frame(maxWidth: .infinity, minHeight: 240)
        .background(Palette.paperLight)
    }
}

// MARK: - 라이트박스 (확대·가로 보기)

struct LightboxItem: Identifiable {
    let id = UUID()
    let title: String
    let image: UIImage
}

struct ArtworkLightbox: View {
    let item: LightboxItem
    @Environment(\.dismiss) private var dismiss

    @State private var scale: CGFloat = 1
    @State private var steadyScale: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var steadyOffset: CGSize = .zero
    @State private var rotation: Double = 0

    var body: some View {
        ZStack {
            Color.black.opacity(0.97)
                .ignoresSafeArea()

            Image(uiImage: item.image)
                .resizable()
                .scaledToFit()
                .rotationEffect(.degrees(rotation))
                .scaleEffect(scale)
                .offset(offset)
                .gesture(magnifyGesture.simultaneously(with: dragGesture))
                .onTapGesture(count: 2) { toggleZoom() }
                .padding(rotation == 0 ? 0 : 14)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            VStack {
                Spacer()
                controlBar
                    .padding(.bottom, 26)
            }
        }
        .statusBarHidden()
        .accessibilityAddTraits(.isModal)
    }

    private var controlBar: some View {
        HStack(spacing: 8) {
            barButton("가로 보기", active: rotation != 0) {
                rotation = rotation == 0 ? 90 : 0
                resetView()
            }
            barSeparator
            barButton("원래 크기", active: false) { resetView() }
            barSeparator
            barButton("닫기", active: false) { dismiss() }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(Color(hex: 0x1C1B18).opacity(0.82))
        .clipShape(Capsule())
        .overlay(Capsule().stroke(Color.white.opacity(0.16), lineWidth: 1))
    }

    private var barSeparator: some View {
        Rectangle()
            .fill(Color.white.opacity(0.18))
            .frame(width: 1, height: 14)
    }

    private func barButton(_ title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(Typography.sans(12))
                .tracking(0.4)
                .foregroundStyle(active ? Color.white : Color(hex: 0xF2EDE2))
                .padding(.horizontal, 13)
                .padding(.vertical, 7)
                .background(active ? Color.white.opacity(0.18) : Color.clear)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private var magnifyGesture: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                scale = min(5, max(1, steadyScale * value.magnification))
                if scale <= 1 { offset = .zero }
            }
            .onEnded { _ in
                steadyScale = scale
                if scale <= 1 {
                    scale = 1
                    offset = .zero
                    steadyOffset = .zero
                }
            }
    }

    private var dragGesture: some Gesture {
        DragGesture()
            .onChanged { value in
                guard scale > 1 else { return }
                offset = CGSize(
                    width: steadyOffset.width + value.translation.width,
                    height: steadyOffset.height + value.translation.height
                )
            }
            .onEnded { _ in
                steadyOffset = offset
            }
    }

    private func resetView() {
        withAnimation(.easeOut(duration: 0.2)) {
            scale = 1
            steadyScale = 1
            offset = .zero
            steadyOffset = .zero
        }
    }

    private func toggleZoom() {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
            if scale > 1 {
                scale = 1
                steadyScale = 1
                offset = .zero
                steadyOffset = .zero
            } else {
                scale = 2.4
                steadyScale = 2.4
            }
        }
    }
}
