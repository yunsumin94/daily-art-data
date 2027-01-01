//
//  ContentView.swift
//  하루 한 점 (Daily Masterpiece) — 감상 화면
//
//  Scriptable 판(WebView HTML)의 뮤지엄 페이퍼 화면을 SwiftUI 로 옮겼습니다.
//   · 마스트헤드 · 태그라인 · 원격 실패 안내
//   · 오늘의 카드 뽑기(CardDeckReveal) → 액자/문학 페이지 · 명판 · 라이트박스
//   · 내 서랍 · 지난 전시실(전체/내 서랍) · 한 장 뽑기 시트
//   · 에디토리얼 · 사실 · 작품 정보 · 출처
//   · 콜로폰의 '정보 · 출처 원칙' 시트 (InfoSheetView)
//

import SwiftUI
import Foundation

private enum AnchorID {
    static let top = "page-top"
    static let past = "past-room"
}

/// 푸터 문구 (2026-12-23 데일리 디벨롭 제안 2) — 시즌 번호를 문구에 박지 않습니다.
/// 시즌 2 30점을 이어 붙이면 1/31 은 데이터의 마지막 항목(`index == total - 1`)이라
/// 시즌 번호를 박은 문구는 그날 오기됩니다. `season` 필드 없이 데이터 끝을 '이번 시즌'으로만 표시합니다.
///
/// 2026-12-31 제안 1 ⓐ — 화면 아래 한 줄을 순수 함수(`note`)로 꺼내 고정 KST 시각 경계 테스트
/// (`SeasonOpeningTests`)가 같은 문구를 검증합니다. `footerNote` 가 이 함수를 그대로 씁니다.
enum FooterCopy {
    static let lastDay = "이번 시즌의 마지막 작품이에요 · 지난 전시실에서 다시 만나요"
    static let nextDay = "내일 00:00, 새 작품이 도착해요"
    static let pending = "새 작품이 도착하면 다시 열어 주세요"

    /// 지금 화면의 푸터 한 줄 — `resolved` 가 정한 상태만 봅니다.
    static func note(isPast: Bool, isPending: Bool, index: Int, total: Int, shownDay: String) -> String {
        if isPast { return "지난 전시 · \(KST.shortDateLabel(shownDay))" }
        if isPending { return pending }
        if index == total - 1 { return lastDay }
        return nextDay
    }
}

struct ContentView: View {
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var model: DailyArtModel
    @EnvironmentObject private var notifications: NotificationPermission
    @Environment(\.scenePhase) private var scenePhase

    @State private var lightboxItem: LightboxItem?
    @State private var showsInfo = false
    /// 정보 시트에서 처음 보여 줄 자리 — 위젯 안내에서 열면 '홈 화면 위젯' 절로 바로 갑니다.
    @State private var infoSection: InfoSheetSection = .top

    var body: some View {
        ZStack {
            PaperBackground()
                .ignoresSafeArea()

            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        page
                    }
                    .padding(.horizontal, 26)
                    .padding(.bottom, 56)
                    .frame(maxWidth: 640)
                    .frame(maxWidth: .infinity)
                }
                .scrollIndicators(.hidden)
                .onChange(of: router.route) { _, newValue in
                    withAnimation(.easeInOut(duration: 0.28)) {
                        if case .past = newValue {
                            proxy.scrollTo(AnchorID.past, anchor: .top)
                        } else {
                            proxy.scrollTo(AnchorID.top, anchor: .top)
                        }
                    }
                }
            }
        }
        .preferredColorScheme(.light)
        .fullScreenCover(item: $lightboxItem) { item in
            ArtworkLightbox(item: item)
        }
        .sheet(isPresented: $showsInfo) {
            InfoSheetView(initialSection: infoSection)
                .environmentObject(notifications)
                .environmentObject(model)
                .presentationDetents([.large, .medium])
                .presentationDragIndicator(.visible)
        }
        .task {
            NotificationScheduler.bind(router: router)
            await model.load()
            // 12/13 합의 ① ⓑ — 앱을 켜자마자 권한을 묻지 않습니다.
            // 첫 카드를 뽑은 직후(오늘의 작품 아래)에서만 맥락에 맞춰 제안하고,
            // 이미 허용된 경우에만 조용히 07:30 예약을 맞춰 둡니다.
            await notifications.refresh()
            await NotificationScheduler.reschedule(for: model.dataset)
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task {
                await model.refreshIfNeeded()
                // 설정 앱에서 알림을 켜고 돌아온 경우에도 상태를 다시 읽습니다.
                await notifications.refresh()
                await NotificationScheduler.reschedule(for: model.dataset)
            }
        }
    }

    @ViewBuilder
    private var page: some View {
        if let resolved = model.resolved(for: router.route) {
            MuseumPage(
                resolved: resolved,
                lightboxItem: $lightboxItem,
                onOpenInfo: {
                    infoSection = .top
                    showsInfo = true
                },
                onOpenWidgetGuide: {
                    infoSection = .widgets
                    showsInfo = true
                }
            )
        } else {
            VStack(spacing: 14) {
                Text("하루 한 점")
                    .font(Typography.serif(20))
                    .tracking(4)
                    .foregroundStyle(Palette.ink)
                Text("작품 데이터를 불러오는 중이에요.")
                    .font(Typography.serif(12))
                    .foregroundStyle(Palette.inkMuted)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 140)
        }
    }
}

// MARK: - 한 페이지

private struct MuseumPage: View {
    let resolved: ResolvedEntry
    @Binding var lightboxItem: LightboxItem?
    let onOpenInfo: () -> Void
    /// 위젯 안내에서 '홈 화면 위젯' 절을 펼친 정보 시트를 엽니다. (12/17 데일리 디벨롭 제안 2)
    let onOpenWidgetGuide: () -> Void

