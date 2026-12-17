//
//  DailyArtTheme.swift
//  하루 한 점 (Daily Masterpiece) — 공용 색·글꼴
//
//  Scriptable 판의 팔레트(HOY / 종이 톤)를 그대로 옮겼습니다.
//  iOS 기본 글꼴만 사용합니다. (앱에 폰트를 번들하지 않음 — 용량·라이선스 부담 0)
//    · 한글 세리프  AppleMyungjo
//    · 라틴 세리프  Georgia
//    · 라틴 필기    SnellRoundhand
//    · 산세리프     시스템 (Apple SD Gothic Neo)
//

import SwiftUI
import UIKit

extension Color {
    /// 0xRRGGBB → Color
    init(hex: UInt32, opacity: Double = 1) {
        let red = Double((hex >> 16) & 0xFF) / 255
        let green = Double((hex >> 8) & 0xFF) / 255
        let blue = Double(hex & 0xFF) / 255
        self.init(.sRGB, red: red, green: green, blue: blue, opacity: opacity)
    }
}

enum Palette {
    // 종이·잉크 (앱)
    static let ink = Color(hex: 0x1C1B18)
    static let inkSoft = Color(hex: 0x4E4A42)
    static let inkMuted = Color(hex: 0x7E7869)
    static let bronze = Color(hex: 0x8C734B)
    static let bronzeDeep = Color(hex: 0x6E5A3B)
    static let paper = Color(hex: 0xEEEAE2)
    static let paperLight = Color(hex: 0xFBF8F1)
    static let wall = Color(hex: 0xE7E2D8)
    static let rule = Color(hex: 0x1C1B18).opacity(0.16)
    static let metaGray = Color(hex: 0x6F695C)
    static let footnoteGray = Color(hex: 0x8A8375)

    // 1안 오리지널 위젯 (2026-12-06 사용자 확정)
    static let hoyBlue = Color(hex: 0xA2B4C3)
    static let hoyCream = Color(hex: 0xE4DBCD)
    static let hoyCard = Color(hex: 0xF6F0E7)
    static let hoyCardRule = Color(hex: 0x7A6456)
    static let hoyTape = Color(hex: 0x74313B)
    static let hoyTapeFold = Color(hex: 0x3A1218)
    static let hoyInk = Color(hex: 0x5E2B31)
    static let hoyInkSoft = Color(hex: 0x6E2D37)
    static let hoyMark = Color(hex: 0x8A5A60)
}

enum Typography {
    // 동작·글자 크기 (2026-12-17 데일리 디벨롭 · 접근성 ②)
    //
    //   글꼴 크기는 이제 **Dynamic Type 을 따릅니다.** `relativeTo` 가 기준 텍스트 스타일(기본 `.body`)이고,
    //   iPhone 설정 › 디스플레이 및 밝기 › 텍스트 크기(또는 손쉬운 사용 › 더 큰 텍스트)를 올리면 함께 커집니다.
    //   기본 크기(큰 텍스트 아님)에서는 예전 값과 같은 크기로 그려지므로 1안 위젯·화면 디자인은 그대로입니다.
    //   이름 있는 글꼴(AppleMyungjo·Georgia·SnellRoundhand)은 `Font.custom(_, size:, relativeTo:)` 로,
    //   시스템 글꼴(산세리프·글꼴 폴백)은 `UIFontMetrics` 로 지금 텍스트 크기에 맞춘 값을 씁니다.

    /// 한글 세리프. AppleMyungjo 가 없으면 시스템 세리프로 내려갑니다.
    static func serif(_ size: CGFloat, relativeTo style: Font.TextStyle = .body) -> Font {
        if UIFont(name: "AppleMyungjo", size: size) != nil {
            return .custom("AppleMyungjo", size: size, relativeTo: style)
        }
        return scaledSystem(size, design: .serif, relativeTo: style)
    }

    /// 라틴 세리프 (NO. 표기·작은 라벨)
    static func serifLatin(_ size: CGFloat, relativeTo style: Font.TextStyle = .body) -> Font {
        if UIFont(name: "Georgia", size: size) != nil {
            return .custom("Georgia", size: size, relativeTo: style)
        }
        return scaledSystem(size, design: .serif, relativeTo: style)
    }

