//
//  DailyMasterpieceWidget.swift
//  하루 한 점 (Daily Masterpiece) — 홈 화면 위젯 (WidgetKit)
//
//  1안 오리지널(2026-12-06 사용자 확정)을 SwiftUI Canvas + 타이포로 재현합니다.
//    · 크림 바탕 #E4DBCD · 더스티 블루 스트라이프 #A2B4C3
//    · 코튼지 카드 #F6F0E7 · 버건디 테이프 #74313B
//    · NO. XX · MMM DD · haru han jeom · 찻잔 선 드로잉
//    · small / medium / large 3종, 자정(KST) 갱신 타임라인
//
//  위젯은 네트워크를 쓰지 않습니다. App Group 캐시(없으면 번들)만 동기로 읽고
//  작품 이미지·제목·작가명은 보여 주지 않습니다(봉투 톤 유지).
//
//  iOS 18 홈 화면 색조(Tinted / .accented) 모드 — 12/12 합의 ②
//    · .fullColor(기본)는 위 1안 오리지널을 그대로 유지합니다.
//    · .accented 에서만 Canvas 없이 전경 글자·선 심볼만 남긴 단순 구성으로 분기합니다.
//

import WidgetKit
import SwiftUI

// MARK: - 타임라인 항목

struct DailyArtWidgetEntry: TimelineEntry {
    let date: Date
    let dayKey: String
    let genre: Genre
    let artworkNumber: Int
    let total: Int
    let pending: Bool
}

// MARK: - 타임라인 제공자

struct DailyArtProvider: TimelineProvider {
    func placeholder(in context: Context) -> DailyArtWidgetEntry {
        DailyArtWidgetEntry(
            date: Date(),
            dayKey: KST.dayKey(from: Date()),
            genre: .painting,
            artworkNumber: 7,
            total: 30,
            pending: false
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (DailyArtWidgetEntry) -> Void) {
        completion(makeEntry(for: Date(), dataset: ArtworkStore.loadDataset()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<DailyArtWidgetEntry>) -> Void) {
        let now = Date()
        let dataset = ArtworkStore.loadDataset()
        let calendar = KST.calendar
        var entries: [DailyArtWidgetEntry] = []

        // 오늘 + 다음 이틀. 자정 갱신이 지연돼도 카드가 하루 늦게 바뀌지 않습니다.
        for offset in 0..<3 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: now) else { continue }
            let entryDate = offset == 0 ? now : calendar.startOfDay(for: day)
            entries.append(makeEntry(for: entryDate, dataset: dataset))
        }

        let refresh = KST.nextMidnight(after: now)
        completion(Timeline(entries: entries, policy: .after(refresh)))
    }

    private func makeEntry(for date: Date, dataset: Dataset) -> DailyArtWidgetEntry {
        guard let resolved = ArtworkStore.resolveEntry(in: dataset, now: date) else {
            return DailyArtWidgetEntry(
                date: date,
                dayKey: KST.dayKey(from: date),
                genre: .painting,
                artworkNumber: 0,
                total: 0,
                pending: true
            )
        }
        return DailyArtWidgetEntry(
            date: date,
            dayKey: resolved.shownDay,
            genre: resolved.entry.genre,
            artworkNumber: resolved.index + 1,
            total: resolved.total,
            pending: !resolved.exact
        )
    }
}

// MARK: - 위젯

struct DailyMasterpieceWidget: Widget {
    let kind = "DailyMasterpieceWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: DailyArtProvider()) { entry in
            DailyArtWidgetView(entry: entry)
        }
        .configurationDisplayName("하루 한 점")
        .description("매일 한 점의 작품이 도착합니다. 탭해서 오늘의 작품을 만나 보세요.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
        .contentMarginsDisabled()
    }
}

@main
struct DailyMasterpieceWidgetBundle: WidgetBundle {
    var body: some Widget {
        DailyMasterpieceWidget()
    }
}

struct DailyArtWidgetView: View {
    let entry: DailyArtWidgetEntry

    var body: some View {
        // iOS 18 이상에서만 색조(렌더링) 모드를 읽습니다. iOS 17 이하와 .fullColor 는
        // 1안 오리지널 카드를 한 픽셀도 바꾸지 않고 그대로 그립니다.
        Group {
            if #available(iOS 18.0, *) {
                HoyAdaptiveWidget(entry: entry)
            } else {
                HoyWidgetCard(entry: entry)
                    .widgetURL(URL(string: "dailyart://day/\(entry.dayKey)"))
                    .containerBackground(for: .widget) {
                        Palette.hoyCream
                    }
            }
        }
        // 1안 오리지널(2026-12-06 확정)은 위젯 폭에 맞춰 글자 크기를 직접 정하는 그림 사양입니다.
        // 앱 글꼴이 Dynamic Type 을 따르게 되면서(12/17) 위젯 글자까지 같이 커지면
        // 카드·테이프·미니 액자 좌표를 벗어나므로, 위젯 안은 기본 크기(Large)로 고정합니다.
        .dynamicTypeSize(.large)
    }
}

// MARK: - iOS 18 색조 모드 분기 (12/12 합의 ②)

