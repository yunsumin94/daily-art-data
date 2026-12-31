//
//  DailyMasterpieceApp.swift
//  하루 한 점 (Daily Masterpiece) — 앱 진입점
//
//   · 딥링크   dailyart://day/YYYY-MM-DD   (위젯·알림·지난 전시실)
//             dailyart://past              (지난 전시실)
//             dailyart://today
//   · 07:30 KST 로컬 알림 — 남은 작품 날짜를 한 번에 예약하고,
//     지난 날짜·계획 밖 알림은 지웁니다. (Scriptable 판의 규칙을 그대로)
//     권한은 앱 시작과 동시에 묻지 않고, 첫 카드를 뽑은 직후 화면에서 제안합니다.
//     (12/13 합의 ① ⓑ — NotificationPermission · NotificationPromptCard)
//

import SwiftUI
import UserNotifications

@main
struct DailyMasterpieceApp: App {
    @StateObject private var router = AppRouter()
    @StateObject private var model = DailyArtModel()
    @StateObject private var notifications = NotificationPermission()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(router)
                .environmentObject(model)
                .environmentObject(notifications)
                .onOpenURL { url in
                    router.open(url)
                }
        }
    }
}

// MARK: - 화면 상태

enum PastFilter: String, Hashable {
    case all
    case favorites
}

enum AppRoute: Equatable {
    case today
    case past(PastFilter)
    case day(String, PastFilter)
}

@MainActor
final class AppRouter: ObservableObject {
    @Published var route: AppRoute = .today

    /// dailyart://day/2026-12-05?filter=favorites
    func open(_ url: URL) {
        guard url.scheme?.lowercased() == "dailyart" else { return }
        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        let filter: PastFilter = components?.queryItems?.first(where: { $0.name == "filter" })?.value == PastFilter.favorites.rawValue
            ? .favorites
            : .all

        switch url.host?.lowercased() {
        case "past":
            route = .past(filter)
        case "today":
            route = .today
        case "day":
            let segments = url.path.split(separator: "/").map(String.init)
            if let key = segments.first, KST.isValidDayKey(key) {
                route = .day(key, filter)
            }
        default:
            break
        }
    }
}

// MARK: - 07:30 KST 로컬 알림

enum NotificationScheduler {
    static let prefix = "dailyart-"
    static let hour = 7
    static let minute = 30
    /// iOS 는 앱당 예약 알림을 64건까지만 보관합니다. 여유를 두고 60건.
    static let maxPending = 60
    static let title = "오늘의 작품이 도착했어요"

    struct Planned {
        var identifier: String
        var day: String
        var title: String
        var body: String
    }

    static func bind(router: AppRouter) {
        NotificationDelegate.shared.router = router
        UNUserNotificationCenter.current().delegate = NotificationDelegate.shared
    }

    /// 오늘 이후 남은 작품의 07:30 알림을 맞춥니다.
    /// 권한이 없는 상태(미결정·거부)면 조용히 돌아갑니다 — 앱 화면에서는
    /// `NotificationPermission` 이 상태를 읽어 맥락에 맞게 안내합니다.
    /// `now` 는 기본값(현재 시각)을 두고, 테스트가 고정 KST 시각을 주입할 수 있게 합니다.
    static func reschedule(for dataset: Dataset, now: Date = Date()) async {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            break
        default:
            return
        }

        let pending = await center.pendingNotificationRequests()
        let ours = pending.filter { $0.identifier.hasPrefix(prefix) }
        let others = pending.count - ours.count
        let budget = max(0, maxPending - others)
        let planned = NotificationScheduler.plan(dataset: dataset, now: now, limit: budget)

        let wanted = Set(planned.map(\.identifier))
        let stale = ours.map(\.identifier).filter { !wanted.contains($0) }
        if !stale.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: stale)
        }

        let existing = Set(ours.map(\.identifier))
        for item in planned where !existing.contains(item.identifier) {
            guard let parts = KST.components(of: item.day) else { continue }
            let content = UNMutableNotificationContent()
            content.title = item.title
            content.body = item.body
            content.sound = .default
            content.userInfo = ["day": item.day]

            var components = DateComponents()
            components.calendar = KST.calendar
            components.timeZone = KST.timeZone
            components.year = parts.year
            components.month = parts.month
            components.day = parts.day
            components.hour = hour
            components.minute = minute

            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            let request = UNNotificationRequest(identifier: item.identifier, content: content, trigger: trigger)
            try? await center.add(request)
        }
    }

    /// 순수 함수 — 테스트하기 쉽게 예약 계획만 만듭니다.
    /// 오늘 07:30 이 이미 지났으면 오늘은 건너뛰고, 가까운 날짜부터 limit 건.
    static func plan(dataset: Dataset, now: Date, limit: Int) -> [Planned] {
        let todayKey = KST.dayKey(from: now)
        var out: [Planned] = []
        for item in dataset.artworks {
            let day = item.day
            guard KST.isValidDayKey(day) else { continue }
            guard KST.dayDiff(from: todayKey, to: day) >= 0 else { continue }
            guard let fireDate = KST.dateTime(dayKey: day, hour: hour, minute: minute), fireDate > now else { continue }
            out.append(
                Planned(
                    identifier: prefix + day,
                    day: day,
                    title: title,
                    body: item.genre.notificationTeaser
                )
            )
        }
        out.sort { $0.day < $1.day }
        return Array(out.prefix(max(0, limit)))
    }
}

/// 알림을 눌렀을 때 그 날짜의 작품으로 이동시킵니다.
final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationDelegate()
    weak var router: AppRouter?

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        if let day = response.notification.request.content.userInfo["day"] as? String, KST.isValidDayKey(day) {
            let router = self.router
            Task { @MainActor in
                router?.route = .day(day, .all)
            }
        }
        completionHandler()
    }
}
