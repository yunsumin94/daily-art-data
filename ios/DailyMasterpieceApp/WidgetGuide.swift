//
//  WidgetGuide.swift
//  하루 한 점 (Daily Masterpiece) — 홈 화면 위젯 안내 (2026-12-17 데일리 디벨롭 제안 2)
//
//  앱의 첫 화면이 위젯인데 앱 안에는 위젯 설명이 없었습니다. 그래서
//   ① 정보 · 출처 원칙 시트에 '홈 화면 위젯' 한 절을 두고,
//   ② 첫 카드를 뽑아 작품을 만난 자리에서 **위젯이 확인되지 않았을 때만** 한 번 부드럽게 권합니다.
//
//  12/17 GPT 리뷰 반영
//   · `getCurrentConfigurations` 가 빈 배열이어도 '위젯 미설치'로 단정하지 않습니다.
//     → 조회는 됐지만 목록에 없으면 `.notFound` (문구는 "설치된 위젯을 확인하지 못했어요")
//   · 조회 자체가 실패하면 `.unknown` — 판단하지 않고 안내도 띄우지 않습니다.
//   · `WidgetCenter.shared.getCurrentConfigurations(_:)` 는 iOS 14.0+ 이므로 OS 분기가 필요 없습니다.
//     (프로젝트 배포 타깃은 iOS 17.0) 오류·빈 배열만 안전하게 처리합니다.
//   · 쉽게 닫히고 다시 뜨지 않습니다 — `UserDefaults` 플래그(`dailyart.widgetGuideShown`)로 1회 표시.
//
//  위젯 자체(1안 오리지널 디자인·데이터·타임라인)와 알림 정책은 건드리지 않습니다.
//

import Foundation
import WidgetKit

// MARK: - 조회 결과

/// 홈 화면에 이 앱의 위젯이 있는지 — 세 가지 상태로만 다룹니다.
enum WidgetPresence: Equatable {
    /// 이 앱의 위젯이 홈 화면 구성에 있습니다.
    case installed
    /// 조회는 됐지만 이 앱의 위젯이 목록에 없습니다. (`미설치`로 단정하지 않는 자리)
    case notFound
    /// 시스템 오류 등으로 조회하지 못했습니다. 이때는 아무것도 단정하지 않습니다.
    case unknown
}

// MARK: - 판단 (화면과 테스트가 함께 쓰는 규칙)

enum WidgetGuideDecision {
    /// 안내를 띄울지 — **아직 안내한 적이 없고**, 위젯이 확인되지 않았을 때만.
    ///
    /// - 설치된 위젯이 있으면 띄우지 않습니다.
    /// - 조회에 실패했으면(`.unknown`) 판단할 수 없으므로 띄우지 않습니다.
    static func shouldOffer(presence: WidgetPresence, alreadyShown: Bool) -> Bool {
        guard !alreadyShown else { return false }
        return presence == .notFound
    }
}

// MARK: - 위젯 조회 · 1회 표시 기억

@MainActor
enum WidgetGuide {
    /// 위젯 종류 — `DailyMasterpieceWidget.swift` 의 `DailyMasterpieceWidget.kind` 와 같아야 합니다.
    static let widgetKind = "DailyMasterpieceWidget"

    /// 안내를 한 번 보여 주고 닫았음을 남기는 키 (앱 전용 UserDefaults).
    static let shownKey = "dailyart.widgetGuideShown"

    static var alreadyShown: Bool {
        UserDefaults.standard.bool(forKey: shownKey)
    }

    static func markShown() {
        UserDefaults.standard.set(true, forKey: shownKey)
    }

    /// 홈 화면 위젯 구성을 비동기로 확인합니다. (iOS 14.0+)
    ///
    /// 완료 핸들러 API 를 그대로 감싸 `withCheckedContinuation` 으로 기다립니다.
    /// 결과는 **성공 + 목록에 우리 위젯이 있음 / 성공 + 없음 / 실패** 세 갈래로만 돌려줍니다.
    static func presence() async -> WidgetPresence {
        let kinds: [String]? = await withCheckedContinuation { continuation in
            WidgetCenter.shared.getCurrentConfigurations { result in
                switch result {
                case .success(let configurations):
                    continuation.resume(returning: configurations.map(\.kind))
                case .failure:
                    continuation.resume(returning: nil)
                }
            }
        }
        guard let kinds else { return .unknown }
        return kinds.contains(widgetKind) ? .installed : .notFound
    }
}
