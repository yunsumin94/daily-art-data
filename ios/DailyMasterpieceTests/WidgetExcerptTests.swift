//
//  WidgetExcerptTests.swift
//  DailyMasterpieceTests — 위젯 문학 발췌 추출 (2026-12-26)
//
//  오늘의 카드를 뽑은 뒤 위젯이 문학 작품을 '미니멀'로 보여 줄 때 쓰는 `text_excerpt` 앞 1~2줄.
//   · 빈 줄은 건너뛰고 앞뒤 공백만 정리합니다 (자연스러운 줄바꿈 유지)
//   · 한 줄이 길면 120자에서 끊고 … 를 붙입니다 — 위젯은 이 위에 lineLimit + truncationMode(.tail) 로
//     남는 부분을 깔끔하게 말줄임합니다(글자를 억지로 줄이지 않음)
//   · 번들 데이터의 모든 문학 항목이 위젯에 올릴 수 있는 짧은 발췌를 만드는지 함께 확인합니다
//

import Foundation
import XCTest

@testable import DailyMasterpiece

final class WidgetExcerptTests: XCTestCase {
    func testEmptyOrMissingExcerptHasNoLines() {
        XCTAssertEqual(WidgetExcerpt.lines(from: nil), [])
        XCTAssertEqual(WidgetExcerpt.lines(from: ""), [])
        XCTAssertEqual(WidgetExcerpt.lines(from: "  \n\n \t \n"), [])
        XCTAssertEqual(WidgetExcerpt.snippet(from: nil), "")
        XCTAssertEqual(WidgetExcerpt.snippet(from: "   "), "")
    }

    func testTakesOnlyTheFirstTwoNonEmptyLinesAndKeepsLineBreaks() {
        let raw = "\n  죽는 날까지 하늘을 우러러\n\n  한 점 부끄럼이 없기를,\n잎새에 이는 바람에도\n나는 괴로워했다.\n"

        XCTAssertEqual(
            WidgetExcerpt.lines(from: raw),
            ["죽는 날까지 하늘을 우러러", "한 점 부끄럼이 없기를,"]
        )
        XCTAssertEqual(
            WidgetExcerpt.snippet(from: raw),
            "죽는 날까지 하늘을 우러러\n한 점 부끄럼이 없기를,"
        )
    }

    func testShortSingleLineStaysWhole() {
        XCTAssertEqual(WidgetExcerpt.lines(from: "나 보기가 역겨워"), ["나 보기가 역겨워"])
        XCTAssertEqual(WidgetExcerpt.snippet(from: "  나 보기가 역겨워  "), "나 보기가 역겨워")
    }

    func testProseParagraphIsClippedWithAnEllipsisSoTheWidgetNeverDumpsRawText() {
        let prose = String(repeating: "오늘도 또 우리 수탉이 막 쫓기었다. ", count: 20)
        let lines = WidgetExcerpt.lines(from: prose)

        XCTAssertEqual(lines.count, 1)
        let line = lines[0]
        XCTAssertTrue(line.hasSuffix("…"), "긴 줄은 … 로 끊어야 합니다")
        XCTAssertLessThanOrEqual(line.count, WidgetExcerpt.maxCharactersPerLine + 1)
        XCTAssertGreaterThan(line.count, WidgetExcerpt.maxCharactersPerLine - 5)
        XCTAssertLessThan(line.count, prose.count)
    }

    func testSnippetOfEveryLiteratureEntryInTheBundledDatasetIsShortAndTruncationFriendly() throws {
        let data = try TestBundles.appDatasetData()
        let dataset = try XCTUnwrap(ArtworkStore.decode(data))
        let literature = dataset.artworks.filter(\.isLiterature)

        XCTAssertFalse(literature.isEmpty, "번들 데이터에 문학 작품이 있어야 합니다")
        for entry in literature {
            let snippet = WidgetExcerpt.snippet(from: entry.extras?.textExcerpt)
            XCTAssertFalse(snippet.isEmpty, "\(entry.title) 발췌가 비었습니다")
            let lines = snippet.components(separatedBy: "\n")
            XCTAssertLessThanOrEqual(lines.count, WidgetExcerpt.maxLines, entry.title)
            XCTAssertTrue(
                lines.allSatisfy { !$0.isEmpty && $0.count <= WidgetExcerpt.maxCharactersPerLine + 1 },
                "\(entry.title) 발췌 줄이 길거나 비었습니다"
            )
        }
    }
}