/// iOS 18 홈 화면 색조(Tinted) 모드 대응.
///
///  · `.fullColor` — 기본 모드. 1안 오리지널(`HoyWidgetCard`)을 그대로 씁니다.
///    스트라이프·코튼지 카드·버건디 테이프·손그림·AppleMyungjo 모두 불변입니다.
///  · `.accented` — 홈 화면이 아이콘과 위젯에 한 가지 색을 입히는 모드입니다.
///    이때 Canvas 는 시스템이 색을 걷어 내 한 장의 불투명한 덩어리처럼 보이므로,
///    배경을 비우고 전경 글자·선 심볼만 남긴 단순 구성(`HoyTintedCard`)으로 바꿉니다.
///  · iOS 26 의 `.vibrant` 처럼 앞으로 늘어날 모드는 `default` 로 같은 단순 구성에 들어갑니다.
@available(iOS 18.0, *)
struct HoyAdaptiveWidget: View {
    let entry: DailyArtWidgetEntry

    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        Group {
            switch renderingMode {
            case .fullColor:
                HoyWidgetCard(entry: entry)
            default:
                HoyTintedCard(entry: entry)
            }
        }
        .widgetURL(URL(string: "dailyart://day/\(entry.dayKey)"))
        .containerBackground(for: .widget) { containerFill }
    }

    /// 기본 모드는 1안의 크림 바탕 그대로, 색조 모드는 시스템 색이 드러나도록 투명하게 둡니다.
    @ViewBuilder
    private var containerFill: some View {
        switch renderingMode {
        case .fullColor:
            Palette.hoyCream
        default:
            Color.clear
        }
    }
}

// MARK: - 색조 모드 카드 (Canvas 없이 전경만)

/// 색조 모드 전용 구성. 불투명 캔버스·테이프·종이 질감을 쓰지 않고,
/// 시스템이 입히는 색 위에 글자와 얇은 선만 얹습니다.
/// 색을 입혀야 하는 부분은 `.widgetAccentable()` 로 표시하고, 나머지는 `.primary`·`.secondary`
/// 위계만 남겨 어떤 홈 화면 색에서도 읽히게 합니다.
@available(iOS 18.0, *)
struct HoyTintedCard: View {
    let entry: DailyArtWidgetEntry

    @Environment(\.widgetFamily) private var family

    var body: some View {
        let spec = HoyTintSpec.spec(for: family)
        let shown = Array(mainLines.prefix(2))

        VStack(alignment: .leading, spacing: spec.stackSpacing) {
            Text(scriptLine)
                .font(Typography.script(spec.scriptSize))
                .foregroundStyle(.primary)
                .widgetAccentable()
                .lineLimit(1)
                .minimumScaleFactor(0.6)

            VStack(alignment: .leading, spacing: spec.lineSpacing) {
                ForEach(shown.indices, id: \.self) { index in
                    Text(shown[index])
                        .font(Typography.serif(spec.mainSize))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
            }

            Spacer(minLength: 0)

            HStack(alignment: .bottom, spacing: 10) {
                VStack(alignment: .leading, spacing: spec.bottomSpacing) {
                    if spec.showsRule {
                        HoyTintRule()
                            .stroke(style: StrokeStyle(lineWidth: spec.lineWidth, lineCap: .round))
                            .foregroundStyle(.primary)
                            .widgetAccentable()
                            .frame(width: spec.ruleLength, height: spec.ruleHeight)
                    }

                    Text(noLabel)
                        .font(Typography.sans(spec.labelSize))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }

                Spacer(minLength: 0)

                if spec.showsCup {
                    HoyTintCup()
                        .stroke(
                            style: StrokeStyle(
                                lineWidth: spec.lineWidth,
                                lineCap: .round,
                                lineJoin: .round
                            )
                        )
                        .foregroundStyle(.primary)
                        .widgetAccentable()
                        .frame(width: spec.cupWidth, height: spec.cupWidth * 0.74)
                }
            }
        }
        .padding(spec.padding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        // 색조 모드에는 진짜 `Text` 가 있지만, 라벨을 붙여 한 요소로 읽게 합니다.
        // (스크립트 줄·주요 문장·NO 를 조각조각 읽지 않도록 — 12/18 데일리 디벨롭 제안 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(voiceOverLabel)
        .accessibilityHint(WidgetAccessibility.hint)
    }

    private var voiceOverLabel: String {
        WidgetAccessibility.label(
            genre: entry.genre,
            number: entry.artworkNumber,
            dayKey: entry.dayKey,
            pending: entry.pending
        )
    }

    private var mainLines: [String] {
        if entry.pending {
            return ["오늘의 작품을", "준비하고 있어요"]
        }
        return entry.genre.arrivalMain
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map(String.init)
    }

    private var scriptLine: String {
        entry.pending ? "A new piece is on its way" : "A new piece has arrived"
    }

    private var noLabel: String {
        let month = KST.monthAbbreviation(of: entry.dayKey)
        let parts = entry.dayKey.split(separator: "-")
        let day = parts.count == 3 ? (Int(parts[2]) ?? 1) : 1
        let dayText = String(format: "%02d", day)
        if entry.pending {
            return "\(month) \(dayText)"
        }
        return "NO. \(String(format: "%02d", entry.artworkNumber))  ·  \(month) \(dayText)"
    }
}

// MARK: - 색조 모드 배치 값

struct HoyTintSpec {
    var padding: CGFloat = 14
    var stackSpacing: CGFloat = 7
    var lineSpacing: CGFloat = 3
    var bottomSpacing: CGFloat = 4
    var scriptSize: CGFloat = 12
    var mainSize: CGFloat = 15
    var labelSize: CGFloat = 7
    var ruleLength: CGFloat = 34
    var ruleHeight: CGFloat = 3
    var lineWidth: CGFloat = 1
    var cupWidth: CGFloat = 18
    var showsRule: Bool = true
    var showsCup: Bool = true

    static func spec(for family: WidgetFamily) -> HoyTintSpec {
        switch family {
        case .systemLarge:
            var spec = HoyTintSpec()
            spec.padding = 20
            spec.stackSpacing = 12
            spec.lineSpacing = 5
            spec.bottomSpacing = 6
            spec.scriptSize = 17
            spec.mainSize = 21
            spec.labelSize = 8
            spec.ruleLength = 46
            spec.ruleHeight = 4
            spec.lineWidth = 1.1
            spec.cupWidth = 26
            return spec

        case .systemSmall:
            var spec = HoyTintSpec()
            spec.padding = 13
            spec.stackSpacing = 5
            spec.lineSpacing = 2
            spec.scriptSize = 9
            spec.mainSize = 13
            spec.labelSize = 6
            spec.showsRule = false
            spec.showsCup = false
            return spec

        default:
            return HoyTintSpec()
        }
    }
}

/// 색조 모드의 얇은 구분선 — 1안의 손그림 수평선을 아주 단순하게 옮긴 것.
@available(iOS 18.0, *)
struct HoyTintRule: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let mid = rect.midY
        let steps = 8
        path.move(to: CGPoint(x: rect.minX, y: mid))
        for index in 1...steps {
            let t = CGFloat(index) / CGFloat(steps)
            path.addLine(
                to: CGPoint(
                    x: rect.minX + rect.width * t,
                    y: mid + sin(t * .pi * 2) * (rect.height / 2 - 0.5)
                )
            )
        }
        return path
    }
}

