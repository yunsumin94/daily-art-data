//
//  Models.swift
//  하루 한 점 (Daily Masterpiece) — 공용 모델
//
//  daily-art.json (schema 1.0) 과 1:1 대응하는 Codable 모델입니다.
//  Scriptable 판(dailyart-mvp/DailyMasterpiece_v3.js)이 쓰는 필드 이름과
//  같은 키를 그대로 사용합니다. (snake_case → CodingKeys)
//
//  앱(DailyMasterpiece)과 위젯(DailyMasterpieceWidget) 양쪽에서 컴파일됩니다.
//  네트워크·알림·UI 같은 앱 전용 API는 이 파일에 두지 않습니다.
//

import Foundation

// MARK: - 장르

enum Genre: String, Codable, CaseIterable, Identifiable, Hashable {
    case painting
    case photo
    case sculpture
    case literature

    var id: String { rawValue }

    var englishLabel: String {
        switch self {
        case .painting: return "Painting"
        case .photo: return "Photograph"
        case .sculpture: return "Sculpture"
        case .literature: return "Literature"
        }
    }

    var koreanLabel: String {
        switch self {
        case .painting: return "회화"
        case .photo: return "사진"
        case .sculpture: return "조각"
        case .literature: return "문학"
        }
    }

    /// 위젯·알림에 쓰는 '도착' 문구. 작품 제목·작가명은 넣지 않습니다.
    var arrivalMain: String {
        switch self {
        case .painting: return "오늘의 그림 한 점이\n도착했어요."
        case .photo: return "오늘의 사진 한 장이\n도착했어요."
        case .sculpture: return "오늘의 조각 한 점이\n도착했어요."
        // 12/21 제안 2 — 첫 산문 「동백꽃」부터 '시'로 단정하지 않도록 문학 공통 문구로 통일.
        case .literature: return "오늘의 글 한 편이\n도착했어요."
        }
    }

    /// 07:30 알림 본문 — 장르만 알려 주고 작품명은 숨깁니다.
    var notificationTeaser: String {
        switch self {
        case .painting: return "오늘은 그림 한 점. 유리 뒤에서 백 년을 기다린 색이 걸렸어요."
        case .photo: return "오늘은 사진 한 장. 빛을 붙잡아 두던 사람의 기록이에요."
        case .sculpture: return "오늘은 조각 한 점. 손이 닿던 자리의 온도가 남아 있어요."
        case .literature: return "오늘은 글 한 편. 소리 내어 읽으면 달라지는 문장이에요."
        }
    }

    /// 새 장르 값이 들어와도 앱 전체 디코딩이 깨지지 않도록 회화로 떨어뜨립니다.
    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = (try? container.decode(String.self)) ?? ""
        self = Genre(rawValue: raw) ?? .painting
    }
}

// MARK: - 데이터셋

struct Dataset: Codable {
    struct DateRange: Codable, Hashable {
        var start: String
        var end: String
    }

    var schemaVersion: String
    var generatedAt: String
    var timezone: String
    var range: DateRange
    var artworks: [ArtworkEntry]

    enum CodingKeys: String, CodingKey {
        case schemaVersion = "schema_version"
        case generatedAt = "generated_at"
        case timezone
        case range
        case artworks
    }
}

extension Dataset {
    /// 데이터를 하나도 읽지 못했을 때 위젯·앱이 빈 화면 대신 '준비 중'을 그릴 수 있게 하는 값.
    static let empty = Dataset(
        schemaVersion: "1.0",
        generatedAt: "",
        timezone: "Asia/Seoul",
        range: DateRange(start: "", end: ""),
        artworks: []
    )
}

// MARK: - 작품 한 점

struct Schedule: Codable, Hashable {
    var day: String
    var timezone: String?
}

struct ArtworkSource: Codable, Hashable {
    var provider: String?
    var license: String?
    var rightsURL: String?
    var objectURL: String?
    var verifiedAt: String?
    var imageLicense: String?
    var imageRightsURL: String?
    var apiRecord: String?
    var verification: String?

