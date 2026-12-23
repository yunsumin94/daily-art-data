//
//  FooterCopyTests.swift
//  DailyMasterpieceTests — 마지막 날 푸터 문구 (2026-12-23 데일리 디벨롭 제안 2)
//
//  마지막 날 푸터는 시즌 번호를 문구에 박지 않습니다.
//  시즌 2 30점을 이어 붙이면 1/31 은 데이터의 마지막 항목(`index == total - 1`)이라
//  "시즌 1의 마지막 작품이에요"가 오기되기 때문입니다.
//

import XCTest

@testable import DailyMasterpiece

final class FooterCopyTests: XCTestCase {
    func testLastDayFooterIsSeasonNeutral() {
        XCTAssertEqual(
            FooterCopy.lastDay,
            "이번 시즌의 마지막 작품이에요 · 지난 전시실에서 다시 만나요"
        )
        XCTAssertFalse(
            FooterCopy.lastDay.contains("시즌 1"),
            "마지막 날 푸터에 시즌 번호가 박히면 시즌 2 를 이어 붙인 뒤 1/31 에 오기됩니다: \(FooterCopy.lastDay)"
        )
    }
}