/// 색조 모드의 찻잔 선 드로잉 — 1안 위젯의 모티프만 남긴 한 획 구성.
@available(iOS 18.0, *)
struct HoyTintCup: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let body = CGRect(
            x: rect.minX,
            y: rect.minY + rect.height * 0.28,
            width: rect.width * 0.82,
            height: rect.height * 0.62
        )

        path.move(to: CGPoint(x: body.minX, y: body.minY))
        path.addLine(to: CGPoint(x: body.minX + body.width * 0.14, y: body.maxY))
        path.addLine(to: CGPoint(x: body.maxX - body.width * 0.14, y: body.maxY))
        path.addLine(to: CGPoint(x: body.maxX, y: body.minY))

        path.move(to: CGPoint(x: body.maxX, y: body.minY + body.height * 0.12))
        path.addQuadCurve(
            to: CGPoint(x: body.maxX - body.width * 0.04, y: body.minY + body.height * 0.62),
            control: CGPoint(x: rect.maxX + rect.width * 0.06, y: body.minY + body.height * 0.36)
        )

        path.move(to: CGPoint(x: body.midX - body.width * 0.1, y: body.minY - rect.height * 0.1))
        path.addQuadCurve(
            to: CGPoint(x: body.midX - body.width * 0.04, y: rect.minY),
            control: CGPoint(x: body.midX - body.width * 0.2, y: body.minY - rect.height * 0.06)
        )
        return path
    }
}

// MARK: - 1안 카드 (크기별 배치)

struct HoyWidgetCard: View {
    let entry: DailyArtWidgetEntry

    @Environment(\.widgetFamily) private var family

    var body: some View {
        GeometryReader { proxy in
            let spec = HoyLayout.spec(for: family)
            let scale = proxy.size.width / spec.width
            Canvas { context, _ in
                context.scaleBy(x: scale, y: scale)
                HoyPainter.draw(
                    &context,
                    spec: spec,
                    lines: lines,
                    scriptLine: scriptLine,
                    noLabel: noLabel
                )
            }
        }
        // 1안은 글자까지 Canvas 로 그려 접근성 요소가 하나도 없습니다 — 캔버스 전체를
        // 한 요소로 만들어 봉투 톤 라벨을 읽힙니다. 레이아웃·글자는 1px도 건드리지 않으며,
        // `.accessibilityElement` 는 탭 히트 영역을 바꾸지 않아 `.widgetURL` 딥링크도 그대로입니다.
        // (12/18 데일리 디벨롭 제안 2 · WWDC21 "SwiftUI Accessibility: Beyond the basics")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(voiceOverLabel)
        .accessibilityHint(WidgetAccessibility.hint)
    }

    /// 봉투 톤 — 작품 제목·작가명 없이 도착 안내·번호·날짜만. (`Shared/WidgetAccessibility.swift`)
    private var voiceOverLabel: String {
        WidgetAccessibility.label(
            genre: entry.genre,
            number: entry.artworkNumber,
            dayKey: entry.dayKey,
            pending: entry.pending
        )
    }

    private var lines: [String] {
        if entry.pending {
            return ["오늘의 작품을", "준비하고 있어요"]
        }
        return entry.genre.arrivalMain
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map(String.init)
    }

    private var scriptLine: String {
        entry.pending ? "A new piece is on its way" : "A new piece has arrived"
    }

    private var noLabel: String {
        let month = KST.monthAbbreviation(of: entry.dayKey)
        let parts = entry.dayKey.split(separator: "-")
        let day = parts.count == 3 ? (Int(parts[2]) ?? 1) : 1
        let dayText = String(format: "%02d", day)
        if entry.pending {
            return "\(month) \(dayText)"
        }
        return "NO. \(String(format: "%02d", entry.artworkNumber))  ·  \(month) \(dayText)"
    }
}

// MARK: - 배치 값

