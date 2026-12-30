//
//  ArtworkShareTextTests.swift
//  DailyMasterpieceTests — 공유 문구 (2026-12-18 데일리 디벨롭 제안 1)
//
//  문학 지면의 `ShareLink` 가 내보내는 글을 순수 함수(`ArtworkShareText`)로 고정합니다.
//    · 제목 · 작가 · 연도 · `NO. X — Y` · 원문 · (있을 때) 한국어 옮김 · 출처/번역자 표기
//    · 감상·해설 성격의 `text_note` 는 기본 공유문에서 빠집니다 (12/18 GPT 합의)
//    · 회화·사진·조각은 감상문 본문 없이 메타 요약만
//
//  네트워크·App Group 을 쓰지 않고, 픽스처는 실제 데이터와 같은 키 이름의 JSON 입니다.
//

import Foundation
import XCTest

@testable import DailyMasterpiece

final class ArtworkShareTextTests: XCTestCase {
    // MARK: - 픽스처

    /// `extras` 만 JSON 으로 만들어 옵셔널 키 조합을 실제 데이터와 같게 씁니다.
    private func extras(_ json: String) throws -> Extras {
        try JSONDecoder().decode(Extras.self, from: Data(json.utf8))
    }

    private func literature(
        title: String = "호랑이",
        creator: String = "윌리엄 블레이크 (William Blake)",
        dateDisplay: String = "1794년 <경험의 노래> 수록",
        extrasJSON: String
    ) throws -> ArtworkEntry {
        ArtworkEntry(
            schedule: Schedule(day: "2026-12-18", timezone: "Asia/Seoul"),
            artworkID: "test-literature",
            genre: .literature,
            title: title,
            creator: creator,
            dateStart: 1794,
            dateEnd: nil,
            dateDisplay: dateDisplay,
            media: "시 (채색 인쇄 판화, 1826년 판본 수록)",
            source: ArtworkSource(
                provider: "영어 위키문헌 (Wikisource)",
                license: "Public Domain (저자 사후 70년 경과, 1897년 만료) / 한국어 번역: 피클",
                rightsURL: nil,
                objectURL: nil,
                verifiedAt: nil,
                imageLicense: nil,
                imageRightsURL: nil,
                apiRecord: nil,
                verification: nil
            ),
            image: nil,
            story: Story(
                teaserHint: nil,
                headline: "머리글",
                facts: nil,
                body: "감상 본문은 공유문에 넣지 않습니다.",
                author: nil,
                reviewed: nil,
                references: nil
            ),
            extras: try extras(extrasJSON)
        )
    }

    /// 네 키를 모두 가진 시 (오늘의 「호랑이」와 같은 모양)
    private var translatedExtrasJSON: String {
        """
        {
          "original_title": "The Tyger",
          "text_excerpt": "Tyger Tyger, burning bright,\\nIn the forests of the night;",
          "text_note": "1794년 <경험의 노래> 원문 표기를 따랐다.",
          "translation_excerpt": "호랑이여 호랑이여, 밤의 숲에서 빛나네.",
          "translator": "피클 (자체 번역)"
        }
        """
    }

    private func painting() -> ArtworkEntry {
        ArtworkEntry(
            schedule: Schedule(day: "2026-12-03", timezone: "Asia/Seoul"),
            artworkID: "test-painting",
            genre: .painting,
            title: "밀밭과 사이프러스",
            creator: "빈센트 반 고흐 (Vincent van Gogh)",
            dateStart: 1889,
            dateEnd: nil,
            dateDisplay: "1889",
            media: "캔버스에 유채 (Oil on canvas)",
            source: ArtworkSource(
                provider: "The Metropolitan Museum of Art",
                license: "CC0 1.0 (Public Domain)",
                rightsURL: nil,
                objectURL: nil,
                verifiedAt: nil,
                imageLicense: nil,
                imageRightsURL: nil,
                apiRecord: nil,
                verification: nil
            ),
            image: nil,
            story: Story(
                teaserHint: nil,
                headline: nil,
                facts: nil,
                body: "감상 본문은 공유문에 넣지 않습니다.",
                author: nil,
                reviewed: nil,
                references: nil
            ),
            extras: nil
        )
    }

