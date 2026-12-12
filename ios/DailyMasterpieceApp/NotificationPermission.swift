//
//  NotificationPermission.swift
//  하루 한 점 (Daily Masterpiece) — 알림 권한 상태
//
//  12/13 합의 ① ⓑ (첫 카드 공개 직후 맥락 요청)
//   · 앱을 켜자마자 시스템 권한 다이얼로그를 띄우지 않습니다.
//     (예전 `didRequest` 불리언 하나로 상태를 덮어쓰던 방식을 없애고,
//      매번 `notificationSettings().authorizationStatus` 로 실제 상태를 읽습니다)
//   · 시스템 권한 다이얼로그는 이용자가 '알림 받기'를 누른 순간에만 뜹니다.
//   · 이미 거부(.denied)된 경우에는 다시 묻지 않고 iOS 설정으로 안내합니다.
//

import Combine
import Foundation
import UIKit
import UserNotifications

@MainActor
final class NotificationPermission: ObservableObject {
    /// 시스템 권한 상태를 앱에서 쓰기 좋게 옮긴 값입니다.
    enum Status: Equatable {
        /// 아직 시스템에 물어보지 못했습니다. (앱을 막 켠 순간)
        case unknown
        /// 한 번도 묻지 않음 — '알림 받기'로 다이얼로그를 띄울 수 있습니다.
        case notDetermined
        /// 거부됨 — requestAuthorization 을 다시 불러도 다이얼로그가 뜨지 않습니다.
        case denied
        case authorized
        /// 조용한 배달 — 알림 센터에만 조용히 쌓입니다.
        case provisional
        case ephemeral

        init(_ status: UNAuthorizationStatus) {
            switch status {
            case .notDetermined: self = .notDetermined
            case .denied: self = .denied
            case .authorized: self = .authorized
            case .provisional: self = .provisional
            case .ephemeral: self = .ephemeral
            @unknown default: self = .unknown
            }
        }
    }

    /// 실제 시스템 권한 상태. 앱이 따로 기억하지 않고 필요할 때마다 다시 읽습니다.
    @Published private(set) var status: Status = .unknown
    /// '알림 받기' 처리 중 — 버튼을 두 번 누르지 않게 합니다.
    @Published private(set) var isRequesting = false

    private let center = UNUserNotificationCenter.current()

    // MARK: - 상태 읽기

    /// 07:30 알림이 실제로 도착하는 상태 (조용한 배달 포함)
    var isOn: Bool {
        status == .authorized || status == .provisional || status == .ephemeral
    }

    var isDenied: Bool { status == .denied }

    /// 아직 묻지 않아 시스템 다이얼로그를 띄울 수 있는 상태
    var canAsk: Bool { status == .notDetermined }

    /// 정보 시트·안내 문구에 쓰는 짧은 상태 (켜짐 / 조용히 켜짐 / 꺼짐 …)
    var statusLabel: String {
        switch status {
        case .authorized, .ephemeral: return "켜짐"
        case .provisional: return "조용히 켜짐"
        case .denied: return "꺼짐"
        case .notDetermined: return "아직 묻지 않음"
        case .unknown: return "확인 중"
        }
    }

    func refresh() async {
        let settings = await center.notificationSettings()
        status = Status(settings.authorizationStatus)
    }

    // MARK: - 권한 요청 · 설정 이동

    /// 이용자가 직접 '알림 받기'를 누른 순간에만 호출합니다.
    /// 허용되면 true. 거부·취소되면 false 이고 status 는 .denied / .notDetermined 로 갱신됩니다.
    @discardableResult
    func request() async -> Bool {
        guard !isRequesting else { return false }
        isRequesting = true
        _ = try? await center.requestAuthorization(options: [.alert, .sound])
        await refresh()
        isRequesting = false
        return isOn
    }

    /// 거부된 뒤에는 앱 안에서 다시 물을 수 없으므로 iOS 설정의 앱 화면을 엽니다.
    func openSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }
}
