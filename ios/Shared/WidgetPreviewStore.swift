//
//  WidgetPreviewStore.swift
//  하루 한 점 (Daily Masterpiece) — 위젯 미니멀 프리뷰 저장소 (앱·위젯 공용)
//
//  2026-12-26 — 오늘의 카드를 한 번 뽑은 뒤에는 홈 화면 위젯이 봉투 대신 오늘 작품을
//  최소한으로 보여 줍니다(사용자 선택 '✨ 미니멀 — 작품 사진이 카드 꽉 차게 + 하단에 작게 제목만' →
//  2026-12-26 2차: 작품을 자르지 않고 비율 그대로 맞춤(scaledToFit) · 남는 자리는 코튼지 바탕).
//
//  위젯은 네트워크를 쓰지 않으므로, 앱이 이미 받아 둔 작품 이미지를 줄여서 App Group 컨테이너
//  `Library/Caches/dailyart/widget_previews/{day}.jpg` 에 저장하고 위젯 타임라인을 새로 고칩니다.
//    · 긴 변 900 px 이하 · JPEG 품질 0.82(300 KB 를 넘으면 품질을 낮춰 다시) · 300 KB 상한
//      → 위젯 익스텐션 메모리 상한(~30 MB) 안에 넉넉히 들어가는 가벼운 썸네일
//    · 새 날짜를 저장할 때 다른 날짜 파일은 지워서 저장 공간이 늘지 않습니다
//    · 위젯은 이 파일만 읽습니다. 파일이 없으면 봉투(1안 오리지널)로 그대로 되돌아갑니다
//
//  열림 판정(`isOpened`)은 순수 함수입니다 — `drawnDay == dayKey` 이고 준비 중이 아니며,
//  그 날짜가 지금(KST) 오늘일 때만. 날짜가 바뀌면 비교가 저절로 어긋나 자정에 봉투로 돌아갑니다.
//
//  앱·위젯 두 타깃에서 컴파일되므로 앱 전용 API 는 쓰지 않습니다(UIKit 그리기·ImageIO 디코드만).
//

import Foundation
import UIKit
import ImageIO

// MARK: - 열린 상태에서 그릴 프리뷰의 종류

/// 열린 상태 위젯이 실제로 무엇을 그릴지 — 봉투로 되돌아가는 조건까지 순수 함수로 둡니다.
enum WidgetOpenedPreviewKind: Equatable {
    /// 봉투(1안 오리지널) — 아직 안 열었거나, 열었어도 보여 줄 이미지·발췌가 없을 때
    case sealed
    /// 회화·사진·조각 — App Group 프리뷰 이미지를 자르지 않고 비율 그대로 위젯 안에 맞춤
    case artwork
    /// 문학 — 코튼지 바탕에 발췌 한두 줄
    case literature
}

enum WidgetPreviewStore {
    // MARK: - 상수

    /// App Group 컨테이너의 `Library/Caches/dailyart/` 아래 하위 폴더 이름.
    static let directoryName = "widget_previews"
    static let fileExtension = "jpg"
    /// 프리뷰의 긴 변 상한(px) — 위젯 메모리 상한을 지키는 가벼운 크기.
    static let maxLongSide: CGFloat = 900
    /// 기본 JPEG 품질.
    static let jpegQuality: CGFloat = 0.82
    /// 300 KB 를 넘으면 이 품질들로 차례로 다시 인코딩합니다.
    static let fallbackQualities: [CGFloat] = [0.72, 0.62, 0.5]
    /// 프리뷰 파일 하나의 바이트 상한. 넘으면 읽지 않고 봉투로 되돌아갑니다.
    static let maxPreviewBytes = 300 * 1024

    // MARK: - 열림 판정 (순수 함수)