struct HoyDeco {
    var spiral = false
    var frame = false
    var star = false
    var wave = false
    var cup = false
    var mark = false
    var script = false
}

struct HoySpiral {
    var x: CGFloat = 0
    var y: CGFloat = 0
    var r0: CGFloat = 1
    var r1: CGFloat = 5
    var turns: CGFloat = 1.6
}

struct HoyFrame {
    var cx: CGFloat = 0
    var cy: CGFloat = 0
    var w: CGFloat = 20
    var h: CGFloat = 14
}

struct HoyPoint {
    var x: CGFloat = 0
    var y: CGFloat = 0
}

struct HoyWave {
    var x: CGFloat = 0
    var y: CGFloat = 0
    var length: CGFloat = 12
    var rise: CGFloat = 10
}

struct HoyCup {
    var cx: CGFloat = 0
    var cy: CGFloat = 0
    var w: CGFloat = 20
}

struct HoySpec {
    var width: CGFloat = 329
    var height: CGFloat = 155
    var card = CGRect(x: 35, y: 22, width: 259, height: 113)
    var stripe: CGFloat = 14
    var tapeWidth: CGFloat = 84
    var tapeHeight: CGFloat = 20
    var tapeTop: CGFloat = 13
    var deco = HoyDeco()
    var inkWidth: CGFloat = 0.95
    var spiral = HoySpiral(x: 50, y: 32, r0: 1.1, r1: 5, turns: 1.6)
    var frame = HoyFrame(cx: 164.5, cy: 40, w: 20, h: 14)
    var star = HoyPoint(x: 272, y: 33)
    var starRadius: CGFloat = 3
    var wave = HoyWave(x: 264, y: 42, length: 12, rise: 10)
    var scriptSize: CGFloat = 16
    var scriptTop: CGFloat = 28
    var mainSize: CGFloat = 16
    var mainTop: CGFloat = 54
    var mainLineHeight: CGFloat = 23
    var ruleY: CGFloat = 103
    var ruleHalf: CGFloat = 34
    var noSize: CGFloat = 6
    var noTop: CGFloat = 109
    var cup = HoyCup(cx: 254, cy: 123, w: 20)
    var markX: CGFloat = 48
    var markTop: CGFloat = 115
    var markSize: CGFloat = 9
}

enum HoyLayout {
    static func spec(for family: WidgetFamily) -> HoySpec {
        switch family {
        case .systemLarge:
            var spec = HoySpec()
            spec.width = 329
            spec.height = 345
            spec.card = CGRect(x: 52, y: 65, width: 225, height: 226)
            spec.stripe = 16.5
            spec.tapeWidth = 98
            spec.tapeHeight = 25
            spec.tapeTop = 55
            spec.deco = HoyDeco(spiral: true, frame: true, star: true, wave: true, cup: true, mark: true, script: true)
            spec.inkWidth = 1.15
            spec.spiral = HoySpiral(x: 76, y: 90, r0: 1.4, r1: 7.6, turns: 1.7)
            spec.frame = HoyFrame(cx: 164.5, cy: 99, w: 23, h: 16)
            spec.star = HoyPoint(x: 256, y: 118)
            spec.starRadius = 4.4
            spec.wave = HoyWave(x: 247, y: 129, length: 17, rise: 15)
            spec.scriptSize = 20
            spec.scriptTop = 112
            spec.mainSize = 21
            spec.mainTop = 157
            spec.mainLineHeight = 30
            spec.ruleY = 226
            spec.ruleHalf = 42
            spec.noSize = 7
            spec.noTop = 233
            spec.cup = HoyCup(cx: 244, cy: 262, w: 29)
            spec.markX = 68
            spec.markTop = 254
            spec.markSize = 14
            return spec

        case .systemSmall:
            var spec = HoySpec()
            spec.width = 155
            spec.height = 155
            spec.card = CGRect(x: 16, y: 20, width: 123, height: 115)
            spec.stripe = 12
            spec.tapeWidth = 62
            spec.tapeHeight = 16
            spec.tapeTop = 9
            spec.deco = HoyDeco(spiral: false, frame: false, star: false, wave: false, cup: true, mark: true, script: true)
            spec.inkWidth = 0.75
            spec.spiral = HoySpiral(x: 30, y: 31, r0: 0.8, r1: 3.4, turns: 1.6)
            spec.frame = HoyFrame(cx: 77.5, cy: 33, w: 18, h: 13)
            spec.star = HoyPoint(x: 128, y: 32)
            spec.starRadius = 2.4
            spec.wave = HoyWave(x: 124, y: 38, length: 9, rise: 8)
            spec.scriptSize = 11
            spec.scriptTop = 27
            spec.mainSize = 12
            spec.mainTop = 46
            spec.mainLineHeight = 17
            spec.ruleY = 86
            spec.ruleHalf = 26
            spec.noSize = 5.5
            spec.noTop = 91
            spec.cup = HoyCup(cx: 117, cy: 114, w: 14)
            spec.markX = 25
            spec.markTop = 110
            spec.markSize = 7
            return spec

        default:
            var spec = HoySpec()
            spec.width = 329
            spec.height = 155
            spec.card = CGRect(x: 35, y: 22, width: 259, height: 113)
            spec.stripe = 14
            spec.tapeWidth = 84
            spec.tapeHeight = 20
            spec.tapeTop = 13
            spec.deco = HoyDeco(spiral: true, frame: false, star: true, wave: false, cup: true, mark: true, script: true)
            spec.inkWidth = 0.95
            spec.spiral = HoySpiral(x: 50, y: 32, r0: 1.1, r1: 5, turns: 1.6)
            spec.frame = HoyFrame(cx: 164.5, cy: 40, w: 20, h: 14)
            spec.star = HoyPoint(x: 272, y: 33)
            spec.starRadius = 3
            spec.wave = HoyWave(x: 264, y: 42, length: 12, rise: 10)
            spec.scriptSize = 16
            spec.scriptTop = 28
            spec.mainSize = 16
            spec.mainTop = 54
            spec.mainLineHeight = 23
            spec.ruleY = 103
            spec.ruleHalf = 34
            spec.noSize = 6
            spec.noTop = 109
            spec.cup = HoyCup(cx: 254, cy: 123, w: 20)
            spec.markX = 48
            spec.markTop = 115
            spec.markSize = 9
            return spec
        }
    }
}