    enum CodingKeys: String, CodingKey {
        case provider
        case license
        case rightsURL = "rights_url"
        case objectURL = "object_url"
        case verifiedAt = "verified_at"
        case imageLicense = "image_license"
        case imageRightsURL = "image_rights_url"
        case apiRecord = "api_record"
        case verification
    }
}

// MARK: - 외부 링크 정책

/// 원격 `daily-art.json` 이 들고 오는 주소를 여는 유일한 통로입니다.
/// 앱·위젯이 함께 컴파일되므로 SwiftUI·UIKit 없이 Foundation 만 씁니다.
///
/// · `https` 만 허용 — `http:`, `file:`, `tel:`, `javascript:`, 커스텀 스킴은 모두 거부
/// · 사용자 이름·비밀번호가 붙은 주소 거부, 길이 상한
/// · `hosts` 를 넘기면 그 호스트만 (이미지처럼 출처를 좁혀야 하는 경우)
enum URLLinkPolicy {
    /// 주소 문자열 상한. (데이터 검증과 화면 링크가 같은 값을 씁니다)
    static let maxURLLength = 2_048

    /// 작품 이미지를 받아올 수 있는 호스트. 새 소장처를 추가할 때는 이 목록과
    /// `ios/README.md` 의 수집 정책 표를 함께 갱신합니다.
    static let imageHosts: Set<String> = [
        "images.metmuseum.org",
        // Met 이미지 CDN — `images.metmuseum.org` 가 302 로 넘겨주는 곳 (2026-12-23)
        "images2.metmuseum.org",
        "www.artic.edu",
        "commons.wikimedia.org",
        "upload.wikimedia.org",
        // Wikimedia Commons 축소판 — `Special:FilePath` 가 301 로 넘겨주는 곳 (2026-12-22)
        "thumb.wikimedia.org",
        // 시즌 2 — 클리블랜드 미술관 Open Access CC0 원본(`print`/`web` 축소판)
        "openaccess-cdn.clevelandart.org",
        // 시즌 2 — 공유마당·국립중앙박물관 자료의 1,600px 리사이즈본을 두는 자체 호스팅
        "raw.githubusercontent.com",
    ]

    /// `story.references[].url` 처럼 이용자가 직접 여는 링크는 소장처·백과·신문 등
    /// 여러 곳이라 호스트를 고정하지 않고 `https` 스킴만 요구합니다.
    static func safeHTTPS(_ raw: String?, hosts: Set<String>? = nil) -> URL? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= maxURLLength else { return nil }
        guard let url = URL(string: trimmed),
              url.scheme?.lowercased() == "https",
              let host = url.host?.lowercased(),
              !host.isEmpty,
              url.user == nil,
              url.password == nil,
              url.port == nil || url.port == 443 else { return nil }
        if let hosts, !hosts.contains(host) { return nil }
        return url
    }

    /// Met 이미지 호스트 — `images.metmuseum.org` 는 모든 이미지를 302 로
    /// `images2.metmuseum.org` 로 넘겨줍니다(2026-12-23 실측, 45 URL 전부).
    /// 두 호스트 모두 아래 `/CRDImages/` 경로 아래만 받습니다.
    static let metImageHosts: Set<String> = ["images.metmuseum.org", "images2.metmuseum.org"]
    static let metImagePathPrefix = "/CRDImages/"

    /// `raw.githubusercontent.com` 은 GitHub 전체 저장소의 파일을 내주는 호스트라
    /// 이미지로는 자체 호스팅 저장소(`yunsumin94/daily-art-data`) 경로 아래만 받습니다.
    static let rawImagePathPrefix = "/yunsumin94/daily-art-data/"

    /// `thumb.wikimedia.org` 는 Wikimedia Commons 축소판 전용 호스트라
    /// Commons 썸네일 경로(`/wikipedia/commons/thumb/`) 아래만 받습니다.
    /// (`commons.wikimedia.org/wiki/Special:FilePath/…` 리다이렉트의 도착지, 2026-12-22)
    static let thumbImagePathPrefix = "/wikipedia/commons/thumb/"

    /// 작품 이미지 전용 — `https` + 이미지 호스트 허용목록.
    /// `raw.githubusercontent.com` 은 호스트 전체가 아니라 이 저장소 경로 아래만,
    /// `thumb.wikimedia.org` 도 호스트 전체가 아니라 Commons 축소판 경로 아래만,
    /// Met 이미지 두 호스트(`images`·`images2`)도 `/CRDImages/` 경로 아래만 통과합니다.
    /// (브랜치 대신 커밋 SHA 고정 규칙은 데이터 검증 `validate_project.py` 가 강제합니다)
    static func safeImageURL(_ raw: String?) -> URL? {
        guard let url = safeHTTPS(raw, hosts: imageHosts) else { return nil }
        let host = url.host?.lowercased()
        if let host, metImageHosts.contains(host),
           !url.path.hasPrefix(metImagePathPrefix) {
            return nil
        }
        if host == "raw.githubusercontent.com",
           !url.path.hasPrefix(rawImagePathPrefix) {
            return nil
        }
        if host == "thumb.wikimedia.org",
           !url.path.hasPrefix(thumbImagePathPrefix) {
            return nil
        }
        return url
    }

    /// `#RRGGBB` 색상 표기인지. (원격 색상 문자열을 그대로 UI 에 넘기지 않기 위함)
    static func isHexColor(_ raw: String) -> Bool {
        guard raw.count == 7, raw.hasPrefix("#") else { return false }
        return raw.dropFirst().allSatisfy { $0.isHexDigit }
    }
}

