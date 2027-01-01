//
//  NotificationPromptCard.swift
//  하루 한 점 (Daily Masterpiece) — 첫 카드 직후 알림 제안
//
//  12/13 합의 ① ⓑ — 앱 시작과 동시에 권한을 묻지 않고, 오늘의 작품을 처음 마주한
//  자리에서 부담 없는 한 줄로 알림을 제안합니다.
//   · ask        아직 묻지 않음 → [알림 받기] (이때만 시스템 다이얼로그) / [나중에]
//   · denied     이미 거부됨    → [설정에서 알림 켜기] (iOS 설정 앱으로) / [나중에]
//   · scheduled  방금 허용됨    → "07:30 예약 완료"를 잠깐 보여 주고 스스로 닫힘
//
//  1안 위젯·라이트 고정·작품 데이터는 건드리지 않고, 앱 화면 톤(뮤지엄 페이퍼)만 씁니다.
//

import SwiftUI

/// 알림 제안 카드 문구 (2027-01-01 제안 2 ⓐ) — 화면과 분리된 순수 함수.
/// 카드 화면과 단위 테스트(`SeasonOpeningTests`)가 같은 문구를 봅니다.
enum NotificationPromptCopy {
    static func headline(for mode: NotificationPromptCard.Mode) -> String {
        switch mode {
        case .ask: return "내일 아침 7시 30분, 새 작품이 도착하면 알려드릴까요?"
        case .denied: return "알림이 꺼져 있어요."
        case .scheduled: return "알림을 켰어요."
        }
    }

    static func detail(for mode: NotificationPromptCard.Mode) -> String {
        switch mode {
        case .ask: return "매일 아침 한 점의 작품과 이야기를 전해 드립니다."
        case .denied: return "iPhone 설정에서 알림을 켜면 내일 아침 7시 30분에 새 작품을 알려드려요."
        case .scheduled: return "내일 아침 7시 30분, 새 작품과 이야기를 전해 드릴게요."
        }
    }

    static func primaryTitle(for mode: NotificationPromptCard.Mode) -> String {
        mode == .denied ? "설정에서 알림 켜기" : "알림 받기"
    }
}

/// 알림 제안 카드를 지금 이 자리에 보여 줄지 판정만 하는 순수 함수 (2027-01-01 제안 2 ⓐ).
/// 데이터 마지막 날(다음 작품이 없는 날)에는 카드를 띄우지 않습니다 —
/// 그날은 내일 작품이 없어 `NotificationScheduler.plan` 예약이 0건이므로
/// “내일 아침 7시 30분” 알림을 약속하는 카드가 거짓이 됩니다.
/// 판정 `index == total - 1` 은 마지막 날 푸터(`FooterCopy.lastDay`)와 같은 규칙입니다.
enum NotificationPromptPolicy {
    static func isLastDay(index: Int, total: Int) -> Bool {
        total > 0 && index == total - 1
    }

    static func mode(
        isPast: Bool,
        isPending: Bool,
        isLastDay: Bool,
        promptRevealed: Bool,
        promptDismissed: Bool,
        promptConfirmed: Bool,
        hasDrawn: Bool,
        canAsk: Bool,
        isDenied: Bool
    ) -> NotificationPromptCard.Mode? {
        guard !isLastDay else { return nil }
        if promptConfirmed { return .scheduled }
        guard !isPast, !isPending, promptRevealed, !promptDismissed else { return nil }
        guard hasDrawn else { return nil }
        if canAsk { return .ask }
        if isDenied { return .denied }
        return nil
    }
}

struct NotificationPromptCard: View {
    enum Mode: Equatable {
        case ask
        case denied
        case scheduled
    }

    let mode: Mode
    let isBusy: Bool
    let onAllow: () -> Void
    let onOpenSettings: () -> Void
    let onLater: () -> Void

    private var headline: String { NotificationPromptCopy.headline(for: mode) }

    private var detail: String { NotificationPromptCopy.detail(for: mode) }

    private var primaryTitle: String { NotificationPromptCopy.primaryTitle(for: mode) }

    private var primaryAction: () -> Void {
        mode == .denied ? onOpenSettings : onAllow
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header

            Text(headline)
                .font(Typography.serif(15))
                .lineSpacing(6)
                .foregroundStyle(Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 14)

            Text(detail)
                .font(Typography.serif(11.5))
                .lineSpacing(6)
                .foregroundStyle(Palette.inkMuted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)

            if mode != .scheduled {
                actions.padding(.top, 16)
            }
        }
        .padding(EdgeInsets(top: 16, leading: 18, bottom: 16, trailing: 18))
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.paperLight)
        .overlay(Rectangle().stroke(Palette.rule, lineWidth: 1))
        .shadow(color: Color(hex: 0x1C1B18).opacity(0.10), radius: 12, x: 0, y: 8)
        .accessibilityElement(children: .contain)
    }

    // MARK: 머리말

    private var header: some View {
        VStack(spacing: 9) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text("NOTIFICATION")
                    .font(Typography.serif(9))
                    .tracking(1.7)
                    .foregroundStyle(Palette.bronzeDeep)
                Spacer(minLength: 0)
                Text("알림")
                    .font(Typography.sans(9))
                    .tracking(1.1)
                    .foregroundStyle(Palette.inkMuted)
                    .lineLimit(1)
            }
            Rectangle()
                .fill(Palette.rule)
                .frame(height: 1)
        }
    }

    // MARK: 버튼

    private var actions: some View {
        VStack(spacing: 13) {
            Button(action: primaryAction) {
                HStack(spacing: 8) {
                    if isBusy {
                        ProgressView()
                            .progressViewStyle(.circular)
                            .tint(Palette.paperLight)
                            .scaleEffect(0.62)
                            .frame(width: 12, height: 12)
                    }
                    Text(primaryTitle)
                        .font(Typography.serif(12.5))
                        .tracking(0.6)
                }
                .foregroundStyle(Palette.paperLight)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
                .background(Palette.hoyTape.opacity(isBusy ? 0.65 : 1))
            }
            .buttonStyle(.plain)
            .disabled(isBusy)
            .accessibilityLabel(primaryTitle)

            Button(action: onLater) {
                Text("나중에")
                    .font(Typography.sans(10.5))
                    .tracking(0.5)
                    .foregroundStyle(Palette.inkMuted)
                    .underline(true, color: Palette.inkMuted.opacity(0.3))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("알림 안내 접기")
        }
    }
}
