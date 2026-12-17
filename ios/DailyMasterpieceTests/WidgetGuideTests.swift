//
//  WidgetGuideTests.swift
//  DailyMasterpieceTests — 홈 화면 위젯 안내 규칙 (2026-12-17 데일리 디벨롭 제안 2)
//
//  첫 카드 뒤 위젯 안내는 ① 안내한 적이 없고 ② 위젯이 확인되지 않았을 때만 뜹니다.
//  `WidgetCenter.getCurrentConfigurations` 가 빈 배열을 돌려줘도 '설치 안 됨'이 아니라
//  '확인하지 못함'으로 다루고, 조회가 실패하면 아무것도 단정하지 않습니다.
//  (기기 상태·네트워크를 쓰지 않는 결정적 규칙만 검사합니다)
//

import XCTest

@testable import DailyMasterpiece

final class WidgetGuideTests: XCTestCase {
    // MARK: - 안내를 띄우는 경우

    func testOffersWhenNoWidgetWasFoundAndItWasNeverShown() {
        XCTAssertTrue(WidgetGuideDecision.shouldOffer(presence: .notFound, alreadyShown: false))
    }

    // MARK: - 조용히 넘어가는 경우

    func testStaysQuietWhenAWidgetIsAlreadyOnTheHomeScreen() {
        XCTAssertFalse(WidgetGuideDecision.shouldOffer(presence: .installed, alreadyShown: false))
    }

    func testStaysQuietWhenTheQueryFailed() {
        XCTAssertFalse(
            WidgetGuideDecision.shouldOffer(presence: .unknown, alreadyShown: false),
            "조회 실패는 '위젯이 없다'가 아닙니다 — 빈 결과와 구분해 아무것도 단정하지 않습니다"
        )
    }

    func testNeverRepeatsAfterItWasShownOnce() {
        for presence in [WidgetPresence.installed, .notFound, .unknown] {
            XCTAssertFalse(
                WidgetGuideDecision.shouldOffer(presence: presence, alreadyShown: true),
                "한 번 안내한 뒤에는 다시 띄우지 않습니다 (\(presence))"
            )
        }
    }

    // MARK: - 위젯 종류

    @MainActor
    func testWidgetKindMatchesTheWidgetExtension() {
        // 안내 판단은 구성 목록의 kind 로 위젯을 찾습니다. 위젯 타깃의 kind 와 어긋나면
        // 늘 '없음'으로 보여 안내가 잘못 뜹니다.
        XCTAssertEqual(WidgetGuide.widgetKind, "DailyMasterpieceWidget")
    }
}
