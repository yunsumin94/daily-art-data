//
//  InfoSheetView.swift
//  하루 한 점 (Daily Masterpiece) — 정보 · 출처 원칙 시트
//
//  앱 하단 콜로폰의 '정보 · 출처 원칙'에서 열리는 안내 시트입니다.
//  (12/11 합의 ② — 작품 권리 확인 원칙, 출처·라이선스 확인 방법, 오류·권리 문의)
//  (12/17 데일리 디벨롭 제안 2 — '홈 화면 위젯' 절 추가, 위젯 안내에서 이 절로 바로 들어옵니다)
//  (12/26 데일리 디벨롭 제안 1 — 시즌 2 대비 CC BY 4.0 라이선스 항목 추가: 출처 표시 · 변경 시 함께 표시)
//
//   · 작품별 '출처 · 라이선스' 표기(ContentView.sources)는 그대로 두고,
//     그 원칙을 한 장으로 모아 보여 주기만 합니다.
//   · 개인 연락처(전화·개인 메일)는 넣지 않습니다 — 문의는 공개 저장소 이슈로 받습니다.
//   · App Store 필수 URL(지원 · 개인정보 처리방침)은 GitHub Pages(docs/) 주소를 씁니다. (12/12 합의 ①)
//   · 앱과 같은 라이트 고정 · 뮤지엄 페이퍼 톤입니다.
//

import SwiftUI

// MARK: - 처음 보여 줄 자리

/// 위젯 안내(`WidgetGuidePrompt`)에서 들어오면 '홈 화면 위젯' 절로 바로 스크롤합니다.
enum InfoSheetSection: Equatable {
    case top
    case widgets
}

private enum InfoSheetAnchor {
    static let widgets = "info-widgets"
}

// MARK: - 시트

struct InfoSheetView: View {
    private let initialSection: InfoSheetSection

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var notifications: NotificationPermission
    @EnvironmentObject private var model: DailyArtModel

    init(initialSection: InfoSheetSection = .top) {
        self.initialSection = initialSection
    }

    private let repositoryURL = URL(string: "https://github.com/yunsumin94/daily-art-data")
    private let issuesURL = URL(string: "https://github.com/yunsumin94/daily-art-data/issues")
    // App Store 필수 URL — GitHub Pages(docs/)로 옮긴 주소를 앱 안에서도 그대로 씁니다.
    private let supportURL = URL(string: "https://yunsumin94.github.io/daily-art-data/")
    private let privacyURL = URL(string: "https://yunsumin94.github.io/daily-art-data/privacy.html")