// MARK: - 그리기

enum HoyPainter {
    static func draw(
        _ context: inout GraphicsContext,
        spec: HoySpec,
        lines: [String],
        scriptLine: String,
        noLabel: String
    ) {
        drawFabric(&context, spec: spec)
        drawCard(&context, spec: spec)
        drawInkArt(&context, spec: spec)
        drawText(&context, spec: spec, lines: lines, scriptLine: scriptLine, noLabel: noLabel)
        drawTape(&context, spec: spec)
    }

    // MARK: 직조 배경

    private static func drawFabric(_ context: inout GraphicsContext, spec: HoySpec) {
        let width = spec.width
        let height = spec.height
        let period = spec.stripe
        let split = period * 0.46

        context.fill(
            Path(CGRect(x: 0, y: 0, width: width, height: height)),
            with: .color(Palette.hoyCream)
        )

        var x = -period
        while x < width + period {
            context.fill(
                Path(CGRect(x: x, y: 0, width: split, height: height)),
                with: .color(Palette.hoyBlue)
            )
            x += period
        }

        var edges = Path()
        x = -period
        while x < width + period {
            edges.move(to: CGPoint(x: x + split, y: 0))
            edges.addLine(to: CGPoint(x: x + split, y: height))
            x += period
        }
        context.stroke(edges, with: .color(Color(hex: 0x55677A).opacity(0.16)), lineWidth: 0.5)

        var weft = Path()
        var y: CGFloat = 1
        while y < height {
            weft.move(to: CGPoint(x: 0, y: y))
            weft.addLine(to: CGPoint(x: width, y: y))
            y += 2
        }
        context.stroke(weft, with: .color(Color.white.opacity(0.05)), lineWidth: 0.4)
    }

    // MARK: 코튼지 카드

    private static func drawCard(_ context: inout GraphicsContext, spec: HoySpec) {
        let card = spec.card

        let shadows: [(dx: CGFloat, dy: CGFloat, spread: CGFloat, alpha: Double)] = [
            (1, 2, 4, 0.04),
            (1.5, 3, 2, 0.07),
            (1.5, 3.5, 0.5, 0.1),
        ]
        for shadow in shadows {
            let rect = CGRect(
                x: card.minX + shadow.dx - shadow.spread * 0.5,
                y: card.minY + shadow.dy - shadow.spread * 0.3,
                width: card.width + shadow.spread,
                height: card.height + shadow.spread
            )
            context.fill(Path(rect), with: .color(Color(hex: 0x2A1D16).opacity(shadow.alpha)))
        }

        context.fill(Path(card), with: .color(Palette.hoyCard))

        var random = PaperRandom(seed: 11)
        for _ in 0..<10 {
            let width = card.width * random.range(0.16, 0.36)
            let height = card.height * random.range(0.10, 0.26)
            let x = card.minX + random.range(1, max(2, card.width - width - 1))
            let y = card.minY + random.range(1, max(2, card.height - height - 1))
            let color = random.next() > 0.45 ? Color.white : Color(hex: 0x8C7A60)
            context.fill(
                Path(ellipseIn: CGRect(x: x, y: y, width: width, height: height)),
                with: .color(color.opacity(0.03))
            )
        }

        var fiberRandom = PaperRandom(seed: 23)
        var fibers = Path()
        let rawCount = Int(((card.width * card.height) / 900).rounded())
        let count = min(max(rawCount, 12), 400)
        for _ in 0..<count {
            let x0 = card.minX + 3 + fiberRandom.range(0, max(1, card.width - 6))
            let y0 = card.minY + 3 + fiberRandom.range(0, max(1, card.height - 6))
            let length = fiberRandom.range(1.4, 4.6)
            let angle = fiberRandom.range(-0.35, 0.35)
            fibers.move(to: CGPoint(x: x0, y: y0))
            fibers.addLine(to: CGPoint(x: x0 + length * cos(angle), y: y0 + length * sin(angle)))
        }
        context.stroke(fibers, with: .color(Color(hex: 0x9A8668).opacity(0.10)), lineWidth: 0.35)

        context.stroke(
            Path(CGRect(x: card.minX + 0.5, y: card.minY + 0.5, width: card.width - 1, height: card.height - 1)),
            with: .color(Palette.hoyCardRule.opacity(0.16)),
            lineWidth: 0.6
        )
    }

    // MARK: 손그림 장식