struct ArtworkImage: Codable, Hashable {
    var full: String?
    var thumbnail: String?
    var fallback: String?
    var credit: String?
    var dominantColor: String?
    var focalPoint: [Double]?

    enum CodingKeys: String, CodingKey {
        case full
        case thumbnail
        case fallback
        case credit
        case dominantColor = "dominant_color"
        case focalPoint = "focal_point"
    }

    /// 표시용 1차 주소. (full → thumbnail) — `https` + 이미지 호스트만 통과합니다.
    var displayURL: URL? { URLLinkPolicy.safeImageURL(full) ?? URLLinkPolicy.safeImageURL(thumbnail) }

    /// 라이트박스·확대용. (full → thumbnail)
    var zoomURL: URL? { displayURL }

    /// 2차 폴백 주소.
    var fallbackURL: URL? { URLLinkPolicy.safeImageURL(fallback) }

    /// 화면이 시도할 후보 목록 — full → thumbnail → fallback, 중복 제거.
    /// (정책을 통과하지 못한 주소는 여기서 이미 빠집니다)
    var candidateURLs: [URL] {
        var seen = Set<String>()
        var urls: [URL] = []
        for raw in [full, thumbnail, fallback] {
            guard let url = URLLinkPolicy.safeImageURL(raw),
                  seen.insert(url.absoluteString).inserted else { continue }
            urls.append(url)
        }
        return urls
    }
}

struct StoryReference: Codable, Hashable, Identifiable {
    var label: String
    var url: String

    var id: String { url + "|" + label }
}

struct Story: Codable, Hashable {
    var teaserHint: String?
    var headline: String?
    var facts: String?
    var body: String
    var author: String?
    var reviewed: Bool?
    var references: [StoryReference]?

    enum CodingKeys: String, CodingKey {
        case teaserHint = "teaser_hint"
        case headline
        case facts
        case body
        case author
        case reviewed
        case references
    }
}

/// extras 는 작품마다 들어 있는 키가 달라서 전부 옵션으로 받습니다.
/// (모르는 키는 Codable 기본 동작대로 무시됩니다.)
struct Extras: Codable, Hashable {
    var schemaVersion: String?
    var originalTitle: String?
    /// 문학 본문 제목을 직접 지정할 때(예: `동백꽃 발췌`). 없으면 `원문 · 원제`, 그것도 없으면 `본문`.
    /// 12/21 제안 1 — 발췌본을 전문처럼 보이지 않게 하는 데이터 쪽 표기.
    var excerptLabel: String?
    var mediumKO: String?
    var technique: String?
    var dimensions: String?
    var creditLine: String?
    var museum: String?
    var gallery: String?
    var location: String?
    var style: String?
    var accentColor: String?
    var backgroundColor: String?
    var dominantColor: String?
    var focalPoint: [Double]?
    var genreLabel: String?
    var translator: String?
    var textExcerpt: String?
    var textNote: String?
    var translationExcerpt: String?
    var sourceEdition: String?
    var verification: String?

