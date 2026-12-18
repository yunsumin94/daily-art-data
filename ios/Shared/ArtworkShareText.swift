//
//  ArtworkShareText.swift
//  하루 한 점 (Daily Masterpiece) — 공유 문구 생성 (앱·위젯 공용)
//
//  2026-12-18 데일리 디벨롭 제안 1 — 문학 지면의 `ShareLink` 가 내보내는 글입니다.
//  화면(SwiftUI)과 분리한 순수 함수라 단위 테스트로 문구를 고정할 수 있습니다.
//
//    · 문학 — 제목 · 작가 · 연도 · `NO. X — Y` · 원문 (· 한국어 옮김) · 출처/번역자 표기
//      감상·해설 성격의 `text_note` 는 기본 공유문에서 뺍니다. (12/18 GPT 합의)
//    · 회화·사진·조각 — 제목 · 작가 · 연도 · 기법 · `NO. X — Y` · 출처 요약 문장
//
//  앱과 위젯이 함께 컴파일되므로 SwiftUI 없이 Foundation 만 씁니다.
//  (공유 카드 PNG 는 이번 범위가 아닙니다 — `ImageRenderer` 는 추후.)
//

import Foundation

enum ArtworkShareText {
    /// 공유문 맨 끝의 아주 짧은 서명. (작품 정보가 아니라 출처 표기의 일부입니다)
    static let signature = "하루 한 점"

    /// 장르에 맞는 공유문 한 벌을 만듭니다.
    static func text(for entry: ArtworkEntry, number: Int, total: Int) -> String {
        if entry.isLiterature {
            return literatureText(for: entry, number: number, total: total, includesTranslation: true)
        }
        return metadataText(for: entry, number: number, total: total)
    }

    // MARK: - 문학

    /// 문학 — 원문과 (있을 경우) 한국어 옮김을 함께 담습니다.
    /// `includesTranslation` 은 옮김을 뺀 공유가 필요할 때만 끕니다(기본값 켜짐).
    static func literatureText(
        for entry: ArtworkEntry,
        number: Int,
        total: Int,
        includesTranslation: Bool = true
    ) -> String {
        var sections: [String] = []

        let headline = headline(for: entry)
        if !headline.isEmpty { sections.append(headline) }

        let excerpt = trimmed(entry.extras?.textExcerpt)
        if !excerpt.isEmpty {
            let originalTitle = trimmed(entry.extras?.originalTitle)
            let heading = originalTitle.isEmpty ? "원문" : "원문 · \(originalTitle)"
            sections.append(heading + "\n" + excerpt)
        }

        let translation = trimmed(entry.extras?.translationExcerpt)
        if includesTranslation, !translation.isEmpty {
            let translator = trimmed(entry.extras?.translator)
            var section = "한국어 옮김\n" + translation
            if !translator.isEmpty { section += "\n" + translator }
            sections.append(section)
        }

        let numberText = numberLine(number: number, total: total)
        if !numberText.isEmpty { sections.append(numberText) }

        let source = sourceLine(for: entry)
        if !source.isEmpty { sections.append(source) }

        sections.append(signature)
        return sections.joined(separator: "\n\n")
    }

    // MARK: - 회화·사진·조각

    /// 비문학 — 감상문 본문은 넣지 않고 명판·출처에 해당하는 메타만 요약합니다.
    static func metadataText(for entry: ArtworkEntry, number: Int, total: Int) -> String {
        var sections: [String] = []

        let headline = headline(for: entry)
        if !headline.isEmpty { sections.append(headline) }

        let medium = trimmed(entry.media)
        if !medium.isEmpty { sections.append(medium) }

        let numberText = numberLine(number: number, total: total)
        if !numberText.isEmpty { sections.append(numberText) }

        let source = sourceLine(for: entry)
        if !source.isEmpty { sections.append(source) }

        sections.append(signature)
        return sections.joined(separator: "\n\n")
    }

    // MARK: - 조각

    /// 제목 한 줄 + `작가 · 연도` 한 줄. (없는 값은 줄 자체를 만들지 않습니다)
    static func headline(for entry: ArtworkEntry) -> String {
        var lines: [String] = []
        let title = trimmed(entry.title)
        if !title.isEmpty { lines.append(title) }

        let credit = [trimmed(entry.creator), trimmed(entry.dateDisplay)]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
        if !credit.isEmpty { lines.append(credit) }

        return lines.joined(separator: "\n")
    }

    /// `NO. 16 — 30` — 작품 번호·전체 점수를 모를 때는 빈 문자열입니다.
    static func numberLine(number: Int, total: Int) -> String {
        guard number > 0, total > 0 else { return "" }
        return "NO. \(String(format: "%02d", number)) — \(String(format: "%02d", total))"
    }

    /// `소장처 · 라이선스` — 저작권 표기는 공유문에서 빠지면 안 됩니다.
    static func sourceLine(for entry: ArtworkEntry) -> String {
        [trimmed(entry.source?.provider), trimmed(entry.source?.license)]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }

    private static func trimmed(_ raw: String?) -> String {
        (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