    private static func drawInkArt(_ context: inout GraphicsContext, spec: HoySpec) {
        let ink = spec.inkWidth

        if spec.deco.spiral {
            sketch(
                &context,
                spiral(cx: spec.spiral.x, cy: spec.spiral.y, r0: spec.spiral.r0, r1: spec.spiral.r1, turns: spec.spiral.turns),
                seed: 101,
                width: ink,
                alpha: 0.88,
                jitter: 0.28,
                passes: 2
            )
        }

        if spec.deco.frame {
            let strokes = frameStrokes(cx: spec.frame.cx, cy: spec.frame.cy, w: spec.frame.w, h: spec.frame.h)
            for (index, points) in strokes.enumerated() {
                sketch(
                    &context,
                    points,
                    seed: UInt32(110 + index),
                    width: ink * (index == 0 ? 1 : 0.7),
                    alpha: 0.85,
                    jitter: 0.14,
                    passes: index == 0 ? 2 : 1
                )
            }
        }

        if spec.deco.star {
            sketch(
                &context,
                star(cx: spec.star.x, cy: spec.star.y, r: spec.starRadius),
                seed: 130,
                width: ink * 0.8,
                alpha: 0.8,
                jitter: 0.12,
                passes: 1
            )
        }

        if spec.deco.wave {
            var points: [CGPoint] = []
            for index in 0...14 {
                let t = CGFloat(index) / 14
                points.append(
                    CGPoint(
                        x: spec.wave.x - t * spec.wave.length,
                        y: spec.wave.y + t * spec.wave.rise + sin(t * 3.1) * 1.2
                    )
                )
            }
            sketch(&context, points, seed: 131, width: ink * 0.7, alpha: 0.75, jitter: 0.14, passes: 1)
        }

        if spec.deco.cup {
            let strokes = cupStrokes(cx: spec.cup.cx, cy: spec.cup.cy, w: spec.cup.w)
            for (index, points) in strokes.enumerated() {
                sketch(
                    &context,
                    points,
                    seed: UInt32(120 + index),
                    width: ink * (index < 2 ? 1 : 0.75),
                    alpha: 0.85,
                    jitter: 0.16,
                    passes: index < 2 ? 2 : 1
                )
            }
        }
    }

    // MARK: 글자

    private static func drawText(
        _ context: inout GraphicsContext,
        spec: HoySpec,
        lines: [String],
        scriptLine: String,
        noLabel: String
    ) {
        if spec.deco.script {
            drawCentered(
                &context,
                text: scriptLine,
                centerX: spec.card.midX,
                top: spec.scriptTop,
                font: Typography.script(spec.scriptSize),
                color: Palette.hoyInk.opacity(0.95),
                width: spec.card.width - 10
            )
        }

        for (index, line) in lines.prefix(2).enumerated() {
            drawCentered(
                &context,
                text: line,
                centerX: spec.card.midX,
                top: spec.mainTop + CGFloat(index) * spec.mainLineHeight,
                font: Typography.serif(spec.mainSize),
                color: Palette.hoyInk,
                width: spec.card.width - 8
            )
        }

        var rulePoints: [CGPoint] = []
        for index in 0...18 {
            let t = CGFloat(index) / 18
            rulePoints.append(
                CGPoint(
                    x: spec.card.midX - spec.ruleHalf + t * spec.ruleHalf * 2,
                    y: spec.ruleY + sin(t * 6.2) * 0.7
                )
            )
        }
        sketch(&context, rulePoints, seed: 140, width: spec.inkWidth, alpha: 0.9, jitter: 0.16, passes: 1)

        drawCentered(
            &context,
            text: noLabel,
            centerX: spec.card.midX,
            top: spec.noTop,
            font: Typography.sans(spec.noSize),
            color: Palette.hoyInkSoft.opacity(0.92),
            width: spec.card.width - 8
        )

        if spec.deco.mark {
            drawLeading(
                &context,
                text: "haru han jeom",
                x: spec.markX,
                top: spec.markTop,
                font: Typography.script(spec.markSize),
                color: Palette.hoyMark.opacity(0.62),
                width: spec.card.width * 0.6
            )
        }
    }

    private static func drawCentered(
        _ context: inout GraphicsContext,
        text: String,
        centerX: CGFloat,
        top: CGFloat,
        font: Font,
        color: Color,
        width: CGFloat
    ) {
        guard !text.isEmpty else { return }
        let resolved = context.resolve(Text(text).font(font).foregroundColor(color))
        let size = resolved.measure(in: CGSize(width: width, height: .greatestFiniteMagnitude))
        context.draw(resolved, at: CGPoint(x: centerX, y: top + size.height / 2), anchor: .center)
    }

    private static func drawLeading(
        _ context: inout GraphicsContext,
        text: String,
        x: CGFloat,
        top: CGFloat,
        font: Font,
        color: Color,
        width: CGFloat
    ) {
        guard !text.isEmpty else { return }
        let resolved = context.resolve(Text(text).font(font).foregroundColor(color))
        let size = resolved.measure(in: CGSize(width: width, height: .greatestFiniteMagnitude))
        context.draw(resolved, at: CGPoint(x: x, y: top + size.height / 2), anchor: .leading)
    }

    // MARK: 테이프

