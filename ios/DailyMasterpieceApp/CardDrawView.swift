//
//  CardDrawView.swift
//  하루 한 점 (Daily Masterpiece) — 한 장 뽑기 (겹친 카드 스택)
//
//  지난 전시실의 작품을 겹쳐 둔 카드 더미에서 한 장을 뽑아 봅니다.
//  (Skrap 레퍼런스의 '겹친 카드 스택 / 매일 한 장 뽑기' 감성을
//   뮤지엄 종이 톤으로 옮겼습니다. 카드가 뒤집혀 작품이 드러납니다.)
//
//   · 탭 또는 좌우로 밀어서 뽑기 (UIImpactFeedbackGenerator .soft)
//   · 카드 뒷면은 앱의 종이 톤 그대로 — 크림 코튼지 카드 + 버건디 찢긴 테이프
//   · 뽑은 카드에서 바로 '내 서랍'에 담거나 그 날짜의 작품으로 이동
//   · 무작위지만 한 바퀴 돌기 전에는 같은 카드가 다시 나오지 않습니다.
//
//  두 곳에서 같은 카드를 씁니다.
//   · CardDeckReveal — 오늘 작품 자리의 겹친 카드 (앱의 메인 인터랙션)
//   · CardDrawSheet  — 지난 전시실에서 한 장 뽑기 (전체 화면 시트)
//

import SwiftUI
import UIKit

// MARK: - 한 장 뽑기 시트

