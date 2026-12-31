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
//  아직 오늘의 카드를 뽑지 않았을 때(봉투)는 작품 이미지·제목·작가명을 보여 주지 않습니다(봉투 톤 유지).
//
//  열린 상태 미니멀 프리뷰 — 2026-12-26 사용자 선택 '✨ 미니멀 — 작품 사진이 카드 꽉 차게 + 하단에 작게 제목만'
//    2026-12-26 (2차) — 「보름달」 입체사진이 좌우로 잘려 나간 제보 → 작품은 절대 자르지 않습니다.
//    · 오늘의 카드를 한 번 뽑으면(`drawnDay == dayKey`) 위젯이 봉투 대신 오늘 작품을 최소한으로 보여 줍니다.
//    · 회화·사진·조각 — App Group 의 프리뷰 이미지(`WidgetPreviewStore`)를 비율 그대로 `scaledToFit` 으로
//      위젯 안에 맞춥니다(가로로 긴 작품은 가로가, 세로로 긴 작품은 세로가 fit). 남는 자리는 코튼지
//      (`Palette.hoyCard`) 바탕이고, 작품 아래 코튼지 위에 작게 제목만(한 줄, … 말줄임 · `Palette.hoyInkSoft`).
//    · 문학 — 코튼지 한 장에 발췌 앞 1~2줄을 가운데 두고, 아래에 작게 제목만(줄 수를 넘으면 … 말줄임).
//    · 아직 안 뽑았거나 준비 중이거나 보여 줄 그림·발췌가 없으면 1안 오리지널 봉투(`HoyWidgetCard`) 그대로.
//    · 다음 날 자정(KST)이 지나면 새 날짜의 작품은 아직 뽑지 않았으므로 저절로 봉투로 돌아갑니다.
//
//  iOS 18 홈 화면 색조(Tinted / .accented) 모드 — 12/12 합의 ②
//    · .fullColor(기본)는 위 1안 오리지널(열렸으면 미니멀 프리뷰)을 그대로 유지합니다.
//    · .accented 에서는 Canvas 없이 전경 글자·선 심볼만 남긴 단순 구성으로 분기합니다.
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
    /// 작품 제목 — 열린 상태(미니멀 프리뷰·색조 모드)에서만 보여 줍니다. 봉투는 쓰지 않습니다.
    var title: String = ""
    /// 문학 발췌 1~2줄(`WidgetExcerpt.snippet`). 문학이 아니면 빈 문자열.
    var excerpt: String = ""
    /// 오늘의 카드를 뽑아 열린 상태인지 — `WidgetPreviewStore.isOpened` 로 정합니다.
    var isOpened: Bool = false
    /// App Group 에 줄여 저장한 프리뷰 이미지(회화·사진·조각, 열린 상태에서만).
    var previewImage: UIImage? = nil
}

extension DailyArtWidgetEntry {
    /// 열린 상태에서 그릴 프리뷰의 종류 — 열렸어도 그림·발췌가 없으면 `.sealed`(봉투).
    var openedPreviewKind: WidgetOpenedPreviewKind {
        WidgetPreviewStore.openedPreviewKind(
            isOpened: isOpened && !pending,
            genre: genre,
            hasPreviewImage: previewImage != nil,
            excerpt: excerpt
        )
    }

    /// 봉투 대신 미니멀 프리뷰를 그리는지.
    var showsOpenedPreview: Bool { openedPreviewKind != .sealed }

