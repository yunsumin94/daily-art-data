//
//  ArtworkImageFailureTests.swift
//  DailyMasterpieceTests — 이미지 실패 복구 (2026-12-20 데일리 디벨롭 제안 1)
//
//  · 실패 이유는 '오프라인'과 '그 외' 두 갈래 — URLError 코드 매핑과 합산 규칙
//  · 실패 화면 문구는 이유에 따라 갈라지고, `다시 시도` 버튼 라벨은 하나
//  · `다시 시도` 는 `.task(id:)` 키(작품 주소 + 재시도 횟수)를 바꿔 다시 불러오게 함
//
//  네트워크·App Group 을 쓰지 않고 순수 함수만 검사합니다.
//

import Foundation
import XCTest

@testable import DailyMasterpiece

final class ArtworkImageFailureTests: XCTestCase {
    func testURLErrorMappingSplitsOfflineFromOther() {
        let offlineCodes: [URLError.Code] = [
            .notConnectedToInternet,
            .networkConnectionLost,
            .dataNotAllowed,
            .internationalRoamingOff,
        ]
        for code in offlineCodes {
            XCTAssertEqual(
                ImageLoadFailureReason.from(URLError(code)),
                .offline,
                "오프라인 오류가 .offline 으로 매핑되어야 합니다: \(code)"
            )
        }

        XCTAssertEqual(ImageLoadFailureReason.from(URLError(.timedOut)), .other)
        XCTAssertEqual(ImageLoadFailureReason.from(URLError(.badServerResponse)), .other)
        XCTAssertEqual(ImageLoadFailureReason.from(URLError(.cancelled)), .other, "리다이렉트 홉 가드 취소는 오프라인이 아닙니다")
        XCTAssertEqual(ImageLoadFailureReason.from(NSError(domain: "test", code: 1)), .other)
    }

    func testCombinedReasonPrefersOfflineWhenAnyCandidateWasOffline() {
        XCTAssertEqual(ImageLoadFailureReason.combined([.other, .offline]), .offline)
        XCTAssertEqual(ImageLoadFailureReason.combined([.offline]), .offline)
        XCTAssertEqual(ImageLoadFailureReason.combined([.other, .other]), .other)
        XCTAssertEqual(ImageLoadFailureReason.combined([]), .other, "후보가 하나도 없으면 '그 외' 안내")
    }

    func testFailureGuidanceSplitsOfflineFromOther() {
        let offline = ImageFailureCopy.guidance(for: .offline)
        let other = ImageFailureCopy.guidance(for: .other)

        XCTAssertTrue(offline.contains("인터넷에 연결"), offline)
        XCTAssertTrue(offline.contains("다시 시도"), offline)
        XCTAssertTrue(other.contains("다시 시도"), other)
        XCTAssertNotEqual(offline, other, "오프라인과 그 외 안내 문구가 달라야 합니다")
        XCTAssertTrue(offline.hasSuffix("이야기는 아래에서 이어집니다."), offline)
        XCTAssertTrue(other.hasSuffix("이야기는 아래에서 이어집니다."), other)
        XCTAssertEqual(ImageFailureCopy.title, "이미지를 불러오지 못했어요")
        XCTAssertEqual(ImageFailureCopy.retryButton, "다시 시도")
    }

    func testRetryChangesTheTaskKey() {
        let image = ArtworkImage(
            full: "https://upload.wikimedia.org/a.jpg",
            thumbnail: "https://upload.wikimedia.org/t.jpg",
            fallback: nil,
            credit: nil,
            dominantColor: nil,
            focalPoint: nil
        )

        let first = ArtworkImageView.loadTaskKey(image: image, retryCount: 0)
        let second = ArtworkImageView.loadTaskKey(image: image, retryCount: 1)

        XCTAssertEqual(first, ArtworkImageView.loadTaskKey(image: image, retryCount: 0))
        XCTAssertNotEqual(first, second, "재시도 횟수가 .task(id:) 키를 바꿔야 다시 불러옵니다")
        XCTAssertTrue(first.hasPrefix("https://upload.wikimedia.org/a.jpg"), first)
    }
}