    // MARK: - 문학

    func testLiteratureShareKeepsTitleCreatorYearAndNumber() throws {
        let text = ArtworkShareText.text(for: try literature(extrasJSON: translatedExtrasJSON), number: 16, total: 30)

        XCTAssertTrue(text.contains("호랑이"), "제목이 빠졌습니다:\n\(text)")
        XCTAssertTrue(
            text.contains("윌리엄 블레이크 (William Blake) · 1794년 <경험의 노래> 수록"),
            "작가·연도 줄이 빠졌습니다:\n\(text)"
        )
        XCTAssertTrue(text.contains("NO. 16 — 30"), "작품 번호 줄이 빠졌습니다:\n\(text)")
    }

    func testLiteratureShareCarriesOriginalAndKoreanTranslation() throws {
        let text = ArtworkShareText.text(for: try literature(extrasJSON: translatedExtrasJSON), number: 16, total: 30)

        XCTAssertTrue(text.contains("원문 · The Tyger"), "원문 제목 표기가 빠졌습니다:\n\(text)")
        XCTAssertTrue(text.contains("Tyger Tyger, burning bright,"), "원문 본문이 빠졌습니다:\n\(text)")
        XCTAssertTrue(text.contains("한국어 옮김"), "옮김 표제가 빠졌습니다:\n\(text)")
        XCTAssertTrue(text.contains("호랑이여 호랑이여, 밤의 숲에서 빛나네."), "옮김 본문이 빠졌습니다:\n\(text)")
        XCTAssertTrue(text.contains("피클 (자체 번역)"), "번역자 표기가 빠졌습니다:\n\(text)")
    }

    func testLiteratureShareLeavesOutTheCuratorNote() throws {
        let text = ArtworkShareText.text(for: try literature(extrasJSON: translatedExtrasJSON), number: 16, total: 30)

        XCTAssertFalse(
            text.contains("원문 표기를 따랐다"),
            "`text_note` 는 감상·해설이라 기본 공유문에서 빠져야 합니다:\n\(text)"
        )
        XCTAssertFalse(text.contains("감상 본문은 공유문에 넣지 않습니다."), "스토리 본문이 섞였습니다:\n\(text)")
    }

    func testLiteratureShareWithoutTranslationHidesTheTranslationSection() throws {
        // 서시·진달래꽃·동백꽃처럼 번역이 없는 한국시
        let koreanOnly = """
        {
          "original_title": "진달래꽃 (초판 표기 진달내ᄭᅩᆺ)",
          "text_excerpt": "나 보기가 역겨워\\n가실 때에는",
          "text_note": "1925년 시집 수록본의 표기를 정리했다.",
          "translator": null,
          "translation_excerpt": null
        }
        """
        let text = ArtworkShareText.text(for: try literature(extrasJSON: koreanOnly), number: 11, total: 30)

        XCTAssertFalse(text.contains("한국어 옮김"), "번역이 없는데 옮김 표제가 들어갔습니다:\n\(text)")
        XCTAssertTrue(text.contains("원문 · 진달래꽃"), "원문 제목 표기가 빠졌습니다:\n\(text)")
        XCTAssertTrue(text.contains("나 보기가 역겨워"), "원문 본문이 빠졌습니다:\n\(text)")
        XCTAssertTrue(text.contains("NO. 11 — 30"), "작품 번호 줄이 빠졌습니다:\n\(text)")
    }

    // MARK: - 발췌 표기 (2026-12-21 데일리 디벨롭 제안 1)