struct CardDrawSheet: View {
    @EnvironmentObject private var model: DailyArtModel
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dismiss) private var dismiss
    /// 동작 줄이기 — 켜져 있으면 카드가 날거나 뒤집히지 않고 바로 앞면을 봅니다. (12/17 데일리 디벨롭 · 접근성 ①)
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var pool: [PastItem] = []
    @State private var cursor = 0
    @State private var drawn: PastItem?
    @State private var isFlipped = false
    @State private var isFlying = false
    @State private var dragOffset: CGSize = .zero

    private var canDraw: Bool { !pool.isEmpty }

    var body: some View {
        GeometryReader { proxy in
            let cardWidth = min(318, proxy.size.width - 64)
            let cardHeight = min(cardWidth * 1.36, max(250, proxy.size.height - 268))

            ZStack {
                PaperBackground()
                    .ignoresSafeArea()

                VStack(spacing: 0) {
                    header

                    Spacer(minLength: 8)

                    cardStage(width: cardWidth, height: cardHeight)

                    Spacer(minLength: 8)

                    controls(width: cardWidth)
                        .padding(.bottom, 10)
                }
                .padding(.horizontal, 24)
                .padding(.top, 14)
                .padding(.bottom, 18)
                // 카드 무대는 화면 높이에서 고정 여백을 빼 폭·높이를 정하는 인쇄물 레이아웃입니다.
                // 접근성 글자 크기까지 그대로 키우면 카드가 화면 밖으로 밀리므로,
                // 이 시트 안에서만 상한을 두고(동작 줄이기·읽기 화면은 그대로) 잘리지 않게 합니다.
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)

                closeButton
            }
            // GeometryReader 는 자식을 기본 .topLeading 에 배치합니다.
            // ZStack 크기를 화면 크기로 고정해, 내용이 화면보다 넓어져도
            // 오른쪽으로 밀리거나 닫기 버튼이 잘리지 않게 합니다.
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .preferredColorScheme(.light)
        .onAppear { preparePool() }
    }

    // MARK: 머리말

    private var header: some View {
        VStack(spacing: 7) {
            Text("haru han jeom")
                .font(Typography.script(19))
                .foregroundStyle(Palette.hoyMark.opacity(0.9))

            Text("한 장 뽑기")
                .font(Typography.serif(22))
                .tracking(3)
                .foregroundStyle(Palette.ink)
                .padding(.leading, 3)

            Text(drawn == nil ? "지난 전시실의 작품 중 한 점을 무작위로 꺼내 봅니다." : "이 카드를 펼쳐 볼까요, 아니면 한 장 더 뽑을까요.")
                .font(Typography.serif(12))
                .lineSpacing(5)
                .multilineTextAlignment(.center)
                .foregroundStyle(Palette.inkMuted)
                .frame(maxWidth: 300)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 26)
    }

    // MARK: 카드 무대

    @ViewBuilder
    private func cardStage(width: CGFloat, height: CGFloat) -> some View {
        ZStack {
            if let drawn {
                drawnCard(drawn, width: width, height: height)
            } else if canDraw {
                deck(width: width, height: height)
            } else {
                emptyDeck(width: width, height: height)
            }
        }
        // 프레임은 카드 크기와 정확히 맞춥니다. 겹친 뒷카드의 offset·회전은 프레임 밖으로
        // 자연스럽게 그려지고, cardWidth = min(318, 화면폭 - 64) 이므로 좌우 32pt 여백 안에 들어옵니다.
        // (+40 을 두면 VStack 최소 너비가 화면을 넘어 시트 전체가 오른쪽으로 쏠립니다.)
        .frame(width: width, height: height)
    }

    private func deck(width: CGFloat, height: CGFloat) -> some View {
        ZStack {
            // 아래 카드 두 장 — 뽑기 전 설렘을 만드는 겹침
            ForEach([2, 1], id: \.self) { index in
                CardBackView(compact: true)
                    .frame(width: width, height: height)
                    .rotationEffect(.degrees(Double(index) * -2.6), anchor: .bottom)
                    .offset(x: CGFloat(index) * -7, y: CGFloat(index) * 8)
                    .scaleEffect(1 - CGFloat(index) * 0.04, anchor: .bottom)
                    .opacity(0.72)
            }

            // 맨 위 카드 — 탭 또는 좌우 스와이프로 뽑기
            CardBackView(compact: false)
                .frame(width: width, height: height)
                .overlay(alignment: .bottom) {
                    HStack(spacing: 6) {
                        Text("탭하거나 좌우로 밀어 뽑기")
                            .font(Typography.sans(9.5))
                            .tracking(0.6)
                        Image(systemName: "arrow.left.and.right")
                            .font(.system(size: 9, weight: .medium))
                    }
                    .foregroundStyle(Palette.hoyMark)
                    .padding(.bottom, 18)
                }
                .rotationEffect(.degrees(Double(dragOffset.width / 26)))
                .offset(x: isFlying ? -flyDistance : dragOffset.width, y: dragOffset.height * 0.4)
                .opacity(isFlying ? 0 : 1)
                .gesture(
                    DragGesture(minimumDistance: 6)
                        .onChanged { value in
                            guard !isFlying else { return }
                            dragOffset = value.translation
                        }
                        .onEnded { value in
                            guard !isFlying else { return }
                            if abs(value.translation.width) > 70 {
                                draw()
                            } else {
                                withAnimation(reduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.7)) {
                                    dragOffset = .zero
                                }
                            }
                        }
                )
                .onTapGesture { draw() }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("겹친 카드 더미. 한 장 뽑기")
                .accessibilityHint("두 번 탭하면 지난 작품 중 한 점을 뽑습니다")
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { draw() }
        }
    }

    private func drawnCard(_ item: PastItem, width: CGFloat, height: CGFloat) -> some View {
        ZStack {
            CardBackView(compact: false)
                .frame(width: width, height: height)
                .opacity(isFlipped ? 0 : 1)

            CardFaceView(
                item: item,
                width: width,
                height: height,
                isFavorite: model.isFavorite(item.day)
            ) {
                model.toggleFavorite(item.day)
            }
            .rotation3DEffect(
                .degrees(isFlipped ? 0 : 88),
                axis: (x: 0, y: 1, z: 0),
                anchor: .center,
                perspective: 0.6
            )
            .opacity(isFlipped ? 1 : 0)
        }
        .frame(width: width, height: height)
        .shadow(color: Color(hex: 0x2A1D16).opacity(0.22), radius: 22, x: 0, y: 16)
        .accessibilityElement(children: .contain)
        // 카드는 폭·높이가 고정된 종이 한 장이라, 접근성 글자 크기까지 키우면 글자가 카드 밖으로 나갑니다.
        // 카드 안에서만 xxxLarge 로 상한을 두고(기본 크기는 그대로) 넘치지 않게 합니다.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private func emptyDeck(width: CGFloat, height: CGFloat) -> some View {
        VStack(spacing: 12) {
            Text("아직 뽑을 카드가 없어요.")
                .font(Typography.serif(14))
                .foregroundStyle(Palette.ink)
            Text("작품이 하루씩 쌓이면 이 자리에서 한 장씩 꺼내 볼 수 있어요.")
                .font(Typography.serif(11.5))
                .lineSpacing(6)
                .multilineTextAlignment(.center)
                .foregroundStyle(Palette.inkMuted)
                .padding(.horizontal, 26)
        }
        .frame(width: width, height: height)
        .background(Palette.paperLight)
        .overlay(Rectangle().stroke(Palette.rule, lineWidth: 1))
    }

    // MARK: 버튼

    @ViewBuilder
    private func controls(width: CGFloat) -> some View {
        VStack(spacing: 14) {
            if let drawn {
                Button {
                    router.route = .day(drawn.day, .all)
                    dismiss()
                } label: {
                    Text("이 작품 펼쳐 보기 →")
                        .font(Typography.serif(13))
                        .tracking(0.8)
                        .foregroundStyle(Palette.paperLight)
                        .frame(maxWidth: width)
                        .padding(.vertical, 13)
                        .background(Palette.hoyTape)
                }
                .buttonStyle(.plain)

                HStack(spacing: 22) {
                    Button(action: { drawAgain() }) {
                        Text("한 장 더 뽑기")
                            .font(Typography.sans(11.5))
                            .foregroundStyle(Palette.bronzeDeep)
                            .underline(true, color: Palette.bronzeDeep.opacity(0.35))
                    }
                    .buttonStyle(.plain)
                }
                .frame(maxWidth: .infinity)
            } else {
                Text(canDraw ? "카드 \(pool.count)장 · 지난 전시실에서" : "작품이 쌓이면 열립니다")
                    .font(Typography.sans(9.5))
                    .tracking(1)
                    .foregroundStyle(Palette.footnoteGray)
            }
        }
        .frame(maxWidth: .infinity)
        .opacity(drawn == nil || isFlipped ? 1 : 0)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: isFlipped)
    }

    private var closeButton: some View {
        VStack {
            HStack {
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Palette.inkSoft)
                        .frame(width: 34, height: 34)
                        .background(Palette.paperLight.opacity(0.9))
                        .clipShape(Circle())
                        .overlay(Circle().stroke(Palette.rule, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("한 장 뽑기 닫기")
            }
            Spacer()
        }
        .padding(.horizontal, 18)
        .padding(.top, 8)
    }

    // MARK: 동작

    private var flyDistance: CGFloat { 520 }

    private func preparePool() {
        var items = model.pastItems
        // 지난 작품이 아직 없으면(오늘 작품만 있는 경우) 오늘까지의 모든 작품으로 뽑습니다.
        // (내 서랍은 이제 즐겨찾기만 돌려주므로 폴백으로 쓰지 않습니다 — 2026-12-16 ⓐ)
        if items.isEmpty { items = ArtworkStore.entriesUpToToday(in: model.dataset, now: Date()) }
        pool = items.shuffled()
        cursor = 0
        drawn = nil
        isFlipped = false
        isFlying = false
        dragOffset = .zero
    }

    private func draw() {
        guard !isFlying, drawn == nil, !pool.isEmpty else { return }
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()

        // 동작 줄이기 — 카드가 날아가거나 돌아오지 않고, 바로 작품 앞면을 봅니다.
        if reduceMotion {
            drawn = pool[cursor % pool.count]
            dragOffset = .zero
            isFlying = false
            isFlipped = true
            return
        }

        if dragOffset.width == 0 {
            withAnimation(.easeOut(duration: 0.18)) {
                dragOffset = CGSize(width: 34, height: -8)
            }
        }

        withAnimation(.easeIn(duration: 0.3)) {
            isFlying = true
        }

        let item = pool[cursor % pool.count]
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.26) {
            drawn = item
            dragOffset = .zero
            withAnimation(.spring(response: 0.62, dampingFraction: 0.82).delay(0.06)) {
                isFlipped = true
            }
        }
    }

    private func drawAgain() {
        guard !pool.isEmpty else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        cursor += 1

        // 동작 줄이기 — 뒤집기 애니메이션 없이 다음 장으로 곧바로 바뀝니다.
        if reduceMotion {
            drawn = nil
            isFlipped = false
            isFlying = false
            dragOffset = .zero
            if cursor % pool.count == 0 {
                pool = pool.shuffled()
                cursor = 0
            }
            return
        }

        withAnimation(.easeInOut(duration: 0.22)) {
            isFlipped = false
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            drawn = nil
            isFlying = false
            dragOffset = .zero
            if cursor % pool.count == 0 {
                pool = pool.shuffled()
                cursor = 0
            }
        }
    }
}