    @EnvironmentObject private var model: DailyArtModel
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var notifications: NotificationPermission
    @State private var showsDraw = false

    /// 첫 카드가 공개된 뒤 알림을 제안하는 카드 (12/13 합의 ① ⓑ)
    @State private var promptRevealed = false
    @State private var promptDismissed = false
    @State private var promptConfirmed = false
    @State private var promptBusy = false

    /// 홈 화면 위젯 안내 (12/17 데일리 디벨롭 제안 2) — 위젯이 확인되지 않았을 때 한 번만.
    @State private var widgetGuideRevealed = false

    /// 작품 정보 표의 라벨 열 — 글자 크기 설정(Dynamic Type)에 따라 넓어집니다.
    @ScaledMetric(relativeTo: .caption) private var catalogueLabelWidth: CGFloat = 84

    private var entry: ArtworkEntry { resolved.entry }
    private var isPast: Bool { resolved.isPast }
    private var isPending: Bool { !resolved.exact && !resolved.isPast }

    private var filter: PastFilter {
        switch router.route {
        case .past(let value): return value
        case .day(_, let value): return value
        case .today: return .all
        }
    }

    private var dateText: String {
        if isPast, let date = KST.date(from: resolved.shownDay) {
            return KST.fullDateLabel(date)
        }
        return KST.fullDateLabel(Date())
    }

    private var genreCaps: String {
        "\(entry.genre.englishLabel.uppercased()) · \(entry.genreLabel)"
    }

    private var pastCount: Int { model.pastItems.count }
    private var drawerFavoriteCount: Int { model.favoriteCount(in: model.drawerItems) }
    private var hasRoom: Bool { pastCount > 0 || drawerFavoriteCount > 0 }

    /// 지금 이 자리에 알림 제안을 보여 줄지 — 카드를 뽑은 뒤에만, 오늘 작품에서만.
    /// 2027-01-01 제안 2 ⓐ — 데이터 마지막 날(내일 작품이 없는 날)에는 카드를 숨깁니다.
    /// 판정은 `NotificationPromptPolicy` 순수 함수가 하고, 테스트(`SeasonOpeningTests`)가 같은 함수를 봅니다.
    @MainActor
    private var notificationPromptMode: NotificationPromptCard.Mode? {
        NotificationPromptPolicy.mode(
            isPast: isPast,
            isPending: isPending,
            isLastDay: NotificationPromptPolicy.isLastDay(index: resolved.index, total: resolved.total),
            promptRevealed: promptRevealed,
            promptDismissed: promptDismissed,
            promptConfirmed: promptConfirmed,
            hasDrawn: model.hasDrawn(resolved.shownDay),
            canAsk: notifications.status == .notDetermined,
            isDenied: notifications.status == .denied
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            masthead

            if model.remoteFailed {
                Text("최신 작품을 불러오지 못해 저장된 내용을 보여드립니다.")
                    .font(Typography.sans(9.5))
                    .lineSpacing(6)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Palette.footnoteGray)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 40)
                    .padding(.top, 14)
            }

            if isPending { noticeCard }

            if isPast { backToToday }

            plate

            if let mode = notificationPromptMode {
                NotificationPromptCard(
                    mode: mode,
                    isBusy: promptBusy,
                    onAllow: { enableNotifications() },
                    onOpenSettings: { notifications.openSettings() },
                    onLater: { dismissNotificationPrompt() }
                )
                .padding(.top, 20)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }

            if widgetGuideRevealed {
                WidgetGuidePrompt(
                    onOpenGuide: {
                        dismissWidgetGuide()
                        onOpenWidgetGuide()
                    },
                    onDismiss: { dismissWidgetGuide() }
                )
                .padding(.top, 12)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }

            FavoriteRow(
                day: resolved.shownDay,
                isOn: model.isFavorite(resolved.shownDay)
            ) {
                model.toggleFavorite(resolved.shownDay)
            }
            .padding(.top, 18)

            if !isPast && hasRoom {
                HStack(spacing: 20) {
                    Button {
                        router.route = .past(filter == .favorites ? .favorites : .all)
                    } label: {
                        Text("지난 전시실 →")
                            .font(Typography.sans(10.5))
                            .tracking(0.5)
                            .foregroundStyle(Palette.bronzeDeep)
                            .underline(true, color: Palette.bronzeDeep.opacity(0.35))
                    }
                    .buttonStyle(.plain)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 18)
            }

            // 앱의 메인 인터랙션 — 뽑은 카드 아래에서도 바로 한 장 더 뽑을 수 있게.
            if pastCount > 0 {
                CardDrawEntry(count: pastCount) {
                    showsDraw = true
                }
                .padding(.top, 20)
            }

            curatorNote
            factSheet
            catalogue
            sources
            footer