    enum CodingKeys: String, CodingKey {
        case schemaVersion = "schema_version"
        case originalTitle = "original_title"
        case excerptLabel = "excerpt_label"
        case mediumKO = "medium_ko"
        case technique
        case dimensions
        case creditLine = "credit_line"
        case museum
        case gallery
        case location
        case style
        case accentColor = "accent_color"
        case backgroundColor = "background_color"
        case dominantColor = "dominant_color"
        case focalPoint = "focal_point"
        case genreLabel = "genre_label"
        case translator
        case textExcerpt = "text_excerpt"
        case textNote = "text_note"
        case translationExcerpt = "translation_excerpt"
        case sourceEdition = "source_edition"
        case verification
    }
}

struct ArtworkEntry: Codable, Identifiable, Hashable {
    var schedule: Schedule
    var artworkID: String
    var genre: Genre
    var title: String
    var creator: String
    var dateStart: Int?
    var dateEnd: Int?
    var dateDisplay: String
    var media: String
    var source: ArtworkSource?
    var image: ArtworkImage?
    var story: Story
    var extras: Extras?

    enum CodingKeys: String, CodingKey {
        case schedule
        case artworkID = "artwork_id"
        case genre
        case title
        case creator
        case dateStart = "date_start"
        case dateEnd = "date_end"
        case dateDisplay = "date_display"
        case media
        case source
        case image
        case story
        case extras
    }

    var id: String { artworkID }
    var day: String { schedule.day }
    var isLiterature: Bool { genre == .literature }

    /// 문학 지면·공유문의 본문 제목 — `extras.excerpt_label`(예: `동백꽃 발췌`)이 있으면 그것을,
    /// 없으면 `원문 · 원제`, 원제도 없으면 중립적인 `본문` 을 씁니다. (12/21 제안 1)
    var excerptHeading: String {
        let label = (extras?.excerptLabel ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !label.isEmpty { return label }
        let original = (extras?.originalTitle ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !original.isEmpty { return "원문 · \(original)" }
        return "본문"
    }

    var genreLabel: String {
        if let label = extras?.genreLabel, !label.isEmpty { return label }
        return genre.koreanLabel
    }

    var accentHex: String {
        if let accent = extras?.accentColor, !accent.isEmpty { return accent }
        if let dominant = image?.dominantColor, !dominant.isEmpty { return dominant }
        return "#C9A24A"
    }

    /// 명판(Placard) 3줄 — 날짜·재료 / 크기 / 소장처.
    var placardMetaRows: [String] {
        var rows: [String] = []
        let head = [dateDisplay, media]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "  ·  ")
        if !head.isEmpty { rows.append(head) }
        if let dimensions = extras?.dimensions, !dimensions.isEmpty { rows.append(dimensions) }
        if !isLiterature, let museum = extras?.museum, !museum.isEmpty { rows.append(museum) }
        return rows
    }

    /// 도록(Catalogue) — 명판에 이미 적힌 정보는 빼고 남깁니다.
    var catalogueRows: [(label: String, value: String)] {
        var rows: [(String, String)] = []
        func add(_ label: String, _ value: String?) {
            guard let value, !value.isEmpty else { return }
            rows.append((label, value))
        }
        add("원제", extras?.originalTitle)
        add("기법", extras?.technique)
        add("촬영", extras?.location)
        add("사조", extras?.style)
        add("옮긴이", extras?.translator)
        add("저본", extras?.sourceEdition)
        add("입수", extras?.creditLine)
        return rows
    }
}

// MARK: - KST 날짜 해석

/// 기기 시간대와 무관하게 Asia/Seoul 기준으로 날짜 키를 다룹니다.
/// (한국은 서머타임이 없지만, 해외에서 앱을 열어도 같은 날짜를 보여 주기 위함)
enum KST {
    static let timeZone: TimeZone = TimeZone(identifier: "Asia/Seoul")
        ?? TimeZone(secondsFromGMT: 9 * 3600)
        ?? .current

    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        calendar.locale = Locale(identifier: "ko_KR")
        return calendar
    }