    private static func drawTape(_ context: inout GraphicsContext, spec: HoySpec) {
        let x0 = spec.card.midX - spec.tapeWidth / 2
        let y0 = spec.tapeTop
        let tapeWidth = spec.tapeWidth
        let tapeHeight = spec.tapeHeight
        let teeth = 8
        let tooth = min(1.6, tapeHeight * 0.1)

        var points: [CGPoint] = []
        points.append(CGPoint(x: x0, y: y0 + 0.4))
        points.append(CGPoint(x: x0 + tapeWidth * 0.35, y: y0 - 0.3))
        points.append(CGPoint(x: x0 + tapeWidth * 0.70, y: y0 + 0.5))
        points.append(CGPoint(x: x0 + tapeWidth, y: y0 + 0.2))
        for index in 1...teeth {
            let x = x0 + tapeWidth - (index % 2 == 1 ? tooth : 0.2)
            points.append(CGPoint(x: x, y: y0 + tapeHeight * CGFloat(index) / CGFloat(teeth)))
        }
        points.append(CGPoint(x: x0 + tapeWidth * 0.62, y: y0 + tapeHeight - 0.2))
        points.append(CGPoint(x: x0 + tapeWidth * 0.30, y: y0 + tapeHeight + 0.4))
        points.append(CGPoint(x: x0, y: y0 + tapeHeight - 0.3))
        for index in stride(from: teeth - 1, through: 1, by: -1) {
            let x = x0 + (index % 2 == 1 ? tooth : 0.2)
            points.append(CGPoint(x: x, y: y0 + tapeHeight * CGFloat(index) / CGFloat(teeth)))
        }

        var shadow = Path()
        shadow.move(to: CGPoint(x: points[0].x + 0.8, y: points[0].y + 2.2))
        for point in points.dropFirst() {
            shadow.addLine(to: CGPoint(x: point.x + 0.8, y: point.y + 2.2))
        }
        shadow.closeSubpath()
        context.fill(shadow, with: .color(Color(hex: 0x2A1216).opacity(0.18)))

        var tapePath = Path()
        tapePath.move(to: points[0])
        for point in points.dropFirst() {
            tapePath.addLine(to: point)
        }
        tapePath.closeSubpath()
        context.fill(tapePath, with: .color(Palette.hoyTape))

        let foldX = x0 + tapeWidth * 0.46
        let slant = tapeHeight * 0.16
        var fold = Path()
        fold.move(to: CGPoint(x: x0, y: y0))
        fold.addLine(to: CGPoint(x: foldX, y: y0))
        fold.addLine(to: CGPoint(x: foldX + slant, y: y0 + tapeHeight))
        fold.addLine(to: CGPoint(x: x0, y: y0 + tapeHeight))
        fold.closeSubpath()
        context.fill(fold, with: .color(Palette.hoyTapeFold.opacity(0.18)))

        strokeLine(
            &context,
            [CGPoint(x: foldX, y: y0), CGPoint(x: foldX + slant, y: y0 + tapeHeight)],
            color: Color(hex: 0xFFE9DE),
            alpha: 0.32,
            width: 0.5
        )
        strokeLine(
            &context,
            [CGPoint(x: foldX + slant + 0.8, y: y0), CGPoint(x: foldX + slant * 2 + 0.8, y: y0 + tapeHeight)],
            color: Palette.hoyTapeFold,
            alpha: 0.35,
            width: 0.5
        )

        var grainRandom = PaperRandom(seed: 5)
        var grain = Path()
        let grainCount = max(4, Int((tapeWidth / 12).rounded()))
        for _ in 0..<grainCount {
            let gx = x0 + grainRandom.range(2, max(3, tapeWidth - 2))
            let gy = y0 + grainRandom.range(0.5, tapeHeight * 0.5)
            grain.move(to: CGPoint(x: gx, y: gy))
            grain.addLine(
                to: CGPoint(
                    x: gx + grainRandom.jitter(1),
                    y: gy + grainRandom.range(tapeHeight * 0.3, tapeHeight * 0.8)
                )
            )
        }
        context.stroke(grain, with: .color(Color(hex: 0xFFFAF5).opacity(0.10)), lineWidth: 0.4)

        strokeLine(
            &context,
            [CGPoint(x: x0 + 4, y: y0 + 0.9), CGPoint(x: x0 + tapeWidth * 0.42, y: y0 + 0.4)],
            color: Color(hex: 0xFFDCD2),
            alpha: 0.18,
            width: 0.5
        )
        strokeLine(
            &context,
            [CGPoint(x: x0 + 3, y: y0 + tapeHeight - 0.7), CGPoint(x: x0 + tapeWidth - 3, y: y0 + tapeHeight - 0.9)],
            color: Palette.hoyTapeFold,
            alpha: 0.3,
            width: 0.5
        )
    }

    private static func strokeLine(
        _ context: inout GraphicsContext,
        _ points: [CGPoint],
        color: Color,
        alpha: Double,
        width: CGFloat
    ) {
        guard points.count > 1 else { return }
        var path = Path()
        path.move(to: points[0])
        for point in points.dropFirst() {
            path.addLine(to: point)
        }
        context.stroke(path, with: .color(color.opacity(alpha)), lineWidth: width)
    }

    // MARK: 손그림 선

    private static func sketch(
        _ context: inout GraphicsContext,
        _ points: [CGPoint],
        seed: UInt32,
        width: CGFloat,
        alpha: Double,
        jitter: CGFloat,
        passes: Int
    ) {
        guard points.count > 1 else { return }
        var random = PaperRandom(seed: seed)
        for pass in 0..<passes {
            let amplitude = jitter * (1 + CGFloat(pass) * 1.6)
            var path = Path()
            for (index, point) in points.enumerated() {
                let x = point.x + random.jitter(amplitude)
                let y = point.y + random.jitter(amplitude)
                if index == 0 {
                    path.move(to: CGPoint(x: x, y: y))
                } else {
                    path.addLine(to: CGPoint(x: x, y: y))
                }
            }
            let passAlpha = pass == 0 ? alpha : min(1, alpha * 0.5)
            let passWidth = pass == 0 ? width : max(0.4, width * 0.6)
            context.stroke(path, with: .color(Palette.hoyInk.opacity(passAlpha)), lineWidth: passWidth)
        }
    }