// MARK: - 오늘의 카드 (페이지 안 겹친 스택)

/// 오늘 작품 자리에 놓이는 겹친 카드 스택 — 앱의 메인 인터랙션.
///
/// 탭하거나 좌우로 밀면 맨 위 카드가 날아가고, 그 아래에 있던 액자(또는 문학 페이지)가
/// 드러납니다. 카드는 하루에 한 번 뽑습니다(`ArtworkStore.drawnDay`).
struct CardDeckReveal<Content: View>: View {
    let genreLabel: String
    let dateText: String
    let message: String
    let stackCount: Int
    let onDraw: () -> Void

    private let content: Content

    @State private var isDrawn: Bool
    @State private var isFlying = false
    @State private var dragOffset: CGSize = .zero

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(
        genreLabel: String,
        dateText: String,
        message: String,
        stackCount: Int,
        initiallyDrawn: Bool,
        onDraw: @escaping () -> Void,
        @ViewBuilder content: () -> Content
    ) {
        self.genreLabel = genreLabel
        self.dateText = dateText
        self.message = message
        self.stackCount = stackCount
        self.onDraw = onDraw
        self.content = content()
        _isDrawn = State(initialValue: initiallyDrawn)
    }

    private var flyDistance: CGFloat { 540 }

    var body: some View {
        content
            .opacity(isDrawn ? 1 : 0)
            .scaleEffect(isDrawn ? 1 : 0.975)
            .allowsHitTesting(isDrawn)
            .accessibilityHidden(!isDrawn)
            .overlay {
                if !isDrawn {
                    deck
                }
            }
    }

