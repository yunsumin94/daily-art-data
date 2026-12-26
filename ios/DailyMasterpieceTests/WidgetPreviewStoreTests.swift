//
//  WidgetPreviewStoreTests.swift
//  DailyMasterpieceTests — 위젯 열린 상태·프리뷰 저장소 (2026-12-26)
//
//  오늘의 카드를 한 번 뽑으면(`drawnDay == dayKey`) 홈 화면 위젯이 봉투 대신 오늘 작품을
//  최소한으로 보여 줍니다. 여기서는 ① 열림 판정(뽑기 전 / 같은 날 / 다음 날 자정 KST 에 다시 닫힘),
//  ② App Group 프리뷰 저장소(임시 폴더로 격리 — 실제 App Group 은 건드리지 않음)의
//  저장·불러오기·축소·용량·정리, ③ 보여 줄 그림·발췌가 없을 때 봉투로 되돌아가는 규칙을 확인합니다.
//

import Foundation
import UIKit
import XCTest

@testable import DailyMasterpiece

// MARK: - 열림 판정 (순수 함수)

final class WidgetOpenedStateTests: XCTestCase {
    private let today = "2026-12-26"
    private var noon: Date { TestData.kstDate(today) }

    func testSealedBeforeTheCardIsDrawn() {
        XCTAssertFalse(
            WidgetPreviewStore.isOpened(drawnDay: nil, dayKey: today, pending: false, now: noon),
            "뽑은 기록이 없으면 봉투입니다"
        )
        XCTAssertFalse(
            WidgetPreviewStore.isOpened(drawnDay: "2026-12-25", dayKey: today, pending: false, now: noon),
            "어제 뽑은 기록으로 오늘 작품을 열지 않습니다"
        )
    }

    func testOpenedOnTheSameDayAfterDrawing() {
        XCTAssertTrue(
            WidgetPreviewStore.isOpened(drawnDay: today, dayKey: today, pending: false, now: noon)
        )
    }

    func testPendingStaysSealedEvenWithADrawnRecord() {
        XCTAssertFalse(
            WidgetPreviewStore.isOpened(drawnDay: today, dayKey: today, pending: true, now: noon),
            "준비 중인 날에는 뽑은 기록이 있어도 봉투입니다"
        )
    }

    func testNextDayResetsToSealedAtMidnightKST() throws {
        // 23:59 KST — 오늘은 아직 열려 있습니다.
        let lateNight = try XCTUnwrap(KST.date(from: today, hour: 23, minute: 59))
        XCTAssertTrue(
            WidgetPreviewStore.isOpened(drawnDay: today, dayKey: today, pending: false, now: lateNight)
        )

        // 다음 날 00:01 KST — 위젯 타임라인이 새 날짜로 넘어갑니다.
        let nextMidnight = KST.nextMidnight(after: lateNight)
        let tomorrowKey = KST.dayKey(from: nextMidnight)
        XCTAssertEqual(tomorrowKey, "2026-12-27")
        XCTAssertFalse(
            WidgetPreviewStore.isOpened(drawnDay: today, dayKey: tomorrowKey, pending: false, now: nextMidnight),
            "새 날짜의 작품은 아직 뽑지 않았으므로 봉투여야 합니다"
        )
        // 같은 어제 기록으로 오늘 자리를 다시 그려도(지연된 옛 엔트리) 이제는 닫혀 있습니다.
        XCTAssertFalse(
            WidgetPreviewStore.isOpened(drawnDay: today, dayKey: today, pending: false, now: nextMidnight)
        )
    }

    func testInvalidDayKeyNeverOpens() {
        XCTAssertFalse(
            WidgetPreviewStore.isOpened(drawnDay: "../escape", dayKey: "../escape", pending: false, now: noon)
        )
        XCTAssertFalse(
            WidgetPreviewStore.isOpened(drawnDay: "2026-02-30", dayKey: "2026-02-30", pending: false, now: noon)
        )
    }

    func testOnlyVisualGenresUseThePreviewImage() {
        XCTAssertTrue(WidgetPreviewStore.usesPreviewImage(for: .painting))
        XCTAssertTrue(WidgetPreviewStore.usesPreviewImage(for: .photo))
        XCTAssertTrue(WidgetPreviewStore.usesPreviewImage(for: .sculpture))
        XCTAssertFalse(WidgetPreviewStore.usesPreviewImage(for: .literature), "문학은 발췌 글로 보여 줍니다")
    }

