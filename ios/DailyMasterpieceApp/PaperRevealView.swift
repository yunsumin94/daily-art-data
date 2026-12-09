//
//  PaperRevealView.swift
//  하루 한 점 (Daily Masterpiece) — 종이접기 리빌 (Tactile Paper Folding Reveal)
//
//  오늘의 작품은 처음 열 때 뮤지엄 팔레트의 종이 봉투(4면 플랩)로 접혀 있습니다.
//  탭하면 rotation3DEffect + spring 으로 플랩이 바깥으로 접혀 열리면서
//  안쪽의 액자(또는 문학 종이 페이지)가 드러납니다.
//
//  · 이미 열어본 날(openedDays)이나 지난 전시실에서 연 날은 바로 작품이 보입니다.
//  · 열린 뒤에도 우상단 '다시 접기'로 봉투를 다시 접어 볼 수 있습니다.
//  · 위젯의 정적 디자인(1안 오리지널)은 이 파일과 무관합니다.
//

import SwiftUI
import UIKit

// MARK: - 4면 플랩 모양

struct FlapTriangle: Shape {
    enum Edge: CaseIterable {
        case top
        case bottom
        case leading
        case trailing
    }

    var edge: Edge

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let center = CGPoint(x: rect.midX, y: rect.midY)
        switch edge {
        case .top:
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.addLine(to: center)
        case .bottom:
            path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: center)
        case .leading:
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.addLine(to: center)
        case .trailing:
            path.move(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: center)
        }
        path.closeSubpath()
        return path
    }
}

// MARK: - 종이 리빌 컨테이너

struct PaperReveal<Content: View>: View {
    let dayKey: String
    let genreLabel: String
    let dateText: String
    let message: String
    let allowsRefold: Bool
    let onReveal: () -> Void

    private let content: Content

    @State private var isOpen: Bool
    @State private var flapsOpen: Bool
    @State private var baseOpacity: Double
    @State private var coverHidden: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(
        dayKey: String,
        genreLabel: String,
        dateText: String,
        message: String,
        initiallyRevealed: Bool,
        allowsRefold: Bool = true,
        onReveal: @escaping () -> Void,
        @ViewBuilder content: () -> Content
    ) {
        self.dayKey = dayKey
        self.genreLabel = genreLabel
        self.dateText = dateText
        self.message = message
        self.allowsRefold = allowsRefold
        self.onReveal = onReveal
        self.content = content()

        _isOpen = State(initialValue: initiallyRevealed)
        _flapsOpen = State(initialValue: initiallyRevealed)
        _baseOpacity = State(initialValue: initiallyRevealed ? 0 : 1)
        _coverHidden = State(initialValue: initiallyRevealed)
    }

    var body: some View {
        content
            .overlay {
                cover
                    .allowsHitTesting(!isOpen)
            }
            .overlay(alignment: .topTrailing) {
                if isOpen && allowsRefold {
                    refoldButton
                        .padding(12)
                }
            }
    }

    // MARK: 봉투 표지