    // MARK: 도형 점 계산

    private static func spiral(cx: CGFloat, cy: CGFloat, r0: CGFloat, r1: CGFloat, turns: CGFloat) -> [CGPoint] {
        var points: [CGPoint] = []
        let steps = 48
        for index in 0...steps {
            let t = CGFloat(index) / CGFloat(steps)
            let angle = t * .pi * 2 * turns
            let radius = r0 + (r1 - r0) * t
            points.append(CGPoint(x: cx + radius * cos(angle), y: cy + radius * sin(angle)))
        }
        return points
    }

    private static func star(cx: CGFloat, cy: CGFloat, r: CGFloat) -> [CGPoint] {
        var points: [CGPoint] = []
        let steps = 64
        for index in 0...steps {
            let angle = CGFloat(index) / CGFloat(steps) * .pi * 2
            let radius = r * (0.14 + 0.86 * pow(abs(cos(2 * angle)), 2.4))
            points.append(CGPoint(x: cx + radius * cos(angle), y: cy + radius * sin(angle)))
        }
        return points
    }

    private static func arc(
        cx: CGFloat,
        cy: CGFloat,
        radius: CGFloat,
        from start: CGFloat,
        to end: CGFloat,
        ry: CGFloat? = nil,
        count: Int = 28
    ) -> [CGPoint] {
        var points: [CGPoint] = []
        for index in 0...count {
            let degrees = start + (end - start) * CGFloat(index) / CGFloat(count)
            let radians = degrees * .pi / 180
            points.append(
                CGPoint(
                    x: cx + radius * cos(radians),
                    y: cy + (ry ?? radius) * sin(radians)
                )
            )
        }
        return points
    }

    private static func frameStrokes(cx: CGFloat, cy: CGFloat, w: CGFloat, h: CGFloat) -> [[CGPoint]] {
        let x0 = cx - w / 2
        let y0 = cy - h / 2
        let x1 = cx + w / 2
        let y1 = cy + h / 2
        let inset = max(1.4, w * 0.09)
        let horizon = y1 - inset - h * 0.22

        var strokes: [[CGPoint]] = []
        strokes.append([
            CGPoint(x: x0, y: y0), CGPoint(x: x1, y: y0), CGPoint(x: x1, y: y1),
            CGPoint(x: x0, y: y1), CGPoint(x: x0, y: y0),
        ])
        strokes.append([
            CGPoint(x: x0 + inset, y: y0 + inset), CGPoint(x: x1 - inset, y: y0 + inset),
            CGPoint(x: x1 - inset, y: y1 - inset), CGPoint(x: x0 + inset, y: y1 - inset),
            CGPoint(x: x0 + inset, y: y0 + inset),
        ])
        strokes.append([
            CGPoint(x: x0 + inset + 0.8, y: horizon), CGPoint(x: x1 - inset - 0.8, y: horizon),
        ])
        strokes.append([
            CGPoint(x: x0 + inset + 1, y: horizon),
            CGPoint(x: x0 + w * 0.42, y: y0 + inset + h * 0.18),
            CGPoint(x: x0 + w * 0.62, y: horizon),
        ])
        strokes.append(arc(cx: x1 - inset - w * 0.2, cy: y0 + inset + h * 0.3, radius: max(1.1, w * 0.055), from: 0, to: 360, count: 20))
        return strokes
    }

    private static func cupStrokes(cx: CGFloat, cy: CGFloat, w: CGFloat) -> [[CGPoint]] {
        let h = w * 0.74
        let x0 = cx - w / 2
        let x1 = cx + w / 2
        let y0 = cy - h / 2
        let y1 = cy + h / 2
        let top = y0 + h * 0.3

        var strokes: [[CGPoint]] = []
        strokes.append([
            CGPoint(x: x0, y: top),
            CGPoint(x: x0 + w * 0.11, y: y1 - h * 0.13),
            CGPoint(x: x1 - w * 0.11, y: y1 - h * 0.13),
            CGPoint(x: x1, y: top),
        ])
        strokes.append(arc(cx: cx, cy: top, radius: w / 2, from: 180, to: 360, ry: h * 0.095, count: 22))
        strokes.append(arc(cx: cx, cy: top, radius: w / 2, from: 0, to: 165, ry: h * 0.095, count: 22))
        strokes.append(arc(cx: x1 - w * 0.01, cy: top + h * 0.3, radius: w * 0.15, from: -85, to: 80, ry: h * 0.19, count: 22))
        strokes.append(arc(cx: cx, cy: y1 - h * 0.03, radius: w * 0.6, from: 5, to: 175, ry: h * 0.11, count: 22))

        for index in 0..<2 {
            let offset = index == 0 ? -0.16 : 0.1
            var steam: [CGPoint] = []
            for step in 0...16 {
                let t = CGFloat(step) / 16
                steam.append(
                    CGPoint(
                        x: cx + w * offset + sin(t * 2.6) * (h * 0.07),
                        y: top - h * 0.1 - t * h * 0.36
                    )
                )
            }
            strokes.append(steam)
        }
        return strokes
    }
}