    static let weekdays = ["일", "월", "화", "수", "목", "금", "토"]
    static let monthAbbreviations = [
        "JAN", "FEB", "MAR", "APR", "MAY", "JUN",
        "JUL", "AUG", "SEP", "OCT", "NOV", "DEC",
    ]

    static func dayKey(from date: Date) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        let year = parts.year ?? 1970
        let month = parts.month ?? 1
        let day = parts.day ?? 1
        return String(format: "%04d-%02d-%02d", year, month, day)
    }

    static func components(of dayKey: String) -> DateComponents? {
        let parts = dayKey.split(separator: "-").map(String.init)
        guard parts.count == 3,
              let year = Int(parts[0]),
              let month = Int(parts[1]),
              let day = Int(parts[2]) else { return nil }
        return DateComponents(year: year, month: month, day: day)
    }

    static func date(from dayKey: String, hour: Int = 12, minute: Int = 0) -> Date? {
        guard var parts = components(of: dayKey) else { return nil }
        parts.hour = hour
        parts.minute = minute
        parts.second = 0
        parts.timeZone = timeZone
        return calendar.date(from: parts)
    }

    static func isValidDayKey(_ dayKey: String) -> Bool {
        guard dayKey.count == 10 else { return false }
        let parts = dayKey.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3,
              parts[0].count == 4,
              parts[1].count == 2,
              parts[2].count == 2,
              parts.allSatisfy({ $0.allSatisfy({ $0.isNumber }) }) else { return false }
        guard let expected = components(of: dayKey), let date = date(from: dayKey) else { return false }
        let round = calendar.dateComponents([.year, .month, .day], from: date)
        return round.year == expected.year && round.month == expected.month && round.day == expected.day
    }

    /// to - from (일). from 이 to 보다 과거면 양수입니다.
    static func dayDiff(from: String, to: String) -> Int {
        guard let start = date(from: from), let end = date(from: to) else { return 0 }
        let startDay = calendar.startOfDay(for: start)
        let endDay = calendar.startOfDay(for: end)
        return calendar.dateComponents([.day], from: startDay, to: endDay).day ?? 0
    }

    /// 위젯 타임라인 갱신 시각 — 다음 날 00:01 KST.
    static func nextMidnight(after date: Date) -> Date {
        let start = calendar.startOfDay(for: date)
        let next = calendar.date(byAdding: .day, value: 1, to: start) ?? date.addingTimeInterval(86_400)
        return next.addingTimeInterval(60)
    }

    static func dateTime(dayKey: String, hour: Int, minute: Int) -> Date? {
        date(from: dayKey, hour: hour, minute: minute)
    }

    static func weekdayIndex(of dayKey: String) -> Int {
        guard let date = date(from: dayKey) else { return 0 }
        let weekday = calendar.component(.weekday, from: date) - 1
        return min(max(weekday, 0), 6)
    }

    static func monthAbbreviation(of dayKey: String) -> String {
        guard let parts = components(of: dayKey), let month = parts.month else { return "DEC" }
        let index = (month - 1 + 12) % 12
        return monthAbbreviations[index]
    }

    /// "12.10 (수)"
    static func shortDateLabel(_ dayKey: String) -> String {
        guard let parts = components(of: dayKey) else { return dayKey }
        let day = String(format: "%02d", parts.day ?? 1)
        return "\(parts.month ?? 1).\(day) (\(weekdays[weekdayIndex(of: dayKey)]))"
    }

    /// "12·10"
    static func monthDayLabel(_ dayKey: String) -> String {
        guard let parts = components(of: dayKey) else { return dayKey }
        return String(format: "%02d·%02d", parts.month ?? 1, parts.day ?? 1)
    }

    /// "12월 9일 수요일"
    static func fullDateLabel(_ date: Date) -> String {
        let parts = calendar.dateComponents([.month, .day, .weekday], from: date)
        let weekday = min(max((parts.weekday ?? 1) - 1, 0), 6)
        return "\(parts.month ?? 1)월 \(parts.day ?? 1)일 \(weekdays[weekday])요일"
    }
}
