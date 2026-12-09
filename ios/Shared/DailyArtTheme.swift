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
    /// 한글 세리프. AppleMyungjo 가 없으면 시스템 세리프로 내려갑니다.
    static func serif(_ size: CGFloat) -> Font {
        if UIFont(name: "AppleMyungjo", size: size) != nil {
            return .custom("AppleMyungjo", size: size)
        }
        return .system(size: size, design: .serif)
    }

    /// 라틴 세리프 (NO. 표기·작은 라벨)
    static func serifLatin(_ size: CGFloat) -> Font {
        if UIFont(name: "Georgia", size: size) != nil {
            return .custom("Georgia", size: size)
        }
        return .system(size: size, design: .serif)
    }

    /// 라틴 필기체 (위젯 장식 2곳에만)
    static func script(_ size: CGFloat) -> Font {
        for name in ["SnellRoundhand-Bold", "SnellRoundhand"] where UIFont(name: name, size: size) != nil {
            return .custom(name, size: size)
        }
        if UIFont(name: "Georgia-Italic", size: size) != nil {
            return .custom("Georgia-Italic", size: size)
        }
        return .system(size: size, design: .serif).italic()
    }

    static func sans(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight)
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
