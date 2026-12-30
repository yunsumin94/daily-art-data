//
//  ArtworkStore.swift
//  하루 한 점 (Daily Masterpiece) — 공용 저장소·날짜 해석
//
//  App Group( group.com.dailyart.masterpiece ) 한 곳에
//   · 원격 JSON 캐시 (daily-art.cache.json, 임시 파일 → 교체)
//   · 내 서랍 즐겨찾기 (UserDefaults, 날짜 키 배열)
//   · 오늘의 카드를 뽑은 날짜 (UserDefaults, 하루 한 장)
//  을 두고, 앱과 위젯이 같은 데이터를 봅니다.
//  위젯은 네트워크를 쓰지 않고 이 캐시(없으면 번들 daily-art.json)만 읽습니다.
//
//  롤백 방지(P2): `generatedAtBaseline()` 이 캐시·번들의 가장 최근 `generated_at` 을 돌려주고,
//  RemoteFetcher 가 그보다 과거인 원격 데이터셋을 거부합니다.
//

import Foundation

/// resolveEntry 결과 — 오늘/지난 날짜를 한 화면에 그리는 데 필요한 값 묶음.
struct ResolvedEntry {
    enum Status: String {
        case today
        case before
        case gap
        case after
        case past
    }

    var entry: ArtworkEntry
    var index: Int
    var total: Int
    var exact: Bool
    var status: Status
    var dayKey: String
    var shownDay: String
    var isPast: Bool = false

    var artworkNumber: Int { index + 1 }
}

/// 지난 전시실·내 서랍 목록 한 줄.
struct PastItem: Identifiable, Hashable {
    var entry: ArtworkEntry
    var index: Int
    var day: String

    var id: String { day }
}

/// Foundation Bundle 에 리소스가 실려 있는지 확인할 때 쓰는 토큰.
private final class BundleToken {}

enum ArtworkStore {
    // MARK: - 상수

    static let appGroupID = "group.com.dailyart.masterpiece"
    static let schemaVersion = "1.0"
    static let cacheFileName = "daily-art.cache.json"
    static let favoritesKey = "dailyart.favorites"
    static let drawnDayKey = "dailyart.drawnDay"
    static let remoteURLString = "https://raw.githubusercontent.com/yunsumin94/daily-art-data/main/daily-art.json"
    static let pastRoomLimit = 30

    // MARK: - App Group 위치