    // MARK: 겹친 카드

    private var deck: some View {
        ZStack {
            CardBackView(compact: true)
                .rotationEffect(.degrees(-3.2), anchor: .bottom)
                .offset(x: -9, y: 10)
                .scaleEffect(0.95, anchor: .bottom)
                .opacity(0.6)

            CardBackView(compact: true)
                .rotationEffect(.degrees(2.4), anchor: .bottom)
                .offset(x: 8, y: 5)
                .scaleEffect(0.976, anchor: .bottom)
                .opacity(0.82)

            topCard
        }
        // 카드 무대(고정 크기 종이) 안에서만 글자 크기 상한을 둡니다.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private var topCard: some View {
        CardBackView(compact: false, caption: "오늘의 카드")
            .overlay(alignment: .top) {
                Text("\(genreLabel) · \(dateText)")
                    .font(Typography.sans(8.5))
                    .tracking(1.2)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Palette.hoyInkSoft.opacity(0.85))
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                    .padding(.horizontal, 18)
                    .padding(.top, 18)
            }
            .overlay(alignment: .bottom) {
                VStack(spacing: 7) {
                    Text(message)
                        .font(Typography.serif(13))
                        .lineSpacing(4)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(Palette.hoyInk)
                        .lineLimit(3)
                        .minimumScaleFactor(0.8)

                    HStack(spacing: 6) {
                        Text("탭하거나 좌우로 밀어 한 장 뽑기")
                            .font(Typography.sans(9.5))
                            .tracking(0.6)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                        Image(systemName: "arrow.left.and.right")
                            .font(.system(size: 9, weight: .medium))
                    }
                    .foregroundStyle(Palette.hoyMark)
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 20)
            }
            .contentShape(Rectangle())
            .shadow(color: Color(hex: 0x2A1D16).opacity(0.22), radius: 22, x: 0, y: 16)
            .rotationEffect(.degrees(Double(dragOffset.width / 24)))
            .offset(x: isFlying ? -flyDistance : dragOffset.width, y: dragOffset.height * 0.4)
            .opacity(isFlying ? 0 : 1)
            // 카드 한 장은 폭·높이가 고정된 종이입니다. 접근성 글자 크기까지 키우면
            // 카드 밖으로 나가므로 여기서만 상한을 두고(기본 크기는 그대로) 넘치지 않게 합니다.
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .gesture(
                DragGesture(minimumDistance: 6)
                    .onChanged { value in
                        guard !isFlying else { return }
                        dragOffset = value.translation
                    }
                    .onEnded { value in
                        guard !isFlying else { return }
                        if abs(value.translation.width) > 64 {
                            draw()
                        } else if reduceMotion {
                            // 동작 줄이기 — 되돌아오는 스프링 애니메이션 없이 제자리로. (12/20 제안 1)
                            dragOffset = .zero
                        } else {
                            withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) {
                                dragOffset = .zero
                            }
                        }
                    }
            )
            .onTapGesture { draw() }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("겹친 카드 \(max(stackCount, 1))장. 오늘의 카드")
            .accessibilityHint("두 번 탭하면 카드를 뽑아 오늘의 작품이 나타납니다")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { draw() }
    }

    // MARK: 동작

    private func draw() {
        guard !isDrawn, !isFlying else { return }
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()

        // 동작 줄이기를 켠 사용자는 카드가 날아가지 않고 바로 작품을 봅니다.
        if reduceMotion {
            isDrawn = true
            dragOffset = .zero
            onDraw()
            return
        }

        if dragOffset.width == 0 {
            withAnimation(.easeOut(duration: 0.16)) {
                dragOffset = CGSize(width: 30, height: -8)
            }
        }

        withAnimation(.easeIn(duration: 0.3)) {
            isFlying = true
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.26) {
            dragOffset = .zero
            isFlying = false
            withAnimation(.spring(response: 0.62, dampingFraction: 0.84)) {
                isDrawn = true
            }
            onDraw()
        }
    }
}