    private var cover: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            ZStack {
                Rectangle()
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: 0xF3EBDD), Palette.hoyCard],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .opacity(baseOpacity)

                flap(.top, gradient: topGradient, stroke: Palette.hoyCardRule.opacity(0.22), angle: 104, delay: 0)
                flap(.bottom, gradient: bottomGradient, stroke: Color.white.opacity(0.10), angle: -104, delay: 0.07)
                flap(.leading, gradient: leadingGradient, stroke: Color.white.opacity(0.12), angle: -104, delay: 0.12)
                flap(.trailing, gradient: trailingGradient, stroke: Color.white.opacity(0.08), angle: 104, delay: 0.04)

                paperFibers()
                    .opacity(baseOpacity)

                labelCard(compact: width < 330, availableWidth: width)
                    .scaleEffect(flapsOpen ? 0.95 : 1)
                    .opacity(flapsOpen ? 0 : 1)
                    .animation(.easeOut(duration: 0.2), value: flapsOpen)

                Rectangle()
                    .stroke(Palette.hoyCardRule.opacity(0.24), lineWidth: 1)
                    .opacity(baseOpacity)
            }
            .opacity(coverHidden ? 0 : 1)
            .animation(.easeOut(duration: 0.16), value: coverHidden)
            .contentShape(Rectangle())
            .onTapGesture { openCover() }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(genreLabel) \(dateText). 오늘의 작품 봉투")
            .accessibilityAddTraits(.isButton)
            .accessibilityHint("두 번 탭해서 종이 봉투를 열면 오늘의 작품이 나타납니다")
            .accessibilityAction { openCover() }
        }
    }

    private func flap(
        _ edge: FlapTriangle.Edge,
        gradient: LinearGradient,
        stroke: Color,
        angle: Double,
        delay: Double
    ) -> some View {
        FlapTriangle(edge: edge)
            .fill(gradient)
            .overlay(
                FlapTriangle(edge: edge)
                    .stroke(stroke, lineWidth: 0.8)
            )
            .rotation3DEffect(
                .degrees(reduceMotion ? 0 : (flapsOpen ? angle : 0)),
                axis: axis(for: edge),
                anchor: anchor(for: edge),
                perspective: 0.55
            )
            .opacity(reduceMotion && flapsOpen ? 0 : 1)
            .animation(.spring(response: 0.95, dampingFraction: 0.76).delay(delay), value: flapsOpen)
    }

    private var topGradient: LinearGradient {
        LinearGradient(colors: [Palette.hoyCard, Palette.hoyCream], startPoint: .top, endPoint: .bottom)
    }

    private var bottomGradient: LinearGradient {
        LinearGradient(colors: [Palette.hoyTape, Palette.hoyTapeFold], startPoint: .top, endPoint: .bottom)
    }

    private var leadingGradient: LinearGradient {
        LinearGradient(colors: [Palette.hoyBlue, Color(hex: 0x8FA4B6)], startPoint: .leading, endPoint: .trailing)
    }

    private var trailingGradient: LinearGradient {
        LinearGradient(colors: [Color(hex: 0x2A2723), Palette.ink], startPoint: .top, endPoint: .bottom)
    }

    private func axis(for edge: FlapTriangle.Edge) -> (x: CGFloat, y: CGFloat, z: CGFloat) {
        switch edge {
        case .top, .bottom: return (x: 1, y: 0, z: 0)
        case .leading, .trailing: return (x: 0, y: 1, z: 0)
        }
    }

    private func anchor(for edge: FlapTriangle.Edge) -> UnitPoint {
        switch edge {
        case .top: return .top
        case .bottom: return .bottom
        case .leading: return .leading
        case .trailing: return .trailing
        }
    }

    /// 접힌 종이의 결 — 짧은 섬유 몇 백 가닥을 한 Path 로.
    private func paperFibers() -> some View {
        Canvas { context, size in
            var random = PaperRandom(seed: 41)
            var path = Path()
            let rawCount = Int((size.width * size.height / 520).rounded())
            let count = min(max(rawCount, 80), 900)
            for _ in 0..<count {
                let x = random.range(2, max(3, size.width - 2))
                let y = random.range(2, max(3, size.height - 2))
                let length = random.range(1.6, 5.2)
                let angle = random.range(-0.32, 0.32)
                path.move(to: CGPoint(x: x, y: y))
                path.addLine(to: CGPoint(x: x + length * cos(angle), y: y + length * sin(angle)))
            }
            context.stroke(path, with: .color(Color(hex: 0x9A8668).opacity(0.10)), lineWidth: 0.4)
        }
        .allowsHitTesting(false)
    }

    // MARK: 표지 위 라벨 카드

    private func labelCard(compact: Bool, availableWidth: CGFloat) -> some View {
        let cardWidth = min(300, max(190, availableWidth - 44))
        return VStack(spacing: 9) {
            Text("haru han jeom")
                .font(Typography.script(15))
                .foregroundStyle(Palette.hoyMark.opacity(0.85))

            Text("\(genreLabel) · \(dateText)")
                .font(Typography.sans(8.5))
                .tracking(1.3)
                .foregroundStyle(Palette.hoyInkSoft.opacity(0.88))
                .multilineTextAlignment(.center)

            Text(message)
                .font(Typography.serif(compact ? 18 : 21))
                .foregroundStyle(Palette.hoyInk)
                .multilineTextAlignment(.center)
                .lineSpacing(4)

            Rectangle()
                .fill(Palette.hoyInk.opacity(0.35))
                .frame(width: 42, height: 1)

            HStack(spacing: 6) {
                Text("탭해서 열어 보세요")
                    .font(Typography.sans(9.5))
                    .tracking(0.7)
                Image(systemName: "arrow.right")
                    .font(.system(size: 9, weight: .medium))
            }
            .foregroundStyle(Palette.hoyMark)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 22)
        .frame(maxWidth: cardWidth)
        .background(Palette.hoyCard)
        .overlay(Rectangle().stroke(Palette.hoyCardRule.opacity(0.22), lineWidth: 1))
        .overlay(alignment: .top) {
            TornTapeShape()
                .fill(Palette.hoyTape)
                .frame(width: 72, height: 16)
                .overlay(alignment: .top) {
                    Rectangle()
                        .fill(Color(hex: 0xFFDCD2).opacity(0.18))
                        .frame(height: 0.5)
                }
                .rotationEffect(.degrees(-2))
                .offset(y: -9)
                .shadow(color: Color(hex: 0x2A1216).opacity(0.25), radius: 2, x: 0.8, y: 2)
        }
        .shadow(color: Color(hex: 0x2A1D16).opacity(0.25), radius: 18, x: 0, y: 12)
    }

    // MARK: 다시 접기

    private var refoldButton: some View {
        Button(action: refold) {
            HStack(spacing: 5) {
                Image(systemName: "arrow.uturn.backward")
                    .font(.system(size: 9, weight: .semibold))
                Text("다시 접기")
                    .font(Typography.serif(10))
                    .tracking(0.6)
            }
            .foregroundStyle(Palette.bronzeDeep)
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(Palette.paperLight.opacity(0.92))
            .clipShape(Capsule())
            .overlay(Capsule().stroke(Palette.bronze.opacity(0.35), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("오늘의 작품을 다시 종이 봉투로 접기")
    }

    // MARK: 동작

    private func openCover() {
        guard !isOpen else { return }
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        isOpen = true
        onReveal()

        // 동작 줄이기를 켠 사용자는 3D 접힘 없이 바로 작품을 보여 줍니다.
        if reduceMotion {
            baseOpacity = 0
            coverHidden = true
            flapsOpen = true
            return
        }

        withAnimation(.easeOut(duration: 0.12)) { baseOpacity = 0 }
        withAnimation(.spring(response: 0.95, dampingFraction: 0.76)) { flapsOpen = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) {
            // 그 사이 사용자가 '다시 접기'를 눌렀다면 덮개를 다시 숨기지 않습니다.
            guard isOpen else { return }
            withAnimation(.easeOut(duration: 0.16)) { coverHidden = true }
        }
    }

    private func refold() {
        guard isOpen else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        isOpen = false

        if reduceMotion {
            coverHidden = false
            baseOpacity = 1
            flapsOpen = false
            return
        }

        withAnimation(.easeIn(duration: 0.12)) { coverHidden = false }
        withAnimation(.spring(response: 0.8, dampingFraction: 0.82)) { flapsOpen = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
            guard !isOpen else { return }
            withAnimation(.easeIn(duration: 0.16)) { baseOpacity = 1 }
        }
    }
}