    static func containerURL() -> URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID)
    }

    /// 캐시는 `Library/Caches/dailyart/` — 백업에서 빼고(iCloud·iTunes),
    /// iOS 가 필요하면 스스로 비울 수 있는 위치에 둡니다.
    static func cacheDirectoryURL() -> URL? {
        guard let container = containerURL() else { return nil }
        let directory = container.appendingPathComponent("Library/Caches/dailyart", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        } catch {
            return nil
        }
        var mutable = directory
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? mutable.setResourceValues(values)
        return directory
    }

    static func cacheURL() -> URL? {
        cacheDirectoryURL()?.appendingPathComponent(cacheFileName, isDirectory: false)
    }

    /// 예전 버전이 App Group 루트에 두던 캐시 파일. 남아 있으면 지웁니다.
    private static func removeLegacyCache() {
        guard let container = containerURL() else { return }
        let legacy = container.appendingPathComponent(cacheFileName, isDirectory: false)
        guard FileManager.default.fileExists(atPath: legacy.path) else { return }
        try? FileManager.default.removeItem(at: legacy)
    }

    // MARK: - 읽기

    static func decode(_ data: Data) -> Dataset? {
        do {
            return try JSONDecoder().decode(Dataset.self, from: data)
        } catch {
            return nil
        }
    }

    /// 캐시도 원격 데이터와 같은 검증을 통과해야 씁니다.
    /// (크기 상한 → 읽기 → 구조·개수·길이·중복 검증, 실패하면 지우고 번들 폴백)
    static func cachedDataset() -> Dataset? {
        removeLegacyCache()
        guard let url = cacheURL() else { return nil }
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = (attributes[.size] as? NSNumber)?.intValue,
              size > 0,
              size <= RemoteFetchPolicy.maxDatasetBytes,
              let data = try? Data(contentsOf: url, options: .mappedIfSafe),
              let dataset = DatasetValidator.decodeAndValidate(data) else {
            try? FileManager.default.removeItem(at: url)
            return nil
        }
        return dataset
    }

    /// 번들에 들어 있는 폴백 데이터. (오프라인 첫 실행에서도 화면이 비지 않습니다)
    static func bundledDataset() -> Dataset? {
        let bundles = [Bundle.main, Bundle(for: BundleToken.self)]
        for bundle in bundles {
            guard let url = bundle.url(forResource: "daily-art", withExtension: "json"),
                  let data = try? Data(contentsOf: url),
                  let dataset = decode(data),
                  !dataset.artworks.isEmpty else { continue }
            return dataset
        }
        return nil
    }

    /// 캐시 → 번들 → 빈 데이터 순서.
    static func loadDataset() -> Dataset {
        if let cached = cachedDataset() { return cached }
        if let bundled = bundledDataset() { return bundled }
        return .empty
    }

    // MARK: - 롤백 방지 기준선 (P2)

    /// 롤백 방지 기준선 — 지금 가진 캐시·번들이 가진 가장 최근 `generated_at`.
    struct GeneratedAtBaseline {
        var latest: Date?
        var hasCache: Bool
        /// 캐시 파일의 `generated_at`. 캐시가 없거나 손상돼 못 읽으면 nil.
        /// `.unchanged` 일 때 캐시 세대가 새 데이터보다 과거인지 비교하는 데 씁니다. (2026-12-30)
        var cache: Date? = nil
    }

    /// 원격 데이터셋의 `generated_at` 이 이 시각보다 과거이면 받지 않습니다.
    /// 캐시가 없으면(첫 실행) 번들 기준으로만 판단합니다.
    /// 손상되었거나 기기 시계와 크게 어긋난 값(현재 +1일 초과)은 기준선에서 제외합니다.
    /// (그런 값이 기준선이 되면 정상 갱신이 영원히 거부됩니다)
    static func generatedAtBaseline(now: Date = Date()) -> GeneratedAtBaseline {
        let cache = cachedDataset()
        let bundle = bundledDataset()
        let ceiling = now.addingTimeInterval(86_400)
        func validDate(_ dataset: Dataset?) -> Date? {
            guard let dataset,
                  let date = DatasetValidator.generatedAtDate(dataset.generatedAt),
                  date <= ceiling else { return nil }
            return date
        }
        let cacheDate = validDate(cache)
        let bundleDate = validDate(bundle)
        let dates = [cacheDate, bundleDate].compactMap { $0 }
        return GeneratedAtBaseline(latest: dates.max(), hasCache: cache != nil, cache: cacheDate)
    }

    // MARK: - 쓰기 (원자적 교체)

    @discardableResult
    static func saveCache(_ dataset: Dataset) -> Bool {
        guard let url = cacheURL() else { return false }
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.withoutEscapingSlashes, .sortedKeys]
            let data = try encoder.encode(dataset)
            guard data.count <= RemoteFetchPolicy.maxDatasetBytes else { return false }
            let temporary = url.appendingPathExtension("tmp")
            try data.write(
                to: temporary,
                options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
            )
            if FileManager.default.fileExists(atPath: url.path) {
                _ = try FileManager.default.replaceItemAt(url, withItemAt: temporary)
            } else {
                try FileManager.default.moveItem(at: temporary, to: url)
            }
            var mutable = url
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try? mutable.setResourceValues(values)
            return true
        } catch {
            return false
        }
    }

    // MARK: - 오늘의 작품 해석 (KST)

    /// 오늘(KST) 날짜의 작품. 없으면 순환해 위장하지 않고 가장 최근 작품을 '준비 중' 상태로 돌려줍니다.
    static func resolveEntry(in dataset: Dataset, now: Date = Date()) -> ResolvedEntry? {
        let list = dataset.artworks
        guard !list.isEmpty else { return nil }
        let todayKey = KST.dayKey(from: now)

        if let index = list.firstIndex(where: { $0.day == todayKey }) {
            return ResolvedEntry(
                entry: list[index],
                index: index,
                total: list.count,
                exact: true,
                status: .today,
                dayKey: todayKey,
                shownDay: todayKey
            )
        }

        var lastIndex = -1
        for (index, item) in list.enumerated() where KST.dayDiff(from: item.day, to: todayKey) >= 0 {
            lastIndex = index
        }

        if lastIndex < 0 {
            return ResolvedEntry(
                entry: list[0],
                index: 0,
                total: list.count,
                exact: false,
                status: .before,
                dayKey: todayKey,
                shownDay: list[0].day
            )
        }

        let lastDay = list[list.count - 1].day
        let status: ResolvedEntry.Status = KST.dayDiff(from: todayKey, to: lastDay) > 0 ? .gap : .after
        return ResolvedEntry(
            entry: list[lastIndex],
            index: lastIndex,
            total: list.count,
            exact: false,
            status: status,
            dayKey: todayKey,
            shownDay: list[lastIndex].day
        )
    }

    /// 딥링크·지난 전시실에서 특정 날짜를 열 때. 미래·없는 날짜는 nil.
    static func resolveEntry(in dataset: Dataset, dayKey: String, now: Date = Date()) -> ResolvedEntry? {
        guard KST.isValidDayKey(dayKey) else { return nil }
        guard let index = dataset.artworks.firstIndex(where: { $0.day == dayKey }) else { return nil }
        let todayKey = KST.dayKey(from: now)
        if dayKey == todayKey {
            return ResolvedEntry(
                entry: dataset.artworks[index],
                index: index,
                total: dataset.artworks.count,
                exact: true,
                status: .today,
                dayKey: todayKey,
                shownDay: dayKey
            )
        }
        // 오늘 이후(미래)는 열지 않습니다.
        guard KST.dayDiff(from: dayKey, to: todayKey) > 0 else { return nil }
        return ResolvedEntry(
            entry: dataset.artworks[index],
            index: index,
            total: dataset.artworks.count,
            exact: true,
            status: .past,
            dayKey: todayKey,
            shownDay: dayKey,
            isPast: true
        )
    }

    // MARK: - 목록

    /// 지난 전시실: 오늘보다 이전 날짜만, 최신순.
    ///
    /// 기본 상한은 `pastRoomLimit`(30) 그대로라 한 장 뽑기 풀(`model.pastItems`)과 기존 동작을 보존합니다.
    /// `limit: nil` 을 주면 상한 없이 전체를 돌려줍니다 — 지난 전시실 '전체' 탭의 '이전 30점 더 보기'가
    /// 이 전체 목록을 30점씩 펼쳐 보여 줍니다. (2026-12-19 ㉡)
    static func pastEntries(in dataset: Dataset, now: Date = Date(), limit: Int? = ArtworkStore.pastRoomLimit) -> [PastItem] {
        let todayKey = KST.dayKey(from: now)
        let items = dataset.artworks.enumerated().compactMap { index, entry -> PastItem? in
            guard KST.dayDiff(from: entry.day, to: todayKey) > 0 else { return nil }
            return PastItem(entry: entry, index: index, day: entry.day)
        }
        let sorted = items.sorted { $0.day > $1.day }
        guard let limit else { return sorted }
        return Array(sorted.prefix(max(0, limit)))
    }

    // MARK: - 지난 전시실 '더 보기' 페이지네이션 (2026-12-19 ㉡)

    /// 지난 전시실 '전체' 목록이 지금까지 펼친 개수 — `expandedTo` 를 전체 수 안으로 다듬습니다.
    static func pastRoomShownCount(expandedTo requested: Int, total: Int) -> Int {
        min(max(requested, 0), max(total, 0))
    }

    /// '이전 N점 더 보기' 버튼이 한 번에 펼칠 개수 — 30점씩, 남은 작품이 그보다 적으면 남은 만큼. 없으면 0.
    static func pastRoomLoadMoreCount(total: Int, shown: Int) -> Int {
        min(pastRoomLimit, max(total - shown, 0))
    }

    /// '더 보기'를 한 번 눌렀을 때의 표시 개수 — 30점씩 늘어나며 전체를 넘지 않습니다.
    static func pastRoomExpandedCount(current: Int, total: Int) -> Int {
        pastRoomShownCount(expandedTo: current + pastRoomLimit, total: total)
    }

    /// 지난 전시실 '전체' 탭의 안내 문구.
    /// 30점 이하일 때는 기존 문구 그대로(30점이면 `최근 30점.`, 그보다 적으면 `지금까지 N점.`),
    /// 30점 초과일 때는 전체 수와 지금 펼친 개수를 함께 보여 줍니다.
    static func pastRoomSummaryText(total: Int, shown: Int) -> String {
        if total < pastRoomLimit {
            return "지나간 날의 작품을 다시 꺼내 봅니다. 지금까지 \(total)점."
        }
        if total == pastRoomLimit {
            return "지나간 날의 작품을 다시 꺼내 봅니다. 최근 \(pastRoomLimit)점."
        }
        if shown < total {
            return "지나간 날의 작품을 다시 꺼내 봅니다. 지금까지 \(total)점 중 최근 \(shown)점."
        }
        return "지나간 날의 작품을 다시 꺼내 봅니다. 지금까지 \(total)점."
    }

    /// 오늘 작품까지 포함해 미래 날짜만 제외한 모든 항목, 최신순. 상한 없음.
    /// (내 서랍의 모집단이자, 지난 작품이 하나도 없을 때 한 장 뽑기 풀의 마지막 폴백)
    static func entriesUpToToday(in dataset: Dataset, now: Date = Date()) -> [PastItem] {
        let todayKey = KST.dayKey(from: now)
        let items = dataset.artworks.enumerated().compactMap { index, entry -> PastItem? in
            guard KST.dayDiff(from: entry.day, to: todayKey) >= 0 else { return nil }
            return PastItem(entry: entry, index: index, day: entry.day)
        }
        return items.sorted { $0.day > $1.day }
    }

    /// 내 서랍: 오늘 작품까지 중 즐겨찾기한 날짜만, 최신순. **상한 없음**.
    ///
    /// 2026-12-16 (ⓐ) — 예전에는 `pastRoomLimit`(30)을 즐겨찾기 필터보다 먼저 적용해,
    /// 최근 30점 밖으로 밀려난 날짜의 즐겨찾기가 지난 전시실 '내 서랍' 탭과 개수에서 사라졌습니다.
    /// 이제 오늘까지 작품을 먼저 즐겨찾기로 거르고 상한을 두지 않습니다.
    /// (지난 전시실 '전체' 목록 `pastEntries` 는 설계대로 `pastRoomLimit` 을 지킵니다)
    static func drawerEntries(in dataset: Dataset, now: Date = Date(), favorites: Set<String>) -> [PastItem] {
        entriesUpToToday(in: dataset, now: now).filter { favorites.contains($0.day) }
    }

    /// 지난 작품 화면의 앞뒤 날짜. 미래(오늘 이후)는 링크하지 않습니다.
    static func neighbors(in dataset: Dataset, dayKey: String, now: Date = Date()) -> (prev: String?, next: String?) {
        let days = dataset.artworks.map(\.day).sorted()
        guard let at = days.firstIndex(of: dayKey) else { return (nil, nil) }
        let previous = at > 0 ? days[at - 1] : nil
        var next = at < days.count - 1 ? days[at + 1] : nil
        // `dayDiff(from:to:)` 는 to - from(일) 이므로, 다음 날짜가 오늘보다 뒤면(양수) 링크하지 않습니다.
        // (2026-12-13 수정 — 인자가 뒤집혀 있어 지난 전시실에서 '다음 날짜' 링크가 늘 사라졌습니다)
        if let candidate = next, KST.dayDiff(from: KST.dayKey(from: now), to: candidate) > 0 {
            next = nil
        }
        return (previous, next)
    }

    // MARK: - 내 서랍 (App Group UserDefaults)

    static func normalizeFavoriteDays(_ raw: [String]) -> [String] {
        var seen = Set<String>()
        var out: [String] = []
        for day in raw where KST.isValidDayKey(day) {
            if seen.insert(day).inserted { out.append(day) }
        }
        out.sort()
        return out
    }

    static func favorites() -> [String] {
        guard let defaults = UserDefaults(suiteName: appGroupID) else { return [] }
        let raw = defaults.stringArray(forKey: favoritesKey) ?? []
        return normalizeFavoriteDays(raw)
    }

    static func isFavorite(_ day: String) -> Bool {
        favorites().contains(day)
    }

    /// 담기/빼기. 성공하면 true.
    @discardableResult
    static func toggleFavorite(_ day: String) -> Bool {
        guard KST.isValidDayKey(day) else { return false }
        guard let defaults = UserDefaults(suiteName: appGroupID) else { return false }
        var days = favorites()
        if let index = days.firstIndex(of: day) {
            days.remove(at: index)
        } else {
            days.append(day)
            days.sort()
        }
        defaults.set(days, forKey: favoritesKey)
        return true
    }

    // MARK: - 오늘의 카드 (뽑은 날짜)

    /// 오늘의 카드를 뽑은 날짜 하나. 하루에 한 번 카드를 뽑아 오늘 작품을 열고,
    /// 다음 날이 되면 다시 뽑을 수 있습니다.
    static func drawnDay() -> String? {
        guard let defaults = UserDefaults(suiteName: appGroupID) else { return nil }
        guard let raw = defaults.string(forKey: drawnDayKey), KST.isValidDayKey(raw) else { return nil }
        return raw
    }

    static func hasDrawn(_ day: String) -> Bool {
        drawnDay() == day
    }

    static func markDrawn(_ day: String) {
        guard KST.isValidDayKey(day) else { return }
        guard let defaults = UserDefaults(suiteName: appGroupID) else { return }
        defaults.set(day, forKey: drawnDayKey)
    }
}