// MARK: - 카드 뒷면

struct CardBackView: View {
    var compact: Bool = false
    var caption: String = "지난 전시실"

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Palette.hoyCard, Color(hex: 0xEFE6D6)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            VStack(spacing: compact ? 10 : 16) {
                Text("haru han jeom")
                    .font(Typography.script(compact ? 13 : 19))
                    .foregroundStyle(Palette.hoyMark.opacity(0.85))

                Text(caption)
                    .font(Typography.sans(compact ? 7.5 : 9))
                    .tracking(1.8)
                    .foregroundStyle(Palette.hoyInkSoft.opacity(0.8))

                if !compact {
                    FrameMark()
                        .frame(width: 108, height: 86)
                        .padding(.top, 4)
                }

                Rectangle()
                    .fill(Palette.hoyInk.opacity(0.28))
                    .frame(width: compact ? 26 : 40, height: 1)
            }
        }
        .overlay(Rectangle().stroke(Palette.hoyCardRule.opacity(0.22), lineWidth: 1))
        .overlay(alignment: .top) {
            if !compact {
                TornTapeShape()
                    .fill(Palette.hoyTape)
                    .frame(width: 76, height: 17)
                    .rotationEffect(.degrees(-2))
                    .offset(y: -8)
                    .shadow(color: Color(hex: 0x2A1216).opacity(0.25), radius: 2, x: 0.8, y: 2)
            }
        }
    }
}

/// 카드 뒷면의 작은 액자 — 앱 아이콘과 같은 해·수평선 도안.
struct FrameMark: View {
    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width
            let h = proxy.size.height
            let groundHeight = h * 0.24

            ZStack {
                Rectangle()
                    .fill(Palette.hoyCardRule.opacity(0.10))

                ZStack(alignment: .bottom) {
                    LinearGradient(
                        colors: [Color(hex: 0xF8EEDC), Color(hex: 0xEBD8B8)],
                        startPoint: .top,
                        endPoint: .bottom
                    )

                    Circle()
                        .fill(Palette.hoyTape)
                        .frame(width: w * 0.42, height: w * 0.42)
                        .padding(.bottom, groundHeight * 0.92)

                    Rectangle()
                        .fill(Color(hex: 0xE7D5B4))
                        .frame(height: groundHeight)

                    Rectangle()
                        .fill(Palette.bronze.opacity(0.55))
                        .frame(height: 1)
                        .offset(y: -groundHeight)
                }
                .padding(6)
                .clipped()

                Rectangle()
                    .stroke(Palette.bronze.opacity(0.55), lineWidth: 1)
                    .padding(6)

                Rectangle()
                    .stroke(Palette.hoyCardRule.opacity(0.45), lineWidth: 1)
            }
            .frame(width: w, height: h)
        }
        .accessibilityHidden(true)
    }
}

// MARK: - 카드 앞면 (뽑힌 작품)

struct CardFaceView: View {
    let item: PastItem
    let width: CGFloat
    let height: CGFloat
    let isFavorite: Bool
    let onToggleFavorite: () -> Void