    /// 위젯이 '열린 상태'인지 — 그 날짜의 카드를 뽑았으면(`drawnDay == dayKey`) 열려 있습니다.
    ///
    /// · 준비 중(`pending`)이면 뽑은 기록이 있어도 열지 않습니다.
    /// · 날짜 키가 하루 넘어가면(자정 KST) `drawnDay` 와 어긋나 저절로 봉투로 돌아갑니다.
    /// · 오늘보다 지난 날짜 키(지연 렌더된 옛 엔트리)도 열지 않습니다 — 위젯은 오늘의 작품만 보여 줍니다.
    static func isOpened(drawnDay: String?, dayKey: String, pending: Bool, now: Date = Date()) -> Bool {
        guard !pending, KST.isValidDayKey(dayKey) else { return false }
        guard let drawnDay, drawnDay == dayKey else { return false }
        return KST.dayKey(from: now) == dayKey
    }

    /// 시각 장르(회화·사진·조각)만 프리뷰 이미지를 씁니다. 문학은 발췌 글을 보여 줍니다.
    static func usesPreviewImage(for genre: Genre) -> Bool {
        genre != .literature
    }

    /// 열린 상태에서 그릴 프리뷰의 종류. 열렸어도 보여 줄 것이 없으면 `.sealed`(봉투) 입니다.
    static func openedPreviewKind(
        isOpened: Bool,
        genre: Genre,
        hasPreviewImage: Bool,
        excerpt: String
    ) -> WidgetOpenedPreviewKind {
        guard isOpened else { return .sealed }
        if genre == .literature {
            return excerpt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? .sealed : .literature
        }
        return hasPreviewImage ? .artwork : .sealed
    }

    // MARK: - App Group 위치

    /// 프리뷰 폴더 — 기본은 App Group 컨테이너의 `Library/Caches/dailyart/widget_previews`(백업 제외).
    /// 테스트는 `baseDirectory` 로 임시 폴더를 넘겨 App Group 을 건드리지 않습니다.
    static func previewsDirectoryURL(baseDirectory: URL? = nil) -> URL? {
        let directory: URL?
        if let baseDirectory {
            directory = baseDirectory.appendingPathComponent(directoryName, isDirectory: true)
        } else if let cache = ArtworkStore.cacheDirectoryURL() {
            directory = cache.appendingPathComponent(directoryName, isDirectory: true)
        } else {
            directory = nil
        }
        guard let directory else { return nil }
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        } catch {
            return nil
        }
        var mutable = directory
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? mutable.setResourceValues(values)
        return directory
    }

    /// `{day}.jpg` 주소. 날짜 키 형식이 아니면 nil(경로 조작 방지).
    static func previewURL(for day: String, baseDirectory: URL? = nil) -> URL? {
        guard KST.isValidDayKey(day) else { return nil }
        guard let directory = previewsDirectoryURL(baseDirectory: baseDirectory) else { return nil }
        return directory.appendingPathComponent("\(day).\(fileExtension)", isDirectory: false)
    }

    // MARK: - 읽기 (위젯)

    /// 그 날짜의 프리뷰가 있고 크기 상한 안인지. 위젯·앱 모두 이 함수로 '이미 캐시됨'을 판단합니다.
    static func hasPreview(for day: String, baseDirectory: URL? = nil) -> Bool {
        guard let url = previewURL(for: day, baseDirectory: baseDirectory) else { return false }
        return isUsableFile(at: url)
    }

    /// 저장된 프리뷰를 읽습니다. 위젯 메모리 상한을 지키려고 ImageIO 로 긴 변 900 px 썸네일로 디코드합니다.
    static func loadPreview(for day: String, baseDirectory: URL? = nil) -> UIImage? {
        guard let url = previewURL(for: day, baseDirectory: baseDirectory),
              isUsableFile(at: url),
              let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { return nil }
        return downsampled(data)
    }

    /// JPEG 데이터를 긴 변 `maxPixelSize` 이하 썸네일로 줄여 디코드합니다(원본 전체 디코드 회피).
    static func downsampled(_ data: Data, maxPixelSize: Int = Int(maxLongSide)) -> UIImage? {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        guard let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }
        return UIImage(cgImage: thumbnail)
    }

    private static func isUsableFile(at url: URL) -> Bool {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = (attributes[.size] as? NSNumber)?.intValue,
              size > 0,
              size <= maxPreviewBytes else { return false }
        return true
    }

    // MARK: - 저장 (앱)

    /// 이미지를 줄여 JPEG 로 저장하고, 다른 날짜의 프리뷰는 지웁니다. 저장했으면 true.
    @discardableResult
    static func savePreview(_ image: UIImage, for day: String, baseDirectory: URL? = nil) -> Bool {
        guard let url = previewURL(for: day, baseDirectory: baseDirectory),
              let data = WidgetPreviewEncoder.jpegData(from: image) else { return false }
        do {
            try data.write(
                to: url,
                options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
            )
        } catch {
            return false
        }
        prunePreviews(keeping: day, in: url.deletingLastPathComponent())
        return true
    }

    /// `day` 하나만 남기고 같은 폴더의 다른 프리뷰(`.jpg`)를 지웁니다. 지운 파일 수를 돌려줍니다.
    @discardableResult
    static func prunePreviews(keeping day: String, in directory: URL) -> Int {
        let keepName = "\(day).\(fileExtension)"
        guard let entries = try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) else { return 0 }
        var removed = 0
        for entry in entries
        where entry.pathExtension.lowercased() == fileExtension && entry.lastPathComponent != keepName {
            if (try? FileManager.default.removeItem(at: entry)) != nil {
                removed += 1
            }
        }
        return removed
    }
}