    func testLiteratureShareUsesExcerptLabelWhenPresent() throws {
        let excerpted = """
        {
          "original_title": "동백꽃",
          "excerpt_label": "동백꽃 발췌",
          "text_excerpt": "점순네 수탉(은 대강이가 크고 똑 오소리같이 실팍하게 생긴 놈)이 덩저리 작은 우리 수탉을 함부로 해내는 것이다.…",
          "text_note": "앞 두 문단 발췌다."
        }
        """
        let entry = try literature(title: "동백꽃", extrasJSON: excerpted)
        let text = ArtworkShareText.text(for: entry, number: 19, total: 30)

        XCTAssertTrue(text.contains("동백꽃 발췌\n"), "발췌 제목이 공유문에 없습니다:\n\(text)")
        XCTAssertFalse(text.contains("원문 · 동백꽃"), "발췌본인데 전문처럼 보이는 제목이 붙었습니다:\n\(text)")
        XCTAssertTrue(
            text.contains("(은 대강이가 크고 똑 오소리같이 실팍하게 생긴 놈)"),
            "복원한 괄호가 공유문에 없습니다:\n\(text)"
        )
        XCTAssertFalse(text.contains("앞 두 문단 발췌다."), "text_note 는 공유문에서 빠집니다:\n\(text)")
    }

    func testLiteratureHeadingFallsBackToNeutralBodyWithoutTitles() throws {
        let bare = """
        { "text_excerpt": "제목도 원제도 없는 본문 한 조각." }
        """
        let entry = try literature(extrasJSON: bare)

        XCTAssertEqual(entry.excerptHeading, "본문", "원제도 발췌 라벨도 없으면 중립 '본문' — 예전 '시 전문' 같은 단정 금지")
        let text = ArtworkShareText.text(for: entry, number: 1, total: 30)
        XCTAssertTrue(text.contains("본문\n제목도 원제도 없는 본문 한 조각."), text)
    }

    func testBundledDongbaekkkotIsLabeledAsExcerptAndRestored() throws {
        // 12/21 오늘의 작품 — 「동백꽃」은 앞 두 문단 발췌 (전문 7,110자 중 3.6%).
        let bundled = try XCTUnwrap(ArtworkStore.bundledDataset())
        let index = try XCTUnwrap(bundled.artworks.firstIndex { $0.artworkID == "wikisource-dongbaekkkot" })
        let entry = bundled.artworks[index]

        XCTAssertEqual(entry.excerptHeading, "동백꽃 발췌")
        XCTAssertEqual(entry.extras?.originalTitle, "동백꽃", "카탈로그의 '원제' 행은 그대로 둡니다")
        let excerpt = try XCTUnwrap(entry.extras?.textExcerpt)
        XCTAssertTrue(excerpt.contains("(은 대강이가 크고 똑 오소리같이 실팍하게 생긴 놈)"), excerpt)
        XCTAssertTrue(excerpt.hasSuffix("…"), "발췌 끝에 중략 표시가 있어야 합니다: \(excerpt)")
        XCTAssertTrue(entry.extras?.textNote?.contains("앞 두 문단 발췌") == true, "text_note 가 발췌임을 밝혀야 합니다")

        let text = ArtworkShareText.text(for: entry, number: index + 1, total: bundled.artworks.count)
        XCTAssertTrue(text.contains("동백꽃 발췌\n"), text)
        XCTAssertFalse(text.contains("원문 · 동백꽃"), text)
    }

    func testLiteratureShareKeepsSourceAndLicense() throws {
        let text = ArtworkShareText.text(for: try literature(extrasJSON: translatedExtrasJSON), number: 16, total: 30)

        XCTAssertTrue(text.contains("영어 위키문헌 (Wikisource)"), "출처가 빠졌습니다:\n\(text)")
        XCTAssertTrue(
            text.contains("Public Domain (저자 사후 70년 경과, 1897년 만료) / 한국어 번역: 피클"),
            "라이선스·번역 표기가 빠졌습니다:\n\(text)"
        )
    }

    // MARK: - 회화·사진·조각

    func testNonLiteratureShareSummarizesMetadataOnly() {
        let text = ArtworkShareText.text(for: painting(), number: 1, total: 30)

        XCTAssertTrue(text.contains("밀밭과 사이프러스"))
        XCTAssertTrue(text.contains("빈센트 반 고흐 (Vincent van Gogh) · 1889"))
        XCTAssertTrue(text.contains("캔버스에 유채 (Oil on canvas)"))
        XCTAssertTrue(text.contains("NO. 01 — 30"))
        XCTAssertTrue(text.contains("The Metropolitan Museum of Art · CC0 1.0 (Public Domain)"))
        XCTAssertFalse(text.contains("감상 본문은 공유문에 넣지 않습니다."), "비문학 공유문에 감상문이 섞였습니다:\n\(text)")
    }