    private var entry: ArtworkEntry { item.entry }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("\(entry.genre.englishLabel.uppercased()) · \(entry.genreLabel)")
                    .font(Typography.sans(8.5))
                    .tracking(1.2)
                    .foregroundStyle(Palette.metaGray)
                    .lineLimit(1)
                Spacer(minLength: 0)
                Text(KST.shortDateLabel(item.day))
                    .font(Typography.serif(9.5))
                    .foregroundStyle(Palette.bronzeDeep)
                    .lineLimit(1)
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)

            artwork
                .padding(.horizontal, 12)
                .padding(.top, 12)

            VStack(spacing: 5) {
                Text(entry.title)
                    .font(Typography.serif(16))
                    .lineSpacing(3)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Palette.ink)
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)

                Text(entry.creator)
                    .font(Typography.serif(10.5))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Palette.inkMuted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)

                Text("NO. \(String(format: "%02d", item.index + 1))")
                    .font(Typography.serifLatin(8))
                    .tracking(1.4)
                    .foregroundStyle(Palette.footnoteGray)
                    .padding(.top, 1)
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)

            Spacer(minLength: 6)

            Button(action: onToggleFavorite) {
                HStack(spacing: 5) {
                    Image(systemName: isFavorite ? "star.fill" : "star")
                        .font(.system(size: 9.5))
                    Text("내 서랍")
                        .font(Typography.serif(10))
                        .tracking(0.6)
                }
                .foregroundStyle(isFavorite ? Palette.hoyTape : Palette.bronzeDeep)
                .padding(.horizontal, 11)
                .padding(.vertical, 5)
                .overlay(
                    Rectangle()
                        .stroke(isFavorite ? Palette.hoyTape.opacity(0.4) : Palette.bronze.opacity(0.3), lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
            .padding(.bottom, 14)
            .accessibilityLabel(isFavorite ? "내 서랍에서 빼기" : "내 서랍에 담기")
        }
        .frame(width: width, height: height)
        .background(Palette.paperLight)
        .overlay(Rectangle().stroke(Palette.rule, lineWidth: 1))
        // 카드 앞면은 폭·높이가 고정된 인쇄물입니다 — 글자 크기 상한을 카드 안에만 둡니다.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    @ViewBuilder
    private var artwork: some View {
        if entry.isLiterature, let excerpt = entry.extras?.textExcerpt, !excerpt.isEmpty {
            Text(excerpt)
                .font(Typography.serif(12))
                .lineSpacing(8)
                .multilineTextAlignment(.center)
                .foregroundStyle(Color(hex: 0x2C2822))
                .lineLimit(7)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 14)
                .padding(.vertical, 18)
                .background(Palette.paper)
                .overlay(Rectangle().stroke(Palette.rule, lineWidth: 1))
        } else if let image = entry.image {
            ArtworkImageView(image: image, title: entry.title)
                .frame(maxWidth: .infinity)
                .frame(height: max(150, height * 0.48))
                .background(Palette.paper)
                .overlay(Rectangle().stroke(Palette.rule, lineWidth: 1))
                .clipped()
        } else {
            ImageFailureView()
                .frame(height: max(150, height * 0.48))
        }
    }
}

// MARK: - 지난 전시실의 뽑기 입구

struct CardDrawEntry: View {
    let count: Int
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 16) {
                deckGlyph
                    .frame(width: 54, height: 62)

                VStack(alignment: .leading, spacing: 5) {
                    Text("한 장 뽑기")
                        .font(Typography.serif(14))
                        .tracking(1.2)
                        .foregroundStyle(Palette.ink)
                    Text(count > 0 ? "겹쳐 둔 지난 작품 \(count)점 중 한 점을 무작위로." : "작품이 쌓이면 카드를 뽑을 수 있어요.")
                        .font(Typography.serif(10.5))
                        .lineSpacing(4)
                        .foregroundStyle(Palette.inkMuted)
                        .multilineTextAlignment(.leading)
                }

                Spacer(minLength: 0)

                Image(systemName: "arrow.right")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Palette.bronzeDeep)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity)
            .background(Palette.paperLight)
            .overlay(Rectangle().stroke(Palette.rule, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(count == 0)
        .opacity(count == 0 ? 0.6 : 1)
        .accessibilityLabel("한 장 뽑기. 겹쳐 둔 지난 작품 \(count)점 중 한 점을 무작위로 뽑습니다")
    }

    private var deckGlyph: some View {
        ZStack {
            ForEach([2, 1, 0], id: \.self) { index in
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(index == 0 ? Palette.hoyCard : Color(hex: 0xEFE6D6))
                    .overlay(
                        RoundedRectangle(cornerRadius: 2, style: .continuous)
                            .stroke(Palette.hoyCardRule.opacity(0.25), lineWidth: 1)
                    )
                    .frame(width: 40, height: 54)
                    .rotationEffect(.degrees(Double(index) * -5))
                    .offset(x: CGFloat(index) * -4, y: CGFloat(index) * 2)
            }
            Rectangle()
                .fill(Palette.hoyTape)
                .frame(width: 20, height: 5)
                .offset(y: -22)
                .rotationEffect(.degrees(-3))
        }
    }
}
