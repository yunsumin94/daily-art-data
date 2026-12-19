//
//  DailyArtModel.swift
//  하루 한 점 (Daily Masterpiece) — 앱 화면 상태
//
//  데이터·원격 갱신 실패 여부·내 서랍·뽑은 카드 날짜를 한 곳에서 관리합니다.
//  (위젯은 이 모델을 쓰지 않고 ArtworkStore 만 읽습니다)
//

import Foundation
import Combine

@MainActor
final class DailyArtModel: ObservableObject {
    @Published private(set) var dataset: Dataset = .empty
    @Published private(set) var favorites: Set<String> = []
    /// 오늘의 카드를 뽑은 날짜 (App Group UserDefaults, 하루 한 장)
    @Published private(set) var drawnDay: String?
    /// 원격 갱신이 실제로 실패했을 때만 true. (마스트헤드 아래 한 줄 안내)
    @Published private(set) var remoteFailed = false
    @Published private(set) var isLoading = true
    @Published private(set) var lastSyncedAt: Date?

    private var hasLoaded = false

    var todayKey: String { KST.dayKey(from: Date()) }

    // MARK: - 불러오기

    func load() async {
        guard !hasLoaded else { return }
        hasLoaded = true
        dataset = ArtworkStore.loadDataset()
        favorites = Set(ArtworkStore.favorites())
        drawnDay = ArtworkStore.drawnDay()
        isLoading = false
        await refresh()
    }

    /// 화면이 다시 활성화될 때. 1시간에 한 번만 원격을 확인합니다.
    func refreshIfNeeded() async {
        if let lastSyncedAt, Date().timeIntervalSince(lastSyncedAt) < 3600 { return }
        await refresh()
    }

    func refresh() async {
        let result = await RemoteFetcher.fetchAndCache()
        switch result.status {
        case .ok:
            if let remote = result.dataset, !remote.artworks.isEmpty {
                dataset = remote
            }
            remoteFailed = false
            lastSyncedAt = Date()
        case .skipped:
            remoteFailed = false
        case .invalid, .failed:
            // 기존 캐시·번들 데이터를 그대로 보여 주고, 안내 한 줄만 띄웁니다.
            remoteFailed = true
        }
        favorites = Set(ArtworkStore.favorites())
        drawnDay = ArtworkStore.drawnDay()
    }

    // MARK: - 화면용 해석

    func resolved(for route: AppRoute) -> ResolvedEntry? {
        let now = Date()
        switch route {
        case .today:
            return ArtworkStore.resolveEntry(in: dataset, now: now)
        case .past:
            return ArtworkStore.resolveEntry(in: dataset, now: now)
        case .day(let key, _):
            if let entry = ArtworkStore.resolveEntry(in: dataset, dayKey: key, now: now) {
                return entry
            }
            return ArtworkStore.resolveEntry(in: dataset, now: now)
        }
    }

    /// 한 장 뽑기 풀 — 지난 작품 최근 30점(`pastRoomLimit`). 뽑기 풀과 기존 동작을 위해 상한을 둡니다.
    var pastItems: [PastItem] {
        ArtworkStore.pastEntries(in: dataset, now: Date(), limit: ArtworkStore.pastRoomLimit)
    }

    /// 지난 전시실 '전체' 목록 — 오늘보다 이전 작품 전부, 최신순. (상한 없음 · 2026-12-19 ㉡)
    /// 화면에서는 이 목록을 30점씩 펼쳐 보여 주고, 뽑기 풀은 `pastItems` 그대로입니다.
    var allPastItems: [PastItem] {
        ArtworkStore.pastEntries(in: dataset, now: Date(), limit: nil)
    }

    /// 내 서랍 — 오늘까지 즐겨찾기한 작품 전부, 최신순. (상한 없음 · 2026-12-16 ⓐ)
    var drawerItems: [PastItem] {
        ArtworkStore.drawerEntries(in: dataset, now: Date(), favorites: favorites)
    }

    func neighbors(of day: String) -> (prev: String?, next: String?) {
        ArtworkStore.neighbors(in: dataset, dayKey: day, now: Date())
    }

    func favoriteCount(in items: [PastItem]) -> Int {
        items.filter { favorites.contains($0.day) }.count
    }

    // MARK: - 내 서랍

    func isFavorite(_ day: String) -> Bool {
        favorites.contains(day)
    }

    func toggleFavorite(_ day: String) {
        ArtworkStore.toggleFavorite(day)
        favorites = Set(ArtworkStore.favorites())
    }

    // MARK: - 오늘의 카드 (뽑은 날짜)

    /// 오늘의 카드를 이미 뽑았는지 — 하루에 한 번, 카드를 뽑아 작품을 엽니다.
    func hasDrawn(_ day: String) -> Bool {
        drawnDay == day
    }

    func markDrawn(_ day: String) {
        guard KST.isValidDayKey(day) else { return }
        ArtworkStore.markDrawn(day)
        drawnDay = ArtworkStore.drawnDay()
    }
}