            PastRoomSection(currentDay: resolved.shownDay, filter: filter)
        }
        .fullScreenCover(isPresented: $showsDraw) {
            CardDrawSheet()
                .environmentObject(model)
                .environmentObject(router)
        }
        .onAppear {
            revealNotificationPrompt(afterMilliseconds: 380)
            // 위젯 안내는 알림 제안보다 뒤에, 더 조용하게 한 번만 확인합니다.
            revealWidgetGuide(afterMilliseconds: 900)
        }
        .onChange(of: model.hasDrawn(resolved.shownDay)) { _, drawn in
            if drawn {
                // 카드가 날아가 작품이 드러난 뒤에 한 박자 쉬고 제안합니다.
                revealNotificationPrompt(afterMilliseconds: 640)
                revealWidgetGuide(afterMilliseconds: 1200)
            } else {
                promptRevealed = false
            }
        }
        .onChange(of: notificationPromptMode) { _, mode in
            // 알림 제안이 접힌 뒤에 위젯 안내를 조용히 한 번 확인합니다 — 두 안내가 겹치지 않게.
            if mode == nil {
                revealWidgetGuide(afterMilliseconds: 900)
            }
        }
    }

    // MARK: - 알림 제안 (12/13 합의 ① ⓑ)

    @MainActor
    private func revealNotificationPrompt(afterMilliseconds delay: Int) {
        guard model.hasDrawn(resolved.shownDay), !promptRevealed else { return }
        Task {
            if delay > 0 {
                try? await Task.sleep(for: .milliseconds(delay))
            }
            guard model.hasDrawn(resolved.shownDay), !promptRevealed, !promptDismissed else { return }
            withAnimation(.easeOut(duration: 0.32)) {
                promptRevealed = true
            }
        }
    }

    /// '알림 받기' — 이용자가 직접 누른 이 순간에만 시스템 다이얼로그가 뜹니다.
    /// 허용되면 07:30 예약을 맞추고 짧게 확인한 뒤 닫히고,
    /// 거부되면 상태가 .denied 로 바뀌어 같은 자리가 '설정에서 알림 켜기'로 바뀝니다.
    @MainActor
    private func enableNotifications() {
        guard !promptBusy else { return }
        promptBusy = true
        Task {
            let granted = await notifications.request()
            promptBusy = false
            guard granted else { return }
            withAnimation(.easeOut(duration: 0.25)) {
                promptConfirmed = true
            }
            await NotificationScheduler.reschedule(for: model.dataset)
            try? await Task.sleep(for: .seconds(2.6))
            withAnimation(.easeOut(duration: 0.35)) {
                promptConfirmed = false
                promptDismissed = true
            }
        }
    }

    /// '나중에' — 이번 세션(오늘 안내)은 접어 둡니다. 다시 열어도 조용합니다.
    @MainActor
    private func dismissNotificationPrompt() {
        withAnimation(.easeOut(duration: 0.28)) {
            promptDismissed = true
        }
    }

    // MARK: - 홈 화면 위젯 안내 (12/17 데일리 디벨롭 제안 2 · GPT 리뷰 반영)

    /// 첫 카드를 뽑아 작품을 만난 자리에서, **위젯이 확인되지 않았고 안내한 적이 없을 때만** 한 번.
    /// 빈 배열은 '미설치'로 단정하지 않고 부드럽게 권하며(WidgetGuidePrompt),
    /// 조회 자체가 실패하면(`.unknown`) 아무것도 단정하지 않고 조용히 넘어갑니다.
    @MainActor
    private func revealWidgetGuide(afterMilliseconds delay: Int) {
        guard !isPast, !isPending, !widgetGuideRevealed else { return }
        // 알림 제안이 아직 화면에 있으면 겹치지 않도록 기다립니다(접히면 onChange 가 다시 부릅니다).
        guard notificationPromptMode == nil else { return }
        guard model.hasDrawn(resolved.shownDay), !WidgetGuide.alreadyShown else { return }
        Task {
            if delay > 0 {
                try? await Task.sleep(for: .milliseconds(delay))
            }
            guard model.hasDrawn(resolved.shownDay), !widgetGuideRevealed, !WidgetGuide.alreadyShown else { return }
            let presence = await WidgetGuide.presence()
            guard WidgetGuideDecision.shouldOffer(presence: presence, alreadyShown: WidgetGuide.alreadyShown) else { return }
            withAnimation(.easeOut(duration: 0.32)) {
                widgetGuideRevealed = true
            }
        }
    }

    /// 두 버튼([위젯 추가하는 방법]·[괜찮아요]) 모두 이 자리를 지나며 닫힙니다. 다시 띄우지 않습니다.
    @MainActor
    private func dismissWidgetGuide() {
        WidgetGuide.markShown()
        withAnimation(.easeOut(duration: 0.26)) {
            widgetGuideRevealed = false
        }
    }

    // MARK: 마스트헤드

    private var masthead: some View {
        VStack(spacing: 0) {
            Text("하루 한 점")
                .font(Typography.serif(15))
                .tracking(3.9)
                .foregroundStyle(Palette.ink)
                .padding(.leading, 3.9)

            Text("DAILY MASTERPIECE")
                .font(Typography.serif(7.5))
                .tracking(1.6)
                .foregroundStyle(Palette.bronzeDeep)
                .padding(.top, 8)

            Text("매일 한 점. 회화도 사진도, 문학도.")
                .font(Typography.serif(11.5))
                .lineSpacing(4)
                .multilineTextAlignment(.center)
                .foregroundStyle(Palette.inkSoft)
                .padding(.top, 12)

            VStack(spacing: 11) {
                Rectangle()
                    .fill(Palette.rule)
                    .frame(height: 1)
                // Dynamic Type — 큰 글자에서는 장르 캡스와 날짜가 한 줄에 안 들어가므로
                // 잘리지 않고 두 줄로 내려앉습니다. (12/17 데일리 디벨롭 · 접근성 ②)
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 16) {
                        genresLabel
                        Spacer(minLength: 0)
                        dateLabel
                    }
                    VStack(alignment: .leading, spacing: 5) {
                        genresLabel
                        dateLabel
                    }
                }
            }
            .padding(.top, 18)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 64)
        .id(AnchorID.top)
    }

    private var genresLabel: some View {
        Text(genreCaps)
            .font(Typography.sans(9))
            .tracking(1.3)
            .foregroundStyle(Palette.metaGray)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var dateLabel: some View {
        Text(dateText)
            .font(Typography.serif(10.5))
            .tracking(0.6)
            .foregroundStyle(Color(hex: 0x3F3B33))
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: 준비 중 안내

    private var noticeCard: some View {
        VStack(spacing: 8) {
            Text("오늘 작품 준비 중")
                .font(Typography.serif(12))
                .tracking(1.7)
                .foregroundStyle(Palette.bronzeDeep)
            Text(
                resolved.status == .before
                    ? "전시가 곧 시작됩니다. 첫 작품을 먼저 보여드릴게요."
                    : "새 작품이 도착하면 이 자리에서 만나요. 지금은 가장 최근 전시 작품을 보여드립니다."
            )
            .font(Typography.serif(12))
            .lineSpacing(6)
            .multilineTextAlignment(.center)
            .foregroundStyle(Palette.inkSoft)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 18)
        .frame(maxWidth: .infinity)
        .background(Palette.paperLight)
        .overlay(Rectangle().stroke(Palette.rule, lineWidth: 1))
        .padding(.top, 26)
    }

    private var backToToday: some View {
        Button {
            router.route = .today
        } label: {
            Text("← 오늘의 작품으로")
                .font(Typography.sans(10.5))
                .tracking(0.5)
                .foregroundStyle(Palette.bronzeDeep)
                .underline(true, color: Palette.bronzeDeep.opacity(0.35))
        }
        .buttonStyle(.plain)
        .padding(.top, 22)
    }

    // MARK: 카드 뽑기 · 액자

    private var plate: some View {
        CardDeckReveal(
            genreLabel: entry.genreLabel,
            dateText: dateText,
            message: isPending ? "오늘의 작품을\n준비하고 있어요" : entry.genre.arrivalMain,
            stackCount: pastCount + 1,
            initiallyDrawn: isPast || model.hasDrawn(resolved.shownDay),
            onDraw: { model.markDrawn(resolved.shownDay) }
        ) {
            if entry.isLiterature {
                LiteraturePageView(entry: entry, number: resolved.artworkNumber, total: resolved.total)
            } else {
                FramedPlateView(entry: entry, number: resolved.artworkNumber, total: resolved.total) { image in
                    lightboxItem = LightboxItem(title: entry.title, image: image)
                }
            }
        }
        .id(resolved.shownDay + (isPast ? "-past" : "-today"))
        .padding(.top, 26)
    }

    // MARK: 에디토리얼

    private var curatorNote: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHead(english: "Curator's Note", korean: "1분 스토리")

            if let headline = entry.story.headline, !headline.isEmpty {
                Text(headline)
                    .font(Typography.serif(27))
                    .lineSpacing(6)
                    .foregroundStyle(Palette.ink)
                    .padding(.top, 22)
            }

            Text(entry.story.body)
                .font(Typography.serif(15.5))
                .lineSpacing(13)
                .foregroundStyle(Color(hex: 0x2C2822))
                .padding(.top, 16)

            Text("글 · \(entry.story.author ?? "피클")")
                .font(Typography.serif(9.5))
                .tracking(1)
                .foregroundStyle(Palette.inkMuted)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.top, 16)
        }
        .padding(.top, 46)
    }

    @ViewBuilder
    private var factSheet: some View {
        if let facts = entry.story.facts, !facts.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                SectionHead(english: "Fact Sheet", korean: "사실")
                Text(facts)
                    .font(Typography.serif(13))
                    .lineSpacing(10)
                    .foregroundStyle(Palette.inkSoft)
                    .padding(.top, 18)
            }
            .padding(.top, 46)
        }
    }

    @ViewBuilder
    private var catalogue: some View {
        let rows = entry.catalogueRows
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                SectionHead(english: "Catalogue", korean: "작품 정보")
                VStack(spacing: 0) {
                    ForEach(rows.indices, id: \.self) { index in
                        let row = rows[index]
                        HStack(alignment: .top, spacing: 16) {
                            Text(row.label)
                                .font(Typography.sans(9))
                                .tracking(0.9)
                                .foregroundStyle(Palette.inkMuted)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(width: catalogueLabelWidth, alignment: .leading)
                            Text(row.value)
                                .font(Typography.serif(11.5))
                                .lineSpacing(4)
                                .foregroundStyle(Color(hex: 0x3F3B33))
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.vertical, 9)
                        .overlay(alignment: .bottom) {
                            Rectangle()
                                .fill(Color(hex: 0x1C1B18).opacity(0.10))
                                .frame(height: 1)
                        }
                    }
                }
                .padding(.top, 8)
            }
            .padding(.top, 46)
        }
    }

    private var sources: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHead(english: "Sources", korean: "출처 · 라이선스")

            if let references = entry.story.references, !references.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(references) { reference in
                        // 원격 데이터의 링크는 https 정책을 통과할 때만 엽니다.
                        // (file:·tel:·커스텀 스킴은 링크 없이 라벨만 보여 줍니다)
                        if let url = URLLinkPolicy.safeHTTPS(reference.url) {
                            Link(destination: url) {
                                Text(reference.label)
                                    .font(Typography.serif(11.5))
                                    .foregroundStyle(Palette.inkSoft)
                                    .underline(true, color: Palette.ink.opacity(0.25))
                                    .multilineTextAlignment(.leading)
                            }
                        } else {
                            Text(reference.label)
                                .font(Typography.serif(11.5))
                                .foregroundStyle(Palette.inkSoft)
                        }
                    }
                }
                .padding(.top, 18)
            }

            Text(licenseText)
                .font(Typography.sans(9.5))
                .lineSpacing(6)
                .foregroundStyle(Palette.inkMuted)
                .padding(.top, 18)
        }
        .padding(.top, 46)
    }

    private var licenseText: String {
        var parts: [String] = []
        if let provider = entry.source?.provider, !provider.isEmpty { parts.append(provider) }
        if let license = entry.source?.license, !license.isEmpty { parts.append(license) }
        var text = parts.joined(separator: " · ")
        if let credit = entry.image?.credit, !credit.isEmpty {
            text += text.isEmpty ? credit : "\n" + credit
        }
        return text
    }

    // MARK: 푸터

    private var footerNote: String {
        FooterCopy.note(
            isPast: isPast,
            isPending: isPending,
            index: resolved.index,
            total: resolved.total,
            shownDay: resolved.shownDay
        )
    }

    private var footer: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(Palette.rule)
                .frame(height: 1)

            Text(footerNote)
                .font(Typography.serif(11))
                .tracking(0.9)
                .multilineTextAlignment(.center)
                .foregroundStyle(Palette.inkMuted)
                .padding(.top, 18)

            Text("NO. \(String(format: "%02d", resolved.index + 1)) — \(String(format: "%02d", resolved.total))")
                .font(Typography.serif(8.5))
                .tracking(1.8)
                .foregroundStyle(Palette.footnoteGray)
                .padding(.top, 12)

            // 콜로폰 — 작품별 출처 표기는 그대로 두고, 그 원칙을 한 장으로 모아 엽니다.
            Button(action: onOpenInfo) {
                HStack(spacing: 5) {
                    Image(systemName: "info.circle")
                        .font(.system(size: 9, weight: .regular))
                    Text("정보 · 출처 원칙")
                        .font(Typography.sans(9.5))
                        .tracking(0.6)
                        .underline(true, color: Palette.inkMuted.opacity(0.3))
                }
                .foregroundStyle(Palette.inkMuted)
                .padding(.vertical, 6)
            }
            .buttonStyle(.plain)
            .padding(.top, 10)
            .accessibilityLabel("정보 및 출처 원칙 열기")

            if isPast {
                stepNavigation
                    .padding(.top, 20)
            }

            bottomNavigation
        }
        .padding(.top, 54)
    }

    private var stepNavigation: some View {
        let nav = model.neighbors(of: resolved.shownDay)
        return HStack(spacing: 16) {
            if let previous = nav.prev {
                navLink("← \(KST.monthDayLabel(previous))") {
                    router.route = .day(previous, filter)
                }
            } else {
                Spacer(minLength: 0)
            }
            Spacer(minLength: 0)
            if let next = nav.next {
                navLink("\(KST.monthDayLabel(next)) →") {
                    router.route = .day(next, filter)
                }
            } else {
                Spacer(minLength: 0)
            }
        }
    }

    @ViewBuilder
    private var bottomNavigation: some View {
        if isPast {
            navLink("지난 전시실로 돌아가기") {
                router.route = .past(filter)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.top, 22)
        } else if filter == .favorites && hasRoom {
            navLink("내 서랍으로 돌아가기") {
                router.route = .past(.favorites)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.top, 22)
        }
    }

    private func navLink(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(Typography.sans(10.5))
                .tracking(0.5)
                .foregroundStyle(Palette.bronzeDeep)
                .underline(true, color: Palette.bronzeDeep.opacity(0.35))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 배경

struct PaperBackground: View {
    var body: some View {
        RadialGradient(
            colors: [Color(hex: 0xF5F2EA), Color(hex: 0xEDE8DE), Color(hex: 0xE2DDD2)],
            center: UnitPoint(x: 0.5, y: -0.12),
            startRadius: 0,
            endRadius: 780
        )
    }
}

// MARK: - 섹션 헤더

private struct SectionHead: View {
    let english: String
    let korean: String

    var body: some View {
        VStack(spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 18) {
                Text(english.uppercased())
                    .font(Typography.serif(9.5))
                    .tracking(1.7)
                    .foregroundStyle(Palette.bronzeDeep)
                Spacer(minLength: 0)
                Text(korean)
                    .font(Typography.sans(9))
                    .tracking(1.1)
                    .foregroundStyle(Palette.inkMuted)
                    .multilineTextAlignment(.trailing)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Rectangle()
                .fill(Palette.rule)
                .frame(height: 1)
        }
    }
}

// MARK: - 액자

private struct FramedPlateView: View {
    let entry: ArtworkEntry
    /// 공유문의 `NO. X — Y` 에 쓰는 작품 번호(1부터)와 전체 점수.
    let number: Int
    let total: Int
    let onOpenImage: (UIImage) -> Void

    /// 공유문 — 화면과 분리된 순수 함수가 만듭니다. (`Shared/ArtworkShareText.swift`)
    private var shareText: String {
        ArtworkShareText.text(for: entry, number: number, total: total)
    }

    private var frameGradient: LinearGradient {
        LinearGradient(
            colors: [Color(hex: 0x463C2E), Color(hex: 0x332A1E), Color(hex: 0x403628)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            mat
                .padding(2)
                .background(Color(hex: 0x221C13))
                .overlay(Rectangle().stroke(Color(hex: 0xC4A46C).opacity(0.5), lineWidth: 1))
                .padding(7)
                .background(frameGradient)
                .overlay(Rectangle().stroke(Color.white.opacity(0.06), lineWidth: 1))
                .shadow(color: Color(hex: 0x1C1B18).opacity(0.28), radius: 22, x: 0, y: 16)

            PlacardView(entry: entry)

            // 명판 아래 — 문학 지면과 같은 자리·같은 모양의 공유 버튼. (12/19 데일리 디벨롭 제안 1)
            ArtworkShareRow(text: shareText)
        }
    }

    private var mat: some View {
        ZStack {
            LinearGradient(
                colors: [Color(hex: 0xFBF8F1), Color(hex: 0xF3EEE3)],
                startPoint: .top,
                endPoint: .bottom
            )

            Group {
                if let image = entry.image {
                    ArtworkImageView(
                        image: image,
                        title: entry.title,
                        onOpen: onOpenImage,
                        onLoaded: { loaded in
                            // 오늘의 카드를 이미 뽑은 날이면 위젯 프리뷰를 저장합니다. (2026-12-26)
                            WidgetPreviewSync.cacheIfOpened(day: entry.day, genre: entry.genre, image: loaded)
                        }
                    )
                } else {
                    ImageFailureView()
                }
            }
            .padding(EdgeInsets(top: 20, leading: 20, bottom: 22, trailing: 20))
        }
        .overlay(
            Rectangle()
                .stroke(Color(hex: 0x1C1B18).opacity(0.16), lineWidth: 1)
                .padding(EdgeInsets(top: 20, leading: 20, bottom: 22, trailing: 20))
                .allowsHitTesting(false)
        )
        .frame(minHeight: 240)
    }
}

// MARK: - 문학 페이지

/// 문학 지면의 두 벌 — 원문과 한국어 옮김. (12/18 데일리 디벨롭 제안 1)
///  번역(`translation_excerpt`)이 없는 작품(서시·진달래꽃·동백꽃)에서는 선택지를 아예 그리지 않습니다.
private enum LiteratureSegment: String, CaseIterable {
    case original
    case translation

    var title: String {
        switch self {
        case .original: return "원문"
        case .translation: return "한국어 옮김"
        }
    }
}

private struct LiteraturePageView: View {
    let entry: ArtworkEntry
    /// 공유문의 `NO. X — Y` 에 쓰는 작품 번호(1부터)와 전체 점수.
    let number: Int
    let total: Int

    /// 지금 펼쳐 둔 쪽 — 기본은 원문입니다.
    @State private var segment: LiteratureSegment = .original

    private var excerpt: String {
        (entry.extras?.textExcerpt ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var translation: String {
        (entry.extras?.translationExcerpt ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 한국어 옮김이 있는 작품에만 세그먼트를 보여 줍니다.
    private var hasTranslation: Bool { !translation.isEmpty }

    /// 본문 제목 — `extras.excerpt_label` 이 있으면 그것(예: `동백꽃 발췌`), 없으면 `원문 · 원제`,
    /// 원제도 없으면 중립적인 `본문`. (12/21 제안 1 — 예전 기본값은 모든 문학을 시로 단정했음)
    private var excerptLabel: String { entry.excerptHeading }

    /// 공유문 — 화면과 분리된 순수 함수가 만듭니다. (`Shared/ArtworkShareText.swift`)
    private var shareText: String {
        ArtworkShareText.text(for: entry, number: number, total: total)
    }

    var body: some View {
        VStack(spacing: 0) {
            page
            PlacardView(entry: entry)
            shareRow
        }
    }

    private var page: some View {
        VStack(spacing: 0) {
            if hasTranslation {
                segmentControl
            }

            if segment == .original {
                originalBlock
            } else {
                translationBlock
            }
        }
        .padding(EdgeInsets(top: 50, leading: 32, bottom: 44, trailing: 32))
        .frame(maxWidth: .infinity)
        .background(Palette.paperLight)
        .overlay(Rectangle().stroke(Palette.rule, lineWidth: 1))
        .overlay(
            Rectangle()
                .stroke(Color(hex: 0x1C1B18).opacity(0.10), lineWidth: 1)
                .padding(9)
                .allowsHitTesting(false)
        )
        .shadow(color: Color(hex: 0x1C1B18).opacity(0.2), radius: 28, x: 0, y: 18)
    }

    // MARK: 원문 | 한국어 옮김

    private var segmentControl: some View {
        HStack(spacing: 16) {
            segmentButton(.original)
            Rectangle()
                .fill(Palette.ink.opacity(0.18))
                .frame(width: 1, height: 11)
            segmentButton(.translation)
        }
        .padding(.bottom, 30)
    }

    /// 화면 키우기(Dynamic Type)에서도 두 낱말이 눌리지 않도록 좌우 여백을 두고,
    /// 지금 펼친 쪽은 밑줄·진한 잉크·`.isSelected` 로 함께 알립니다.
    private func segmentButton(_ value: LiteratureSegment) -> some View {
        let isOn = segment == value
        return Button {
            withAnimation(.easeInOut(duration: 0.18)) {
                segment = value
            }
        } label: {
            Text(value.title)
                .font(Typography.serif(10))
                .tracking(1.2)
                .foregroundStyle(isOn ? Palette.ink : Palette.inkMuted)
                .underline(isOn, color: Palette.bronze.opacity(0.55))
                .padding(.vertical, 6)
                .padding(.horizontal, 2)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(segmentTraits(isOn))
        .accessibilityLabel("\(value.title) 보기")
    }

    private func segmentTraits(_ isOn: Bool) -> AccessibilityTraits {
        isOn ? [.isSelected] : []
    }

    // MARK: 본문

    @ViewBuilder
    private var originalBlock: some View {
        if !excerpt.isEmpty {
            Text(excerptLabel)
                .font(Typography.serif(9.5))
                .tracking(1.7)
                .foregroundStyle(Palette.bronzeDeep)

            Rectangle()
                .fill(Palette.bronze.opacity(0.45))
                .frame(width: 40, height: 1)
                .padding(.top, 14)

            // 길게 눌러 복사·번역·낭독할 수 있게 글자를 선택 가능하게 둡니다. (제안 1)
            Text(excerpt)
                .font(Typography.serif(16))
                .lineSpacing(18)
                .multilineTextAlignment(.center)
                .foregroundStyle(Color(hex: 0x241F19))
                .textSelection(.enabled)
                .padding(.top, 28)

            if let note = entry.extras?.textNote, !note.isEmpty {
                Text(note)
                    .font(Typography.sans(10))
                    .lineSpacing(6)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Palette.inkMuted)
                    .textSelection(.enabled)
                    .padding(.top, 22)
            }
        }

        // 옮김이 없는 작품은 예전처럼 옮긴이 표기만 아래에 남깁니다.
        if !hasTranslation, let translator = entry.extras?.translator, !translator.isEmpty {
            Text(translator)
                .font(Typography.serif(9.5))
                .tracking(1.4)
                .foregroundStyle(Color(hex: 0x7A6444))
                .padding(.top, 16)
        }
    }

    @ViewBuilder
    private var translationBlock: some View {
        Text("한국어 옮김")
            .font(Typography.serif(9.5))
            .tracking(1.7)
            .foregroundStyle(Palette.bronzeDeep)

        Rectangle()
            .fill(Palette.bronze.opacity(0.45))
            .frame(width: 40, height: 1)
            .padding(.top, 14)

        Text(translation)
            .font(Typography.serif(16))
            .lineSpacing(18)
            .multilineTextAlignment(.center)
            .foregroundStyle(Color(hex: 0x241F19))
            .textSelection(.enabled)
            .padding(.top, 28)

        if let translator = entry.extras?.translator, !translator.isEmpty {
            Text(translator)
                .font(Typography.serif(9.5))
                .tracking(1.4)
                .foregroundStyle(Color(hex: 0x7A6444))
                .textSelection(.enabled)
                .padding(.top, 16)
        }
    }

    // MARK: 공유

    /// 명판 아래 — 이 작품의 글과 출처를 그대로 보냅니다. (`ShareLink`, iOS 16+)
    private var shareRow: some View {
        ArtworkShareRow(text: shareText)
    }
}

// MARK: - 공유 버튼 (문학 지면 · 액자 공통)

/// 명판 아래 한 줄 — 문학 지면과 비문학 액자가 같은 자리·같은 모양으로 씁니다.
/// 내보내는 글은 `ArtworkShareText` 가 장르에 맞게 만듭니다.
private struct ArtworkShareRow: View {
    let text: String

    var body: some View {
        ShareLink(item: text) {
            HStack(spacing: 6) {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 10, weight: .regular))
                Text("공유")
                    .font(Typography.sans(10.5))
                    .tracking(0.8)
            }
            .foregroundStyle(Palette.bronzeDeep)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(Palette.paperLight)
            .overlay(
                Rectangle()
                    .stroke(Palette.bronze.opacity(0.32), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("이 작품의 글과 출처 공유")
        .padding(.top, 16)
    }
}

// MARK: - 명판

private struct PlacardView: View {
    let entry: ArtworkEntry

    private var rows: [String] { entry.placardMetaRows }

    var body: some View {
        VStack(spacing: 0) {
            Text(entry.title)
                .font(Typography.serif(15.5))
                .lineSpacing(3)
                .multilineTextAlignment(.center)
                .foregroundStyle(Palette.ink)

            Text(entry.creator)
                .font(Typography.serif(11.5))
                .lineSpacing(3)
                .multilineTextAlignment(.center)
                .foregroundStyle(Palette.inkSoft)
                .padding(.top, 5)

            ForEach(rows.indices, id: \.self) { index in
                Text(rows[index])
                    .font(Typography.sans(9.5))
                    .lineSpacing(5)
                    .tracking(0.3)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Palette.metaGray)
                    .padding(.top, index == 0 ? 9 : 3)
            }
        }
        .padding(EdgeInsets(top: 16, leading: 20, bottom: 15, trailing: 20))
        .frame(maxWidth: 320)
        .background(Palette.paperLight)
        .overlay(Rectangle().stroke(Palette.rule, lineWidth: 1))
        .shadow(color: Color(hex: 0x1C1B18).opacity(0.16), radius: 10, x: 0, y: 10)
        .padding(.top, 22)
        .frame(maxWidth: .infinity)
    }
}

// MARK: - 내 서랍 버튼

private struct FavoriteRow: View {
    let day: String
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Image(systemName: isOn ? "star.fill" : "star")
                    .font(.system(size: 11, weight: .regular))
                Text("내 서랍")
                    .font(Typography.serif(11))
                    .tracking(0.9)
            }
            .foregroundStyle(isOn ? Palette.hoyTape : Palette.bronzeDeep)
            .padding(.horizontal, 15)
            .padding(.vertical, 7)
            .background(isOn ? Color(hex: 0xFAF2E8) : Palette.paperLight)
            .overlay(
                Rectangle()
                    .stroke(isOn ? Palette.hoyTape.opacity(0.42) : Palette.bronze.opacity(0.32), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
        .accessibilityLabel(isOn ? "내 서랍에서 빼기" : "내 서랍에 담기")
    }
}

// MARK: - 지난 전시실

private struct PastRoomSection: View {
    let currentDay: String
    let filter: PastFilter

    @EnvironmentObject private var model: DailyArtModel
    @EnvironmentObject private var router: AppRouter
    @State private var showsDraw = false
    /// 지난 전시실 '전체' 목록의 현재 표시 상한 — 30점에서 시작해 '이전 30점 더 보기'마다 30점씩 늘어납니다. (12/19 ㉡)
    @State private var pastDisplayLimit = ArtworkStore.pastRoomLimit

    var body: some View {
        // 한 장 뽑기 풀은 지난 작품 최근 30점 그대로입니다.
        let past = model.pastItems
        // '전체' 목록은 상한 없이 전체를 받아 30점씩 펼쳐 보여 줍니다.
        let allPast = model.allPastItems
        // 내 서랍은 이미 즐겨찾기로 걸러진 목록입니다 (오늘까지 · 상한 없음 · 2026-12-16 ⓐ)
        let drawer = model.drawerItems
        let favorites = model.favorites
        let favoriteCount = drawer.count
        let showAll = !allPast.isEmpty
        let view: PastFilter = showAll ? filter : .favorites
        let shownPastCount = ArtworkStore.pastRoomShownCount(expandedTo: pastDisplayLimit, total: allPast.count)
        let shownPast = Array(allPast.prefix(shownPastCount))
        let loadMoreCount = ArtworkStore.pastRoomLoadMoreCount(total: allPast.count, shown: shownPastCount)
        let shown = view == .favorites ? drawer : shownPast

        VStack(alignment: .leading, spacing: 0) {
            SectionHead(english: "Past Room", korean: "지난 전시실")

            CardDrawEntry(count: past.count) {
                showsDraw = true
            }
            .padding(.top, 16)

            HStack(spacing: 8) {
                if showAll {
                    tabButton("전체 (\(allPast.count))", active: view == .all) {
                        router.route = .past(.all)
                    }
                }
                tabButton("내 서랍 (\(favoriteCount))", active: view == .favorites, star: true) {
                    router.route = .past(.favorites)
                }
            }
            .padding(.top, 16)

            if view == .all {
                Text(ArtworkStore.pastRoomSummaryText(total: allPast.count, shown: shownPastCount))
                    .font(Typography.serif(11.5))
                    .lineSpacing(6)
                    .foregroundStyle(Palette.inkMuted)
                    .padding(.top, 14)
            } else if favoriteCount > 0 {
                Text("내 서랍에 담아 둔 작품 \(favoriteCount)점.")
                    .font(Typography.serif(11.5))
                    .lineSpacing(6)
                    .foregroundStyle(Palette.inkMuted)
                    .padding(.top, 14)
            }

            if shown.isEmpty {
                VStack(alignment: .center, spacing: 4) {
                    Text("아직 내 서랍이 비어 있어요.")
                    Text("작품 화면의 내 서랍 버튼을 눌러 이곳에 모아 보세요.")
                }
                .font(Typography.serif(11.5))
                .multilineTextAlignment(.center)
                .foregroundStyle(Palette.inkMuted)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 22)
                .overlay(alignment: .top) { Rectangle().fill(Color(hex: 0x1C1B18).opacity(0.10)).frame(height: 1) }
                .overlay(alignment: .bottom) { Rectangle().fill(Color(hex: 0x1C1B18).opacity(0.10)).frame(height: 1) }
                .padding(.top, 14)
            } else {
                VStack(spacing: 0) {
                    ForEach(shown) { item in
                        PastRow(
                            item: item,
                            isCurrent: item.day == currentDay,
                            isToday: item.day == model.todayKey,
                            isFavorite: favorites.contains(item.day)
                        ) {
                            router.route = .day(item.day, view)
                        }
                    }
                }
                .padding(.top, 8)

                // 지난 작품이 30점을 넘으면 30점씩 더 펼쳐 봅니다. (12/19 ㉡)
                if view == .all && loadMoreCount > 0 {
                    Button {
                        withAnimation(.easeOut(duration: 0.22)) {
                            pastDisplayLimit = ArtworkStore.pastRoomExpandedCount(
                                current: shownPastCount,
                                total: allPast.count
                            )
                        }
                    } label: {
                        VStack(spacing: 5) {
                            Text("이전 \(loadMoreCount)점 더 보기")
                                .font(Typography.sans(10.5))
                                .tracking(0.5)
                                .foregroundStyle(Palette.bronzeDeep)
                                .underline(true, color: Palette.bronzeDeep.opacity(0.35))
                            Text("\(shownPastCount) / \(allPast.count)점")
                                .font(Typography.serif(9.5))
                                .tracking(0.4)
                                .foregroundStyle(Palette.footnoteGray)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 18)
                        .padding(.bottom, 10)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("이전 \(loadMoreCount)점 더 보기")
                    .accessibilityValue("\(allPast.count)점 중 \(shownPastCount)점 표시 중")
                }
            }
        }
        .padding(.top, 64)
        .id(AnchorID.past)
        .fullScreenCover(isPresented: $showsDraw) {
            CardDrawSheet()
                .environmentObject(model)
                .environmentObject(router)
        }
    }

    private func tabButton(_ title: String, active: Bool, star: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if star {
                    Image(systemName: "star.fill")
                        .font(.system(size: 9))
                }
                Text(title)
                    .font(Typography.sans(10))
                    .tracking(0.6)
            }
            .foregroundStyle(active ? Palette.ink : Palette.inkMuted)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(active ? Palette.paperLight : Color.clear)
            .overlay(
                Rectangle()
                    .stroke(active ? Palette.bronze.opacity(0.42) : Palette.rule, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}

private struct PastRow: View {
    let item: PastItem
    let isCurrent: Bool
    let isToday: Bool
    let isFavorite: Bool
    let action: () -> Void

    /// 날짜·장르 열 — 글자 크기 설정(Dynamic Type)에 따라 함께 넓어집니다.
    @ScaledMetric(relativeTo: .caption) private var dateColumnWidth: CGFloat = 74
    @ScaledMetric(relativeTo: .caption) private var genreColumnWidth: CGFloat = 40

    var body: some View {
        Button(action: action) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(KST.shortDateLabel(item.day))
                    .font(Typography.sans(9.5))
                    .tracking(0.5)
                    .foregroundStyle(Palette.inkMuted)
                    .lineLimit(1)
                    .frame(width: dateColumnWidth, alignment: .leading)

                Text(item.entry.genreLabel)
                    .font(Typography.sans(9))
                    .tracking(0.9)
                    .foregroundStyle(Palette.footnoteGray)
                    .lineLimit(1)
                    .frame(width: genreColumnWidth, alignment: .leading)

                HStack(spacing: 6) {
                    Text(item.entry.title)
                        .font(Typography.serif(13))
                        .lineSpacing(4)
                        .foregroundStyle(isCurrent ? Palette.bronzeDeep : Palette.ink)
                        .multilineTextAlignment(.leading)
                    if isToday {
                        Text("오늘")
                            .font(Typography.sans(8.5))
                            .tracking(1.2)
                            .foregroundStyle(Palette.hoyTape)
                    }
                    if isFavorite {
                        Image(systemName: "star.fill")
                            .font(.system(size: 8))
                            .foregroundStyle(Palette.bronze)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 13)
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(Color(hex: 0x1C1B18).opacity(0.10))
                    .frame(height: 1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