    /// 열린 프리뷰(그림·문학 모두) — 코튼지 한 장이 위젯 전체를 채웁니다.
    var openedPaperFill: Bool { openedPreviewKind != .sealed }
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
        completion(makeEntry(for: Date(), dataset: ArtworkStore.loadDataset(), drawnDay: ArtworkStore.drawnDay()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<DailyArtWidgetEntry>) -> Void) {
        let now = Date()
        let dataset = ArtworkStore.loadDataset()
        let drawnDay = ArtworkStore.drawnDay()

        // 오늘 + 다음 이틀. 자정 갱신이 지연돼도 카드가 하루 늦게 바뀌지 않습니다.
        // (날짜 계산은 `WidgetTimeline` 순수 함수 — 고정 KST 시각 테스트가 같은 경로를 검증합니다)
        let entries = WidgetTimeline.slots(now: now, dataset: dataset).map {
            makeEntry(for: $0, dataset: dataset, drawnDay: drawnDay)
        }

        let refresh = KST.nextMidnight(after: now)
        completion(Timeline(entries: entries, policy: .after(refresh)))
    }

    private func makeEntry(for date: Date, dataset: Dataset, drawnDay: String?) -> DailyArtWidgetEntry {
        makeEntry(for: WidgetTimeline.slot(for: date, dataset: dataset), dataset: dataset, drawnDay: drawnDay)
    }

    private func makeEntry(for slot: WidgetTimeline.Slot, dataset: Dataset, drawnDay: String?) -> DailyArtWidgetEntry {
        let date = slot.date
        guard let resolved = slot.resolved else {
            return DailyArtWidgetEntry(
                date: date,
                dayKey: slot.dayKey,
                genre: .painting,
                artworkNumber: 0,
                total: 0,
                pending: true
            )
        }
        let pending = slot.pending
        let opened = WidgetPreviewStore.isOpened(
            drawnDay: drawnDay,
            dayKey: resolved.shownDay,
            pending: pending,
            now: date
        )
        let entry = resolved.entry
        // 문학은 발췌 앞 1~2줄, 시각 장르는 App Group 의 프리뷰 이미지를 열린 상태에서만 씁니다.
        let excerpt = entry.isLiterature ? WidgetExcerpt.snippet(from: entry.extras?.textExcerpt) : ""
        let previewImage: UIImage?
        if opened, WidgetPreviewStore.usesPreviewImage(for: entry.genre) {
            previewImage = WidgetPreviewStore.loadPreview(for: resolved.shownDay)
        } else {
            previewImage = nil
        }
        return DailyArtWidgetEntry(
            date: date,
            dayKey: resolved.shownDay,
            genre: entry.genre,
            artworkNumber: resolved.index + 1,
            total: resolved.total,
            pending: pending,
            title: entry.title,
            excerpt: excerpt,
            isOpened: opened,
            previewImage: previewImage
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
                HoyFullColorCard(entry: entry)
                    .widgetURL(URL(string: "dailyart://day/\(entry.dayKey)"))
                    .containerBackground(for: .widget) {
                        entry.openedPaperFill ? Palette.hoyCard : Palette.hoyCream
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
///  · `.fullColor` — 기본 모드. 아직 뽑지 않았으면 1안 오리지널(`HoyWidgetCard`)을 그대로,
///    오늘의 카드를 뽑았으면 미니멀 프리뷰(`HoyOpenedCard`)를 그립니다(`HoyFullColorCard`).
///    봉투의 스트라이프·코튼지 카드·버건디 테이프·손그림·AppleMyungjo는 불변입니다.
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
                HoyFullColorCard(entry: entry)
            default:
                HoyTintedCard(entry: entry)
            }
        }
        .widgetURL(URL(string: "dailyart://day/\(entry.dayKey)"))
        .containerBackground(for: .widget) { containerFill }
    }

