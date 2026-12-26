//
//  WidgetAccessibilityTests.swift
//  DailyMasterpieceTests — 위젯 VoiceOver 라벨 (2026-12-18 데일리 디벨롭 제안 2)
//
//  1안 위젯은 글자까지 Canvas 로 그려 접근성 요소가 없습니다. 화면에 붙는 라벨은
//  `Shared/WidgetAccessibility.swift` 의 순수 함수가 만들고, 봉투 톤(제목·작가 없이
//  도착 안내 + 번호·날짜)을 지킵니다. 실제 낭독·색조 모드 렌더링은 실기 확인 항목입니다.
//

import XCTest

@testable import DailyMasterpiece

final class WidgetAccessibilityTests: XCTestCase {
    func testPaintingLabelReadsArrivalNumberAndDate() {
        let label = WidgetAccessibility.label(
            genre: .painting,
            number: 7,
            dayKey: "2026-12-18",
            pending: false
        )

        XCTAssertEqual(label, "하루 한 점. 오늘의 그림 한 점이 도착했어요. NO. 07 · 12월 18일.")
    }

    func testLiteratureLabelUsesTheCommonWrittenPieceSentence() {
        // 12/21 제안 2 — 첫 산문 「동백꽃」부터 '시 한 편'이 아닌 문학 공통 '글 한 편'으로 통일.
        let label = WidgetAccessibility.label(
            genre: .literature,
            number: 16,
            dayKey: "2026-12-18",
            pending: false
        )

        XCTAssertEqual(label, "하루 한 점. 오늘의 글 한 편이 도착했어요. NO. 16 · 12월 18일.")
        XCTAssertFalse(label.contains("시 한 편"), "산문을 시라고 단정하면 안 됩니다: \(label)")
    }

    func testPendingLabelPreparesWithoutAnArtworkNumber() {
        let label = WidgetAccessibility.label(
            genre: .painting,
            number: 0,
            dayKey: "2027-01-01",
            pending: true
        )

        XCTAssertEqual(label, "하루 한 점. 오늘의 작품을 준비 중이에요. 1월 1일.")
        XCTAssertFalse(label.contains("NO."), "준비 중에는 작품 번호가 없습니다:\n\(label)")
    }

    func testEveryGenreAnnouncesItsOwnArrival() {
        var sentences: Set<String> = []
        for genre in Genre.allCases {
            let label = WidgetAccessibility.label(
                genre: genre,
                number: 3,
                dayKey: "2026-12-18",
                pending: false
            )

            XCTAssertTrue(label.hasPrefix("하루 한 점. "), "위젯 이름으로 시작하지 않습니다: \(label)")
            XCTAssertTrue(label.hasSuffix("NO. 03 · 12월 18일."), "번호·날짜가 끝에 없습니다: \(label)")
            XCTAssertTrue(
                label.contains(WidgetAccessibility.arrivalSentence(for: genre)),
                "장르 도착 문구가 빠졌습니다: \(label)"
            )
            sentences.insert(WidgetAccessibility.arrivalSentence(for: genre))
        }

        XCTAssertEqual(sentences.count, Genre.allCases.count, "장르마다 도착 문구가 달라야 합니다")
    }

    func testHintExplainsWhatATapDoes() {
        XCTAssertEqual(WidgetAccessibility.hint, "탭하면 오늘의 작품을 엽니다")
    }

    func testUnknownDayKeyDropsTheDateInsteadOfGuessing() {
        let label = WidgetAccessibility.label(
            genre: .photo,
            number: 4,
            dayKey: "not-a-day",
            pending: false
        )

        XCTAssertEqual(label, "하루 한 점. 오늘의 사진 한 장이 도착했어요.")
    }

    // MARK: - 열린 상태 (2026-12-26)

    func testOpenedLabelReadsTheTitleAndGenreInsteadOfTheEnvelopeSentence() {
        let painting = WidgetAccessibility.openedLabel(title: "별이 빛나는 밤", genre: .painting)
        XCTAssertEqual(painting, "하루 한 점. 회화 「별이 빛나는 밤」.")
        XCTAssertFalse(
            painting.contains(WidgetAccessibility.arrivalSentence(for: .painting)),
            "열린 상태에서는 도착 안내 대신 작품을 읽습니다: \(painting)"
        )

        let literature = WidgetAccessibility.openedLabel(title: "동백꽃", genre: .literature)
        XCTAssertEqual(literature, "하루 한 점. 문학 「동백꽃」.")
    }

    func testOpenedLabelTrimsTheTitleAndFallsBackToArrivalWhenEmpty() {
        XCTAssertEqual(
            WidgetAccessibility.openedLabel(title: "  서시 \n", genre: .literature),
            "하루 한 점. 문학 「서시」."
        )
        XCTAssertEqual(
            WidgetAccessibility.openedLabel(title: "  ", genre: .photo),
            "하루 한 점. " + WidgetAccessibility.arrivalSentence(for: .photo)
        )
    }

    func testOpenedLabelCoversEveryGenre() {
        for genre in Genre.allCases {
            let label = WidgetAccessibility.openedLabel(title: "테스트", genre: genre)
            XCTAssertEqual(label, "하루 한 점. \(genre.koreanLabel) 「테스트」.")
        }
    }
}