    // MARK: - 비문학 명판 아래 공유 (2026-12-19 데일리 디벨롭 제안 1)

    func testBundledNonLiteratureEntrySharesItsMetadataWithTheArtworkNumber() throws {
        let bundled = try XCTUnwrap(ArtworkStore.bundledDataset())
        let index = try XCTUnwrap(bundled.artworks.firstIndex { !$0.isLiterature })
        let entry = bundled.artworks[index]
        let number = index + 1
        let total = bundled.artworks.count

        let text = ArtworkShareText.text(for: entry, number: number, total: total)

        XCTAssertEqual(
            text,
            ArtworkShareText.metadataText(for: entry, number: number, total: total),
            "비문학은 메타 요약 공유문 한 벌입니다"
        )
        XCTAssertTrue(text.contains(entry.title), text)
        XCTAssertTrue(text.contains(entry.creator), text)
        XCTAssertTrue(text.contains(entry.media), text)
        XCTAssertTrue(text.contains("NO. \(String(format: "%02d", number)) — \(String(format: "%02d", total))"), text)
        XCTAssertTrue(text.contains(ArtworkShareText.sourceLine(for: entry)), text)
        XCTAssertFalse(text.contains(entry.story.body), "감상문은 공유문에 넣지 않습니다:\n\(text)")
        XCTAssertTrue(text.hasSuffix(ArtworkShareText.signature), text)
    }

    func testHokusaiFramedPlateSharesTheSameArticleAsTheLiteraturePage() throws {
        // 12/19 오늘의 작품 — 액자(`FramedPlateView`)로 그려지는 회화입니다.
        let bundled = try XCTUnwrap(ArtworkStore.bundledDataset())
        let index = try XCTUnwrap(bundled.artworks.firstIndex { $0.title.contains("가나가와 앞바다의 큰 파도") })
        let entry = bundled.artworks[index]
        XCTAssertFalse(entry.isLiterature, "호쿠사이는 비문학 액자 작품입니다")
        XCTAssertEqual(index + 1, 17)

        let text = ArtworkShareText.text(for: entry, number: index + 1, total: bundled.artworks.count)

        XCTAssertTrue(text.contains("가나가와 앞바다의 큰 파도"), text)
        XCTAssertTrue(text.contains("가쓰시카 호쿠사이 (Katsushika Hokusai) · 1830–32년경"), text)
        XCTAssertTrue(text.contains("목판화, 종이에 먹과 채색 (Woodblock print; ink and color on paper)"), text)
        // 전체 점수는 번들 데이터에 따라 달라집니다(시즌 2 이어붙이기 후 60). `numberLine` 규칙으로 대조합니다.
        XCTAssertTrue(text.contains(ArtworkShareText.numberLine(number: index + 1, total: bundled.artworks.count)), text)
        XCTAssertTrue(text.contains("The Metropolitan Museum of Art · CC0 1.0 (Public Domain)"), text)
        XCTAssertTrue(text.hasSuffix("하루 한 점"), text)
    }

    // MARK: - 공통

    func testNumberLinePadsToTwoDigitsAndSkipsUnknownNumbers() {
        XCTAssertEqual(ArtworkShareText.numberLine(number: 2, total: 30), "NO. 02 — 30")
        XCTAssertEqual(ArtworkShareText.numberLine(number: 16, total: 30), "NO. 16 — 30")
        XCTAssertEqual(ArtworkShareText.numberLine(number: 0, total: 0), "")
    }

    func testEveryShareEndsWithTheSignature() throws {
        let literatureText = ArtworkShareText.text(for: try literature(extrasJSON: translatedExtrasJSON), number: 16, total: 30)
        let paintingText = ArtworkShareText.text(for: painting(), number: 1, total: 30)

        XCTAssertTrue(literatureText.hasSuffix("하루 한 점"), literatureText)
        XCTAssertTrue(paintingText.hasSuffix("하루 한 점"), paintingText)
    }
}