    func testOpenedPreviewKindFallsBackToTheSealedEnvelopeWhenNothingToShow() {
        // 봉투(안 열림) — 그림·발췌가 있어도 봉투
        XCTAssertEqual(
            WidgetPreviewStore.openedPreviewKind(isOpened: false, genre: .painting, hasPreviewImage: true, excerpt: ""),
            .sealed
        )
        // 시각 장르 — 프리뷰 이미지가 있을 때만 꽉 찬 작품
        XCTAssertEqual(
            WidgetPreviewStore.openedPreviewKind(isOpened: true, genre: .painting, hasPreviewImage: true, excerpt: ""),
            .artwork
        )
        XCTAssertEqual(
            WidgetPreviewStore.openedPreviewKind(isOpened: true, genre: .photo, hasPreviewImage: false, excerpt: ""),
            .sealed,
            "이미지가 아직 캐시되지 않았으면 빈 화면 대신 봉투로 되돌아갑니다"
        )
        // 문학 — 발췌가 있을 때만 코튼지 발췌, 비면 봉투
        XCTAssertEqual(
            WidgetPreviewStore.openedPreviewKind(
                isOpened: true,
                genre: .literature,
                hasPreviewImage: false,
                excerpt: "죽는 날까지 하늘을 우러러"
            ),
            .literature
        )
        XCTAssertEqual(
            WidgetPreviewStore.openedPreviewKind(isOpened: true, genre: .literature, hasPreviewImage: false, excerpt: "  \n "),
            .sealed,
            "발췌가 비면 봉투로 되돌아갑니다"
        )
    }
}

// MARK: - 프리뷰 저장소 (임시 폴더)

final class WidgetPreviewStoreTests: XCTestCase {
    private var base: URL!

    override func setUpWithError() throws {
        base = FileManager.default.temporaryDirectory
            .appendingPathComponent("widget-preview-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let base {
            try? FileManager.default.removeItem(at: base)
        }
    }

    func testSavedPreviewIsADownscaledJPEGUnderTheByteCap() throws {
        let image = makeImage(width: 2000, height: 1200)
        XCTAssertTrue(WidgetPreviewStore.savePreview(image, for: "2026-12-26", baseDirectory: base))

        let url = try XCTUnwrap(WidgetPreviewStore.previewURL(for: "2026-12-26", baseDirectory: base))
        XCTAssertEqual(url.lastPathComponent, "2026-12-26.jpg")
        XCTAssertEqual(url.deletingLastPathComponent().lastPathComponent, "widget_previews")

        let data = try Data(contentsOf: url)
        XCTAssertGreaterThan(data.count, 0)
        XCTAssertLessThanOrEqual(data.count, WidgetPreviewStore.maxPreviewBytes, "위젯 프리뷰는 300 KB 상한 안이어야 합니다")
        XCTAssertEqual(Array(data.prefix(3)), [0xFF, 0xD8, 0xFF], "JPEG 파일이어야 합니다")

        let loaded = try XCTUnwrap(WidgetPreviewStore.loadPreview(for: "2026-12-26", baseDirectory: base))
        let size = WidgetPreviewEncoder.pixelSize(of: loaded)
        XCTAssertEqual(size.width, 900, accuracy: 1)
        XCTAssertEqual(size.height, 540, accuracy: 1)
        XCTAssertLessThanOrEqual(max(size.width, size.height), WidgetPreviewStore.maxLongSide)
    }

    func testTargetSizeKeepsAspectRatioAndNeverUpscales() {
        XCTAssertEqual(WidgetPreviewEncoder.targetSize(for: CGSize(width: 2000, height: 1200)), CGSize(width: 900, height: 540))
        XCTAssertEqual(WidgetPreviewEncoder.targetSize(for: CGSize(width: 1200, height: 2000)), CGSize(width: 540, height: 900))
        XCTAssertEqual(WidgetPreviewEncoder.targetSize(for: CGSize(width: 500, height: 500)), CGSize(width: 500, height: 500))
        XCTAssertEqual(WidgetPreviewEncoder.targetSize(for: CGSize(width: 900, height: 400)), CGSize(width: 900, height: 400))
    }

    func testSmallImageStaysSmallInsteadOfBeingUpscaled() throws {
        let image = makeImage(width: 320, height: 200)
        let resized = WidgetPreviewEncoder.resizedImage(from: image, maxLongSide: 900)
        XCTAssertEqual(WidgetPreviewEncoder.pixelSize(of: resized), CGSize(width: 320, height: 200))

        XCTAssertTrue(WidgetPreviewStore.savePreview(image, for: "2026-12-26", baseDirectory: base))
        let loaded = try XCTUnwrap(WidgetPreviewStore.loadPreview(for: "2026-12-26", baseDirectory: base))
        let size = WidgetPreviewEncoder.pixelSize(of: loaded)
        XCTAssertEqual(size.width, 320, accuracy: 1)
        XCTAssertEqual(size.height, 200, accuracy: 1)
    }

