//
//  WidgetPreviewSync.swift
//  하루 한 점 (Daily Masterpiece) — 위젯 미니멀 프리뷰 캐시 + 타임라인 새로 고침 (앱 타깃 전용)
//
//  2026-12-26 — 오늘의 카드를 뽑으면(`drawnDay == 오늘`) 홈 화면 위젯이 봉투 대신 오늘 작품을
//  최소한으로 보여 줍니다. 위젯은 네트워크를 쓰지 않으므로, 앱이 이미 받아 둔 작품 이미지를
//  App Group 에 줄여 저장(`WidgetPreviewStore.savePreview`)하고 `WidgetCenter` 로 타임라인을 새로 고칩니다.
//
//  두 길로 불립니다.
//   ① `DailyArtModel.markDrawn` → `markOpened` — 카드를 뽑은 순간. 이미 받아 둔 이미지(메모리 → 디스크)가
//      있으면 바로 저장합니다. 아직 이미지가 오지 않았으면 저장하지 못하고, 아래 ②가 이어서 저장합니다.
//   ② `ArtworkImageView.onLoaded` → `cacheIfOpened` — 그림이 화면에 도착한 순간. 카드를 뽑기 전에
//      이미지가 먼저 도착해 있던 경우에도 여기서 한 번 저장하고 타임라인을 새로 고칩니다.
//  이미 프리뷰가 있으면 아무것도 하지 않습니다 — 하루에 여러 번 새로 고치지 않습니다.
//
//  `Shared` 에 두지 않는 이유: `WidgetCenter` 는 앱에서만 씁니다(위젯 익스텐션에는 타임라인을 새로 고칠 대상이 없음).
//

import Foundation
import UIKit
import WidgetKit

@MainActor
enum WidgetPreviewSync {
    /// 그림이 도착했을 때 — 오늘의 카드를 이미 뽑은 날이고, 시각 장르이고, 아직 프리뷰가 없을 때만
    /// 저장하고 위젯 타임라인을 새로 고칩니다. 저장했으면 true.
    @discardableResult
    static func cacheIfOpened(day: String, genre: Genre, image: UIImage, now: Date = Date()) -> Bool {
        guard isToday(day, now: now),
              WidgetPreviewStore.usesPreviewImage(for: genre),
              WidgetPreviewStore.isOpened(
                  drawnDay: ArtworkStore.drawnDay(),
                  dayKey: day,
                  pending: false,
                  now: now
              ),
              !WidgetPreviewStore.hasPreview(for: day),
              WidgetPreviewStore.savePreview(image, for: day) else { return false }
        reloadWidgets()
        return true
    }

    /// 카드를 뽑은 순간 — 열린 상태가 됐으므로 위젯 타임라인을 새로 고칩니다.
    /// 시각 장르인데 프리뷰가 아직 없으면 이미 받아 둔 이미지(메모리 → 디스크, 네트워크 0회)로 먼저 저장합니다.
    static func markOpened(day: String, entry: ArtworkEntry?, now: Date = Date()) {
        guard isToday(day, now: now),
              WidgetPreviewStore.isOpened(
                  drawnDay: ArtworkStore.drawnDay(),
                  dayKey: day,
                  pending: false,
                  now: now
              ) else { return }

        var showsOpenedPreview = false
        if let entry {
            if entry.isLiterature {
                // 문학은 이미지 없이 발췌 글만으로 열린 상태를 그립니다.
                showsOpenedPreview = !WidgetExcerpt.snippet(from: entry.extras?.textExcerpt).isEmpty
            } else if WidgetPreviewStore.hasPreview(for: day) {
                showsOpenedPreview = true
            } else if WidgetPreviewStore.usesPreviewImage(for: entry.genre),
                      let image = ArtworkImageLoader.shared.cachedImage(for: entry) {
                showsOpenedPreview = WidgetPreviewStore.savePreview(image, for: day)
            }
        }
        // 그림이 아직 없으면 타임라인은 그대로 두었다가, `cacheIfOpened` 가 저장한 뒤 새로 고칩니다.
        if showsOpenedPreview {
            reloadWidgets()
        }
    }

    /// 홈 화면 위젯 타임라인을 새로 그립니다.
    static func reloadWidgets() {
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// 위젯은 오늘(KST)의 작품만 보여 줍니다 — 지난 날짜의 뽑기 기록으로 프리뷰를 저장하지 않습니다.
    private static func isToday(_ day: String, now: Date) -> Bool {
        KST.isValidDayKey(day) && day == KST.dayKey(from: now)
    }
}