    var body: some View {
        ZStack(alignment: .topTrailing) {
            PaperBackground()
                .ignoresSafeArea()

            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        header
                        rights
                        sources
                        report
                        widgetSection
                        notificationSection
                        colophon
                    }
                    .padding(.horizontal, 26)
                    .padding(.bottom, 48)
                    .frame(maxWidth: 640)
                    .frame(maxWidth: .infinity)
                }
                .scrollIndicators(.hidden)
                .onAppear { jumpToInitialSection(proxy) }
            }

            closeButton
        }
        .preferredColorScheme(.light)
        .task { await notifications.refresh() }
    }

    /// 위젯 안내에서 들어온 경우에만 '홈 화면 위젯' 절로 내려 줍니다.
    private func jumpToInitialSection(_ proxy: ScrollViewProxy) {
        guard initialSection == .widgets else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) {
            withAnimation(.easeInOut(duration: 0.28)) {
                proxy.scrollTo(InfoSheetAnchor.widgets, anchor: .top)
            }
        }
    }

    // MARK: 머리말

    private var header: some View {
        VStack(spacing: 0) {
            Text("haru han jeom")
                .font(Typography.script(19))
                .foregroundStyle(Palette.hoyMark.opacity(0.9))

            Text("정보 · 출처 원칙")
                .font(Typography.serif(21))
                .tracking(2.4)
                .foregroundStyle(Palette.ink)
                .padding(.top, 12)
                .padding(.leading, 2.4)

            Text("ABOUT & SOURCES")
                .font(Typography.serif(7.5))
                .tracking(1.6)
                .foregroundStyle(Palette.bronzeDeep)
                .padding(.top, 8)

            Text("어떤 작품을 싣고, 무엇을 확인하고,\n어디에 출처를 적는지 모아 두었습니다.")
                .font(Typography.serif(12))
                .lineSpacing(6)
                .multilineTextAlignment(.center)
                .foregroundStyle(Palette.inkSoft)
                .padding(.top, 14)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 30)
        .padding(.bottom, 30)
    }

    // MARK: ① 작품의 권리

    private var rights: some View {
        InfoSection(
            english: "Rights",
            korean: "작품의 권리",
            lead: "하루 한 점은 저작권이 끝났거나 자유롭게 쓸 수 있는 작품만 싣습니다. 원본 작품의 권리와 이미지 파일의 권리를 따로 확인합니다."
        ) {
            InfoPoint(
                label: "원본 작품",
                text: "작가의 보호기간(대개 사후 70년, 국가와 시기에 따라 예외)과 공표 연도를 함께 확인합니다. 퍼블릭 도메인(PD)이 확인된 작품만 싣습니다."
            )
            InfoPoint(
                label: "이미지 파일",
                text: "원본이 퍼블릭 도메인이어도 촬영·스캔한 파일에는 별도 조건이 붙을 수 있습니다. 소장 기관이 공개한 파일의 라이선스를 이미지마다 따로 확인합니다."
            )
            InfoPoint(
                label: "퍼블릭 도메인 · CC0",
                text: "저작권 보호가 끝났거나 권리를 포기한 표기입니다. 조건 없이 쓸 수 있어도 출처는 같은 방식으로 적어 둡니다."
            )
            InfoPoint(
                label: "CC BY 4.0",
                text: "출처 표시(변경 시 함께 표시)가 조건입니다. 출처를 밝히고, 이미지를 바꿨다면 바꾼 사실도 함께 적어야 해서 해당 작품은 작품 상세에 제공처 · 원본 페이지 · 라이선스 링크와 바꾼 내용(예: 원본을 긴 변 1,600px로 축소)을 함께 표기합니다."
            )
            InfoPoint(
                label: "공공누리(KOGL)",
                text: "출처만 표시하면 되는 제1유형만 씁니다. 상업적 이용을 막는 제2유형·제4유형은 무료 앱이라도 쓰지 않고, 변경을 막는 제3유형은 원본을 그대로 둘 때만 씁니다."
            )
            InfoPoint(
                label: "변경 금지 자료",
                text: "자르거나 색을 보정하지 않고 원본 비율 그대로 담습니다. 액자 안에서도 작품을 덧그리지 않습니다."
            )
            InfoPoint(
                label: "확인 기록",
                text: "작가 · 작품명 · 소장처 · 출처 주소 · 라이선스 유형 · 확인 날짜를 작품마다 남겨 두고, 새 작품을 넣을 때 같은 절차를 다시 거칩니다."
            )
        }
    }

    // MARK: ② 출처 · 라이선스 확인 방법

    private var sources: some View {
        InfoSection(
            english: "Sources",
            korean: "출처 · 라이선스 확인",
            lead: "작품마다 어디서 왔는지, 어떤 조건으로 쓰는지 앱 안에서 바로 볼 수 있습니다."
        ) {
            InfoPoint(
                label: "작품 상세의 '출처 · 라이선스'",
                text: "작품 화면 맨 아래에서 제공 기관 · 라이선스 · 이미지 크레딧을 확인할 수 있습니다. 링크를 누르면 그 기관의 원본 페이지가 열립니다."
            )
            InfoPoint(
                label: "명판 정보",
                text: "명판에 적힌 제목 · 작가 · 연도 · 재료 · 소장처는 소장 기관의 기록과 대조해 적습니다. 옮겨 적는 과정에서 생긴 차이는 발견하는 대로 고칩니다."
            )
            InfoPoint(
                label: "작품 데이터",
                text: "작품 목록은 공개 저장소의 daily-art.json 한 파일에서 받습니다. 항목마다 제공 기관과 라이선스(source), 이미지 크레딧(image)이 함께 기록되어 있습니다."
            )
            InfoPoint(
                label: "출처 표기",
                text: "무료로 공개된 자료라도 출처 표기가 조건이면 그대로 적습니다. (The Met Open Access, Cleveland Museum of Art Open Access, Art Institute of Chicago, Wikimedia Commons, Wikisource, 한국저작권위원회 공유마당 등)"
            )
        }
    }

    // MARK: ③ 오류 · 권리 문의

    private var report: some View {
        InfoSection(
            english: "Report",
            korean: "오류 · 권리 문의",
            lead: "작품 정보나 권리 표기가 사실과 다르거나, 권리자가 내려 달라고 요청하면 확인하는 대로 바로잡습니다."
        ) {
            InfoPoint(
                label: "잘못된 점 알리기",
                text: "공개 저장소의 이슈로 알려 주세요. 작품 이름과 화면에서 본 내용을 함께 적어 주시면 더 빨리 찾을 수 있습니다."
            )
            InfoPoint(
                label: "권리 요청",
                text: "권리자의 요청이 확인되면 해당 작품을 내리고 데이터를 고칩니다. 내려간 작품은 지난 전시실에서도 보이지 않게 됩니다."
            )

            if let issuesURL {
                Link(destination: issuesURL) {
                    Text("저장소 이슈 열기 →")
                        .font(Typography.sans(10.5))
                        .tracking(0.5)
                        .foregroundStyle(Palette.bronzeDeep)
                        .underline(true, color: Palette.bronzeDeep.opacity(0.35))
                }
                .padding(.top, 18)
            }

            if let repositoryURL {
                Link(destination: repositoryURL) {
                    Text("작품 데이터와 앱 소스 전체 보기")
                        .font(Typography.sans(10.5))
                        .tracking(0.5)
                        .foregroundStyle(Palette.bronzeDeep)
                        .underline(true, color: Palette.bronzeDeep.opacity(0.35))
                }
                .padding(.top, 10)
            }
        }
    }

    // MARK: ④ 홈 화면 위젯 (12/17 데일리 디벨롭 제안 2)

    private var widgetSection: some View {
        InfoSection(
            english: "Widget",
            korean: "홈 화면 위젯",
            lead: "「하루 한 점」 위젯을 홈 화면에 두면 앱을 열지 않아도 오늘의 작품이 도착해 있는 걸 볼 수 있습니다. Small · Medium · Large 세 크기를 고를 수 있습니다."
        ) {
            InfoPoint(
                label: "위젯 추가",
                text: "홈 화면의 빈 곳을 길게 누르기 → 좌상단 ＋ → 검색에서 「하루 한 점」 → 원하는 크기(Small · Medium · Large)를 고르고 '위젯 추가'를 누릅니다."
            )
            InfoPoint(
                label: "옮기기 · 지우기",
                text: "추가한 위젯을 길게 눌러 홈 화면 안에서 자리를 옮기고, 메뉴에서 '위젯 제거'를 고르면 지워집니다."
            )
            InfoPoint(
                label: "알림과 별개",
                text: "위젯은 알림 권한과 상관없이 동작합니다. 알림을 꺼 두어도 위젯은 매일 자정에 새 작품으로 바뀝니다."
            )
            InfoPoint(
                label: "홈 화면 색조 모드",
                text: "iOS 18 이상에서 홈 화면을 '색조'로 바꾸면 위젯도 시스템 색에 맞춰 단순하게 그려집니다. 기본(전체 색)에서는 1안 그대로입니다."
            )
        }
        .id(InfoSheetAnchor.widgets)
    }

    // MARK: ⑤ 알림 (12/13 합의 ① ⓑ — 언제든 켜는 자리)

    @MainActor
    private var notificationSection: some View {
        InfoSection(
            english: "Notifications",
            korean: "알림",
            lead: "매일 아침 7시 30분 알림은 선택입니다. 꺼 두어도 앱의 모든 기능을 그대로 쓸 수 있습니다."
        ) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("지금 상태")
                        .font(Typography.sans(9))
                        .tracking(1)
                        .foregroundStyle(Palette.bronzeDeep)
                    Text(notifications.statusLabel)
                        .font(Typography.serif(12.5))
                        .foregroundStyle(Palette.inkSoft)
                    Spacer(minLength: 0)
                    notificationAction
                }

                Text(notificationStatusLine)
                    .font(Typography.serif(11.5))
                    .lineSpacing(6)
                    .foregroundStyle(Palette.inkMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 10)
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(Color(hex: 0x1C1B18).opacity(0.10))
                    .frame(height: 1)
            }
        }
    }

    @MainActor
    @ViewBuilder
    private var notificationAction: some View {
        switch notifications.status {
        case .notDetermined:
            notificationLink("알림 켜기") { enableNotifications() }
        case .denied:
            notificationLink("설정에서 알림 켜기") { notifications.openSettings() }
        case .authorized, .provisional, .ephemeral:
            notificationLink("설정에서 관리") { notifications.openSettings() }
        case .unknown:
            notificationLink("상태 다시 확인") { Task { await notifications.refresh() } }
        }
    }

    @MainActor
    private var notificationStatusLine: String {
        switch notifications.status {
        case .authorized, .ephemeral:
            return "매일 아침 7시 30분, 새 작품과 이야기를 알려드립니다."
        case .provisional:
            return "조용한 알림으로 도착합니다. 알림 센터에서 바로 확인할 수 있습니다."
        case .denied:
            return "iPhone 설정 › 하루 한 점 › 알림에서 직접 켤 수 있습니다."
        case .notDetermined:
            return "아직 켜지 않았습니다. 여기서 바로 켜거나, 카드를 뽑은 뒤 제안에서 켤 수 있습니다."
        case .unknown:
            return "권한 상태를 확인하고 있습니다."
        }
    }

    @MainActor
    private func notificationLink(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(Typography.sans(10.5))
                .tracking(0.5)
                .foregroundStyle(Palette.bronzeDeep)
                .underline(true, color: Palette.bronzeDeep.opacity(0.35))
        }
        .buttonStyle(.plain)
    }

    @MainActor
    private func enableNotifications() {
        Task {
            let granted = await notifications.request()
            guard granted else { return }
            await NotificationScheduler.reschedule(for: model.dataset)
        }
    }

    // MARK: 콜로폰

    private var colophon: some View {
        VStack(spacing: 12) {
            Rectangle()
                .fill(Palette.rule)
                .frame(height: 1)

            Text("하루 한 점은 계정도, 광고도, 추적도 없이 작품만 보여 줍니다.")
                .font(Typography.serif(11))
                .lineSpacing(6)
                .multilineTextAlignment(.center)
                .foregroundStyle(Palette.inkMuted)

            HStack(spacing: 18) {
                if let supportURL {
                    Link(destination: supportURL) {
                        Text("지원")
                            .font(Typography.sans(10))
                            .tracking(0.5)
                            .foregroundStyle(Palette.bronzeDeep)
                            .underline(true, color: Palette.bronzeDeep.opacity(0.3))
                    }
                }

                if let privacyURL {
                    Link(destination: privacyURL) {
                        Text("개인정보 처리방침")
                            .font(Typography.sans(10))
                            .tracking(0.5)
                            .foregroundStyle(Palette.bronzeDeep)
                            .underline(true, color: Palette.bronzeDeep.opacity(0.3))
                    }
                }
            }
            .padding(.top, 4)

            Text("INFO — \(versionText)")
                .font(Typography.serif(8.5))
                .tracking(1.8)
                .foregroundStyle(Palette.footnoteGray)
                .padding(.top, 6)

            Text("이 화면은 앱이 지키는 확인 절차를 적어 둔 안내이며, 법률 자문이 아닙니다.")
                .font(Typography.sans(9))
                .lineSpacing(5)
                .multilineTextAlignment(.center)
                .foregroundStyle(Palette.footnoteGray)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 44)
    }

    private var versionText: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        return "v\(version)"
    }

    // MARK: 닫기

    private var closeButton: some View {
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
        .accessibilityLabel("정보 · 출처 원칙 닫기")
        .padding(.trailing, 18)
        .padding(.top, 10)
    }
}

// MARK: - 섹션

private struct InfoSection<Content: View>: View {
    let english: String
    let korean: String
    let lead: String
    let content: Content

    init(english: String, korean: String, lead: String, @ViewBuilder content: () -> Content) {
        self.english = english
        self.korean = korean
        self.lead = lead
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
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

            Text(lead)
                .font(Typography.serif(13))
                .lineSpacing(10)
                .foregroundStyle(Palette.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 18)

            VStack(alignment: .leading, spacing: 16) {
                content
            }
            .padding(.top, 20)
        }
        .padding(.top, 34)
    }
}

// MARK: - 항목

private struct InfoPoint: View {
    let label: String
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Text("—")
                    .font(Typography.sans(9))
                    .foregroundStyle(Palette.bronze.opacity(0.7))
                Text(label)
                    .font(Typography.sans(9))
                    .tracking(1)
                    .foregroundStyle(Palette.bronzeDeep)
            }
            Text(text)
                .font(Typography.serif(12.5))
                .lineSpacing(8)
                .foregroundStyle(Color(hex: 0x3F3B33))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.leading, 17)
        }
    }
}