    func testSavingTheSameDayAgainOverwritesWithTheNewImage() throws {
        XCTAssertTrue(WidgetPreviewStore.savePreview(makeImage(width: 400, height: 300), for: "2026-12-26", baseDirectory: base))
        XCTAssertTrue(WidgetPreviewStore.savePreview(makeImage(width: 1200, height: 800), for: "2026-12-26", baseDirectory: base))

        let loaded = try XCTUnwrap(WidgetPreviewStore.loadPreview(for: "2026-12-26", baseDirectory: base))
        let size = WidgetPreviewEncoder.pixelSize(of: loaded)
        XCTAssertEqual(size.width, 900, accuracy: 1)
        XCTAssertEqual(size.height, 600, accuracy: 1)

        let directory = try XCTUnwrap(WidgetPreviewStore.previewsDirectoryURL(baseDirectory: base))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: directory.path), ["2026-12-26.jpg"])
    }

    func testSavingAnotherDayKeepsOnlyTheNewestPreview() throws {
        XCTAssertTrue(WidgetPreviewStore.savePreview(makeImage(width: 800, height: 600), for: "2026-12-26", baseDirectory: base))
        XCTAssertTrue(WidgetPreviewStore.hasPreview(for: "2026-12-26", baseDirectory: base))

        XCTAssertTrue(WidgetPreviewStore.savePreview(makeImage(width: 800, height: 600), for: "2026-12-27", baseDirectory: base))
        XCTAssertFalse(WidgetPreviewStore.hasPreview(for: "2026-12-26", baseDirectory: base), "지난 날짜 프리뷰는 지워야 합니다")
        XCTAssertTrue(WidgetPreviewStore.hasPreview(for: "2026-12-27", baseDirectory: base))
        XCTAssertNil(WidgetPreviewStore.loadPreview(for: "2026-12-26", baseDirectory: base))

        let directory = try XCTUnwrap(WidgetPreviewStore.previewsDirectoryURL(baseDirectory: base))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: directory.path), ["2026-12-27.jpg"])
    }

    func testPruneRemovesOtherPreviewsOnlyAndReportsTheCount() throws {
        let directory = try XCTUnwrap(WidgetPreviewStore.previewsDirectoryURL(baseDirectory: base))
        try Data([1]).write(to: directory.appendingPathComponent("2026-12-24.jpg"))
        try Data([1]).write(to: directory.appendingPathComponent("2026-12-25.jpg"))
        try Data([1]).write(to: directory.appendingPathComponent("notes.txt"))

        XCTAssertEqual(WidgetPreviewStore.prunePreviews(keeping: "2026-12-26", in: directory), 2)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: directory.path), ["notes.txt"])
    }

    func testInvalidDayKeyIsRejectedInsteadOfBecomingAPath() {
        XCTAssertNil(WidgetPreviewStore.previewURL(for: "../escape", baseDirectory: base))
        XCTAssertNil(WidgetPreviewStore.previewURL(for: "2026-02-30", baseDirectory: base))
        XCTAssertFalse(WidgetPreviewStore.savePreview(makeImage(width: 100, height: 100), for: "../escape", baseDirectory: base))
        XCTAssertFalse(WidgetPreviewStore.hasPreview(for: "not-a-day", baseDirectory: base))
        XCTAssertNil(WidgetPreviewStore.loadPreview(for: "not-a-day", baseDirectory: base))
    }

    func testMissingPreviewLoadsAsNilInsteadOfABrokenImage() {
        XCTAssertFalse(WidgetPreviewStore.hasPreview(for: "2026-12-26", baseDirectory: base))
        XCTAssertNil(WidgetPreviewStore.loadPreview(for: "2026-12-26", baseDirectory: base))
    }

    func testOversizedOrUndecodableFilesFallBackToNil() throws {
        let url = try XCTUnwrap(WidgetPreviewStore.previewURL(for: "2026-12-26", baseDirectory: base))
        try Data(repeating: 0xAB, count: WidgetPreviewStore.maxPreviewBytes + 1).write(to: url)
        XCTAssertFalse(WidgetPreviewStore.hasPreview(for: "2026-12-26", baseDirectory: base), "상한을 넘는 파일은 쓰지 않습니다")
        XCTAssertNil(WidgetPreviewStore.loadPreview(for: "2026-12-26", baseDirectory: base))

        try Data([0xFF, 0xD8, 0xFF, 0x00]).write(to: url)
        XCTAssertNil(WidgetPreviewStore.loadPreview(for: "2026-12-26", baseDirectory: base), "디코드할 수 없으면 봉투로 되돌아갑니다")
    }

    // MARK: 도우미

    /// 픽셀 크기를 정확히 아는 테스트용 이미지 (JPEG 압축이 잘 버티는 단순한 도형).
    private func makeImage(width: CGFloat, height: CGFloat) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format)
        return renderer.image { context in
            UIColor(red: 0.30, green: 0.42, blue: 0.55, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
            UIColor(red: 0.86, green: 0.80, blue: 0.70, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: 0, width: width / 2, height: height / 2))
            UIColor(red: 0.45, green: 0.19, blue: 0.23, alpha: 1).setFill()
            context.fill(CGRect(x: width / 4, y: height / 2, width: width / 3, height: height / 3))
        }
    }
}