// MARK: - 프리뷰 JPEG 인코더

/// 프리뷰 JPEG 인코더 — 긴 변 900 px 이하로 줄이고, 품질을 낮춰 가며 300 KB 안에 맞춥니다.
enum WidgetPreviewEncoder {
    /// 비율을 지키며 긴 변을 `maxLongSide` 이하로 줄인 목표 크기(px). 이미 작으면 그대로 둡니다(확대하지 않음).
    static func targetSize(for size: CGSize, maxLongSide: CGFloat = WidgetPreviewStore.maxLongSide) -> CGSize {
        let longest = max(size.width, size.height)
        guard longest > maxLongSide, longest > 0, maxLongSide > 0 else { return size }
        let scale = maxLongSide / longest
        return CGSize(
            width: max(1, (size.width * scale).rounded()),
            height: max(1, (size.height * scale).rounded())
        )
    }

    /// UIImage 의 픽셀 크기 — `size`(포인트)와 `scale` 을 곱하지 않고 `cgImage` 의 실제 픽셀을 씁니다.
    static func pixelSize(of image: UIImage) -> CGSize {
        if let cgImage = image.cgImage {
            return CGSize(width: cgImage.width, height: cgImage.height)
        }
        return CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
    }

    /// 긴 변을 줄여 그린 이미지. 이미 상한 안이면 원본 그대로.
    static func resizedImage(from image: UIImage, maxLongSide: CGFloat = WidgetPreviewStore.maxLongSide) -> UIImage {
        let pixels = pixelSize(of: image)
        let target = targetSize(for: pixels, maxLongSide: maxLongSide)
        guard target != pixels else { return image }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: target, format: format)
        return renderer.image { context in
            // JPEG 는 알파가 없으므로 흰 바탕 위에 그립니다(투명 영역이 검게 나오지 않게).
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: target))
            image.draw(in: CGRect(origin: .zero, size: target))
        }
    }

    /// 긴 변을 줄인 JPEG 데이터. 기본 품질 0.82 → `maxBytes` 를 넘으면 0.72·0.62·0.5 순으로 다시 시도합니다.
    static func jpegData(
        from image: UIImage,
        maxLongSide: CGFloat = WidgetPreviewStore.maxLongSide,
        quality: CGFloat = WidgetPreviewStore.jpegQuality,
        maxBytes: Int = WidgetPreviewStore.maxPreviewBytes
    ) -> Data? {
        let resized = resizedImage(from: image, maxLongSide: maxLongSide)
        if let first = resized.jpegData(compressionQuality: quality), first.count <= maxBytes {
            return first
        }
        for fallback in WidgetPreviewStore.fallbackQualities {
            if let data = resized.jpegData(compressionQuality: fallback), data.count <= maxBytes {
                return data
            }
        }
        return nil
    }
}
