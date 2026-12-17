//
//  WidgetGuidePrompt.swift
//  하루 한 점 (Daily Masterpiece) — 첫 카드 뒤 '홈 화면 위젯' 안내
//
//  2026-12-17 데일리 디벨롭 제안 2 · GPT 리뷰 반영
//   · 첫 카드를 뽑아 작품이 드러난 자리에서, 홈 화면 위젯이 **확인되지 않았을 때만** 한 번.
//   · '위젯 미설치'로 단정하지 않습니다 — "설치된 위젯을 확인하지 못했어요".
//     (빈 배열은 '없다'가 아니라 '확인하지 못했다'로 다룹니다. WidgetGuide.swift 참고)
//   · 반복·강압 없이 [위젯 추가하는 방법] / [괜찮아요] 두 갈래로 바로 닫히고,
//     닫으면 UserDefaults 플래그로 다시 뜨지 않습니다.
//
//  1안 위젯·카드 디자인·작품 데이터는 건드리지 않고, 앱 화면 톤(뮤지엄 페이퍼)만 씁니다.
//

import SwiftUI

struct WidgetGuidePrompt: View {
    /// '홈 화면 위젯' 절을 펼친 정보 시트를 엽니다.
    let onOpenGuide: () -> Void
    /// '괜찮아요' — 이 안내를 다시 띄우지 않습니다.
    let onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header

            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "square.grid.2x2")
                    .font(.system(size: 15, weight: .regular))
                    .foregroundStyle(Palette.bronze.opacity(0.85))
                    .frame(width: 22, height: 22)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 8) {
                    Text("홈 화면에 위젯을 추가해 매일 한 점을 만나 보세요.")
                        .font(Typography.serif(14))
                        .lineSpacing(5)
                        .foregroundStyle(Palette.ink)
                        .fixedSize(horizontal: false, vertical: true)

                    Text("설치된 위젯을 확인하지 못했어요. 앱을 열지 않아도 오늘의 작품이 보이도록 홈 화면에 「하루 한 점」 위젯을 더해 보세요.")
                        .font(Typography.serif(11.5))
                        .lineSpacing(6)
                        .foregroundStyle(Palette.inkMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.top, 14)

            actions
                .padding(.top, 16)
        }
        .padding(EdgeInsets(top: 16, leading: 18, bottom: 16, trailing: 18))
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.paperLight)
        .overlay(Rectangle().stroke(Palette.rule, lineWidth: 1))
        .shadow(color: Color(hex: 0x1C1B18).opacity(0.08), radius: 10, x: 0, y: 6)
        .accessibilityElement(children: .contain)
    }

    // MARK: 머리말

    private var header: some View {
        VStack(spacing: 9) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text("WIDGET")
                    .font(Typography.serif(9))
                    .tracking(1.7)
                    .foregroundStyle(Palette.bronzeDeep)
                Spacer(minLength: 0)
                Text("홈 화면 위젯")
                    .font(Typography.sans(9))
                    .tracking(1.1)
                    .foregroundStyle(Palette.inkMuted)
            }
            Rectangle()
                .fill(Palette.rule)
                .frame(height: 1)
        }
    }

    // MARK: 버튼

    private var actions: some View {
        VStack(spacing: 12) {
            Button(action: onOpenGuide) {
                HStack(spacing: 6) {
                    Text("위젯 추가하는 방법")
                        .font(Typography.sans(11.5))
                        .tracking(0.4)
                    Image(systemName: "arrow.right")
                        .font(.system(size: 9, weight: .medium))
                }
                .foregroundStyle(Palette.bronzeDeep)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .overlay(
                    Rectangle()
                        .stroke(Palette.bronze.opacity(0.35), lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("위젯 추가하는 방법 보기")
            .accessibilityHint("정보 시트의 홈 화면 위젯 절이 열립니다")

            Button(action: onDismiss) {
                Text("괜찮아요")
                    .font(Typography.sans(10.5))
                    .tracking(0.5)
                    .foregroundStyle(Palette.inkMuted)
                    .underline(true, color: Palette.inkMuted.opacity(0.3))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("위젯 안내 접기")
        }
    }
}