    /// 라틴 필기체 (위젯 장식 2곳에만)
    static func script(_ size: CGFloat, relativeTo style: Font.TextStyle = .body) -> Font {
        for name in ["SnellRoundhand-Bold", "SnellRoundhand"] where UIFont(name: name, size: size) != nil {
            return .custom(name, size: size, relativeTo: style)
        }
        if UIFont(name: "Georgia-Italic", size: size) != nil {
            return .custom("Georgia-Italic", size: size, relativeTo: style)
        }
        return scaledSystem(size, design: .serif, relativeTo: style).italic()
    }

    static func sans(_ size: CGFloat, weight: Font.Weight = .regular, relativeTo style: Font.TextStyle = .body) -> Font {
        scaledSystem(size, weight: weight, design: .default, relativeTo: style)
    }

    // MARK: - Dynamic Type (시스템 글꼴)

    /// `Font.custom(_, size:, relativeTo:)` 는 이름 있는 글꼴에만 쓸 수 있어, 시스템 글꼴은
    /// `UIFontMetrics` 로 지금 텍스트 크기에 맞춘 크기를 계산해 씁니다.
    private static func scaledSystem(
        _ size: CGFloat,
        weight: Font.Weight = .regular,
        design: Font.Design = .default,
        relativeTo style: Font.TextStyle
    ) -> Font {
        .system(size: scaledValue(size, for: style), weight: weight, design: design)
    }

    private static func scaledValue(_ size: CGFloat, for style: Font.TextStyle) -> CGFloat {
        let metrics = UIFontMetrics(forTextStyle: uiKitStyle(for: style))
        return metrics.scaledValue(for: size, compatibleWith: UITraitCollection.current)
    }

    /// `Font.TextStyle` 은 열거형이 아니라 구조체라 `switch` 대신 같은지 비교합니다.
    private static func uiKitStyle(for style: Font.TextStyle) -> UIFont.TextStyle {
        if style == .largeTitle { return .largeTitle }
        if style == .title { return .title1 }
        if style == .title2 { return .title2 }
        if style == .title3 { return .title3 }
        if style == .headline { return .headline }
        if style == .subheadline { return .subheadline }
        if style == .callout { return .callout }
        if style == .footnote { return .footnote }
        if style == .caption { return .caption1 }
        if style == .caption2 { return .caption2 }
        return .body
    }
}

// MARK: - 종이 질감 도구 (앱·위젯 공용)

/// 같은 날 같은 모양이 나오도록 시드를 고정한 결정적 난수.
/// (Scriptable 판의 mulberry32 계열과 같은 방식)
struct PaperRandom {
    private var state: UInt32

    init(seed: UInt32) {
        state = seed == 0 ? 0x9E37_79B9 : seed
    }

    mutating func next() -> Double {
        state = state &+ 0x6D2B_79F5
        var t = state
        t = (t ^ (t >> 15)) &* (t | 1)
        t ^= t &+ ((t ^ (t >> 7)) &* (t | 61))
        return Double(t ^ (t >> 14)) / 4_294_967_296.0
    }

    mutating func range(_ lower: CGFloat, _ upper: CGFloat) -> CGFloat {
        lower + (upper - lower) * CGFloat(next())
    }

    mutating func jitter(_ amount: CGFloat) -> CGFloat {
        CGFloat(next() - 0.5) * 2 * amount
    }
}

/// 버건디 마스킹 테이프 — 양끝이 찢긴 톱니 모양.
struct TornTapeShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let teeth = 7
        let tooth = min(1.6, rect.height * 0.12)

        path.move(to: CGPoint(x: rect.minX, y: rect.minY + 0.5))
        path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.35, y: rect.minY - 0.3))
        path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.70, y: rect.minY + 0.5))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + 0.2))
        for index in 1...teeth {
            let x = rect.maxX - (index % 2 == 1 ? tooth : 0.2)
            let y = rect.minY + rect.height * CGFloat(index) / CGFloat(teeth)
            path.addLine(to: CGPoint(x: x, y: y))
        }
        path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.62, y: rect.maxY - 0.2))
        path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.30, y: rect.maxY + 0.4))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - 0.3))
        for index in stride(from: teeth - 1, through: 1, by: -1) {
            let x = rect.minX + (index % 2 == 1 ? tooth : 0.2)
            let y = rect.minY + rect.height * CGFloat(index) / CGFloat(teeth)
            path.addLine(to: CGPoint(x: x, y: y))
        }
        path.closeSubpath()
        return path
    }
}
