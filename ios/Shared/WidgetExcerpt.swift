//
//  WidgetExcerpt.swift
//  하루 한 점 (Daily Masterpiece) — 위젯 문학 발췌 (앱·위젯 공용)
//
//  2026-12-26 — 오늘의 카드를 뽑은 뒤 위젯이 문학 작품을 '미니멀'로 보여 줄 때,
//  `extras.text_excerpt` 에서 앞의 1~2줄만 꺼내 위젯에 올립니다.
//    · 빈 줄은 건너뛰고 줄 앞뒤 공백을 정리합니다 — 시의 자연스러운 줄바꿈은 그대로 둡니다
//    · 한 줄이 길면 120자에서 끊고 말줄임표(…)를 붙입니다 — 원문 전체를 위젯에 쏟지 않습니다
//    · 위젯의 Text 는 lineLimit + truncationMode(.tail) 로 남는 부분을 … 로 마무리합니다
//      (글자를 억지로 줄이지 않고 깔끔하게 말줄임 — 2026-12-26 사용자 지침)
//
//  앱·위젯 두 타깃에서 컴파일되므로 Foundation 만 씁니다.
//

import Foundation

enum WidgetExcerpt {
    /// 위젯에 올리는 최대 줄 수 — 짧은 시의 첫 1~2줄.
    static let maxLines = 2
    /// 한 줄 최대 글자 수 — 넘치면 이 자리에서 끊고 … 를 붙입니다.
    static let maxCharactersPerLine = 120

    /// `text_excerpt` 에서 앞의 `maxLines`줄(빈 줄 제외)을 꺼냅니다. 비었으면 빈 배열.
    static func lines(
        from raw: String?,
        maxLines: Int = WidgetExcerpt.maxLines,
        maxCharacters: Int = WidgetExcerpt.maxCharactersPerLine
    ) -> [String] {
        guard let raw, maxLines > 0 else { return [] }
        var out: [String] = []
        for rawLine in raw.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { continue }
            out.append(clipped(line, to: maxCharacters))
            if out.count >= maxLines { break }
        }
        return out
    }

    /// 위젯 Text 에 그대로 넣을 발췌 — 줄바꿈을 살려 `\n` 으로 잇습니다. 비었으면 빈 문자열.
    static func snippet(
        from raw: String?,
        maxLines: Int = WidgetExcerpt.maxLines,
        maxCharacters: Int = WidgetExcerpt.maxCharactersPerLine
    ) -> String {
        lines(from: raw, maxLines: maxLines, maxCharacters: maxCharacters).joined(separator: "\n")
    }

    private static func clipped(_ line: String, to limit: Int) -> String {
        guard limit > 0, line.count > limit else { return line }
        let head = line.prefix(limit).trimmingCharacters(in: .whitespaces)
        return head + "…"
    }
}