    /// 기본 모드는 열린 프리뷰(그림·문학)면 코튼지 한 장, 아니면 1안의 크림 바탕 그대로.
    /// 색조 모드는 시스템 색이 드러나도록 투명하게 둡니다.
    @ViewBuilder
    private var containerFill: some View {
        switch renderingMode {
        case .fullColor:
            entry.openedPaperFill ? Palette.hoyCard : Palette.hoyCream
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

            if entry.isOpened {
                // 열린 상태 — 봉투 문구 대신 작품 제목만 깔끔하게 (Canvas 없이, 넘치면 … 말줄임).
                Text(entry.title)
                    .font(Typography.serif(spec.mainSize))
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.leading)
                    .lineLimit(spec.openedTitleLineLimit)
                    .truncationMode(.tail)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                VStack(alignment: .leading, spacing: spec.lineSpacing) {
                    ForEach(shown.indices, id: \.self) { index in
                        Text(shown[index])
                            .font(Typography.serif(spec.mainSize))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                    }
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
        if entry.isOpened {
            return WidgetAccessibility.openedLabel(title: entry.title, genre: entry.genre)
        }
        return WidgetAccessibility.label(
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
    /// 열린 상태 제목의 줄 수 — 넘치면 `truncationMode(.tail)` 로 … 말줄임.
    var openedTitleLineLimit: Int = 2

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

// MARK: - 전체 색(기본) 카드 — 봉투 또는 열린 미니멀 프리뷰

/// `.fullColor`(그리고 iOS 17 이하) 기본 모드의 카드.
/// 아직 안 뽑았거나 보여 줄 그림·발췌가 없으면 1안 오리지널 봉투(`HoyWidgetCard`)를 한 픽셀도 바꾸지 않고,
/// 오늘의 카드를 뽑았으면 작품을 최소한으로 보여 주는 `HoyOpenedCard`를 그립니다.
struct HoyFullColorCard: View {
    let entry: DailyArtWidgetEntry

    var body: some View {
        if entry.showsOpenedPreview {
            HoyOpenedCard(entry: entry)
        } else {
            HoyWidgetCard(entry: entry)
        }
    }
}

// MARK: - 열린 상태 미니멀 프리뷰 (2026-12-26, 사용자 선택 '✨ 미니멀')

/// 열린 상태 위젯의 크기별 글자·여백. 글자를 억지로 줄이지 않고 `lineLimit` 과
/// `truncationMode(.tail)` 로 말줄임합니다 — 제목·발췌 모두 같은 규칙입니다.
struct HoyOpenedSpec {
    var titleSize: CGFloat = 14
    var excerptSize: CGFloat = 14
    var excerptLineLimit: Int = 3
    var excerptLineSpacing: CGFloat = 5
    var horizontalPadding: CGFloat = 20
    var bottomPadding: CGFloat = 14
    var topPadding: CGFloat = 18
    var quoteTitleSpacing: CGFloat = 8
    /// 그림 둘레의 작은 여백 — 위젯 둥근 모서리와 작품 모서리가 부딪히지 않을 만큼만 두고,
    /// 그림이 남은 자리를 최대한 차지하게 합니다.
    var artworkInset: CGFloat = 12
    /// 그림과 아래 제목 사이의 간격.
    var artworkTitleSpacing: CGFloat = 7

    static func spec(for family: WidgetFamily) -> HoyOpenedSpec {
        switch family {
        case .systemSmall:
            var spec = HoyOpenedSpec()
            spec.titleSize = 12.5
            spec.excerptSize = 11.5
            spec.excerptLineLimit = 3
            spec.excerptLineSpacing = 4
            spec.horizontalPadding = 12
            spec.bottomPadding = 12
            spec.topPadding = 14
            spec.quoteTitleSpacing = 5
            spec.artworkInset = 8
            spec.artworkTitleSpacing = 4
            return spec

        case .systemLarge:
            var spec = HoyOpenedSpec()
            spec.titleSize = 18
            spec.excerptSize = 16
            spec.excerptLineLimit = 5
            spec.excerptLineSpacing = 8
            spec.horizontalPadding = 26
            spec.bottomPadding = 24
            spec.topPadding = 28
            spec.quoteTitleSpacing = 12
            spec.artworkInset = 14
            spec.artworkTitleSpacing = 10
            return spec

        default:
            return HoyOpenedSpec()
        }
    }
}

/// 오늘의 카드를 한 번 뽑은 뒤(=`drawnDay == dayKey`)의 위젯 — 봉투 없이 작품만 최소한으로.
///  · 회화·사진·조각 — 프리뷰 이미지를 자르지 않고 비율 그대로 `scaledToFit` 으로 위젯 안에 맞춥니다
///    (가로로 긴 작품은 가로가, 세로로 긴 작품은 세로가 fit). 남는 자리는 코튼지(`Palette.hoyCard`) 바탕,
///    작품 아래 그 바탕 위에 작게 제목만(한 줄, … 말줄임 · `Palette.hoyInkSoft`).
///    스트라이프·마스킹 테이프·손그림·어두운 그라데이션·사진 위 글씨 없음.
///  · 문학 — 코튼지 한 장(`Palette.hoyCard`) 에 발췌 1~2줄을 가운데 두고, 아래에 작게 제목만.
///    발췌가 길면 `lineLimit` 과 `truncationMode(.tail)` 로 … 말줄임(글자를 줄이지 않음).
struct HoyOpenedCard: View {
    let entry: DailyArtWidgetEntry

    @Environment(\.widgetFamily) private var family

    var body: some View {
        let spec = HoyOpenedSpec.spec(for: family)
        Group {
            switch entry.openedPreviewKind {
            case .artwork:
                if let image = entry.previewImage {
                    artworkPreview(image, spec: spec)
                }
            case .literature:
                literaturePreview(spec: spec)
            case .sealed:
                EmptyView()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(voiceOverLabel)
        .accessibilityHint(WidgetAccessibility.hint)
    }

    /// 열린 상태 VoiceOver — 도착 안내 대신 작품 제목과 장르를 읽습니다.
    private var voiceOverLabel: String {
        WidgetAccessibility.openedLabel(title: entry.title, genre: entry.genre)
    }

    // MARK: 회화·사진·조각 — 비율 그대로 전체가 보이는 작품 + 아래 제목

    /// 작품은 절대 잘리지 않습니다. 가로로 긴 작품은 가로가 위젯 너비에, 세로로 긴 작품은 세로가
    /// 남은 높이에 맞도록 `scaledToFit` 으로 비율을 지켜 전체를 보여 줍니다.
    /// 남는 자리는 문학 카드와 같은 코튼지(`Palette.hoyCard`) 바탕이고, 제목은 사진 위가 아니라
    /// 작품 아래 코튼지 위에 세리프 `Palette.hoyInkSoft` 로 한 줄만(… 말줄임) 둡니다.
    private func artworkPreview(_ image: UIImage, spec: HoyOpenedSpec) -> some View {
        VStack(spacing: spec.artworkTitleSpacing) {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, spec.artworkInset)
                .padding(.top, spec.artworkInset)

            Text(entry.title)
                .font(Typography.serif(spec.titleSize))
                .foregroundStyle(Palette.hoyInkSoft)
                .multilineTextAlignment(.center)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.horizontal, spec.horizontalPadding)
                .padding(.bottom, spec.bottomPadding)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Palette.hoyCard)
    }

    // MARK: 문학 — 코튼지 한 장 + 발췌 + 하단 제목

    private func literaturePreview(spec: HoyOpenedSpec) -> some View {
        VStack(spacing: 0) {
            Spacer(minLength: spec.topPadding)

            Text(entry.excerpt)
                .font(Typography.serif(spec.excerptSize))
                .foregroundStyle(Palette.hoyInk)
                .multilineTextAlignment(.center)
                .lineSpacing(spec.excerptLineSpacing)
                .lineLimit(spec.excerptLineLimit)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity)

            Spacer(minLength: spec.quoteTitleSpacing)

            Text(entry.title)
                .font(Typography.serif(spec.titleSize))
                .foregroundStyle(Palette.hoyInkSoft)
                .multilineTextAlignment(.center)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.bottom, spec.bottomPadding)
        }
        .padding(.horizontal, spec.horizontalPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Palette.hoyCard)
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
