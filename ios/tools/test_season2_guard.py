#!/usr/bin/env python3
"""시즌 1·2 보존 가드 · 시즌 2 빌더 단위 테스트 (2026-12-29 · 2027-01-01 시즌 2 가드 확장)

실행: 저장소 루트에서
    python3 -m unittest discover -s ios/tools -p "test_*.py" -v
또는 `python3 ios/tools/test_season2_guard.py`
"""

from __future__ import annotations

import copy
import datetime
import json
import pathlib
import sys
import unittest

TOOLS = pathlib.Path(__file__).resolve().parent
if str(TOOLS) not in sys.path:
    sys.path.insert(0, str(TOOLS))

import build_season2  # noqa: E402
import season1_guard  # noqa: E402

REPO = TOOLS.parent.parent
DATASET = json.loads((REPO / "daily-art.json").read_text(encoding="utf-8"))


def synthetic_season2(prefix: str = "synthetic") -> list[dict]:
    """시즌 1 레코드를 복제해 날짜·id 만 바꾼 가짜 시즌 2 30점 (검사 함수 단위 테스트용)."""
    out = []
    for offset in range(build_season2.SEASON2_COUNT):
        record = copy.deepcopy(DATASET["artworks"][offset % 30])
        record["schedule"]["day"] = (
            datetime.date.fromisoformat(build_season2.SEASON2_FIRST_DAY) + datetime.timedelta(days=offset)
        ).isoformat()
        record["artwork_id"] = f"{prefix}-{offset + 1:02d}"
        out.append(record)
    return out


class Season1GuardTests(unittest.TestCase):
    def test_real_dataset_passes(self):
        self.assertEqual(season1_guard.check_season1_preserved(DATASET), [])
        self.assertEqual(season1_guard.mutation_selftest(DATASET), [])

    def test_anchor_matches_documented_value(self):
        self.assertEqual(
            season1_guard.normalized_sha256(DATASET["artworks"][:30]),
            "bb0eea24790006bbf1fecb5a2ccb02ffd132271f16f992e657ccdb9e61d4d735",
        )

    def test_single_character_mutation_fails(self):
        mutated = copy.deepcopy(DATASET)
        title = mutated["artworks"][0]["title"]
        mutated["artworks"][0]["title"] = title[:-1] + ("X" if title[-1] != "X" else "Y")
        problems = season1_guard.check_season1_preserved(mutated)
        self.assertTrue(any("레코드 해시" in p for p in problems))
        self.assertTrue(any("핵심 필드" in p for p in problems))
        self.assertTrue(any("정규화 SHA-256" in p for p in problems))

    def test_day_shift_and_order_swap_fail(self):
        shifted = copy.deepcopy(DATASET)
        shifted["artworks"][7]["schedule"]["day"] = "2026-12-11"
        self.assertTrue(season1_guard.check_season1_preserved(shifted))

        swapped = copy.deepcopy(DATASET)
        swapped["artworks"][0], swapped["artworks"][1] = swapped["artworks"][1], swapped["artworks"][0]
        self.assertTrue(season1_guard.check_season1_preserved(swapped))

    def test_range_start_change_fails(self):
        mutated = copy.deepcopy(DATASET)
        mutated["range"]["start"] = "2026-12-04"
        self.assertTrue(any("range.start" in p for p in season1_guard.check_season1_preserved(mutated)))

    def test_extension_after_season1_is_allowed(self):
        extended = copy.deepcopy(DATASET)
        extra = copy.deepcopy(DATASET["artworks"][-1])
        extra["schedule"]["day"] = "2027-01-02"
        extra["artwork_id"] = "synthetic-extension"
        extended["artworks"].append(extra)
        extended["range"]["end"] = "2027-01-02"
        self.assertEqual(season1_guard.check_season1_preserved(extended), [])


class Season2GuardTests(unittest.TestCase):
    """2027-01-01 제안 1 ⓐ — 무변경 가드를 시즌 2(artworks[30:60], 2027-01-02~01-31)까지 확장."""

    def test_real_dataset_passes_both_seasons(self):
        self.assertEqual(season1_guard.check_season2_preserved(DATASET), [])
        self.assertEqual(season1_guard.check_all_seasons_preserved(DATASET), [])
        self.assertEqual(season1_guard.mutation_selftest(DATASET), [])

    def test_season2_anchor_matches_documented_value(self):
        self.assertEqual(
            season1_guard.normalized_sha256(DATASET["artworks"][30:60]),
            "dd6a44265b08dffb51a55076938683749f5413efa98ed9c62cf3e38b14fd4f61",
        )

    def test_season2_single_character_mutation_fails(self):
        # 2027-01-01 변이 시험 — NO. 31 「호랑이 가족도」 제목 1글자 변형
        mutated = copy.deepcopy(DATASET)
        self.assertEqual(mutated["artworks"][30]["title"], "호랑이 가족도")
        mutated["artworks"][30]["title"] = "호랑이 가족도X"
        problems = season1_guard.check_season2_preserved(mutated)
        self.assertTrue(any("시즌 2" in p and "레코드 해시" in p for p in problems))
        self.assertTrue(any("시즌 2" in p and "핵심 필드" in p for p in problems))
        self.assertTrue(any("시즌 2" in p and "정규화 SHA-256" in p for p in problems))
        # 시즌 1 가드는 그대로 통과합니다.
        self.assertEqual(season1_guard.check_season1_preserved(mutated), [])

    def test_season2_day_shift_swap_and_truncation_fail(self):
        shifted = copy.deepcopy(DATASET)
        shifted["artworks"][30]["schedule"]["day"] = "2027-01-03"
        self.assertTrue(any("시즌 2" in p and "schedule.day" in p for p in season1_guard.check_all_seasons_preserved(shifted)))

        swapped = copy.deepcopy(DATASET)
        swapped["artworks"][30], swapped["artworks"][31] = swapped["artworks"][31], swapped["artworks"][30]
        self.assertTrue(season1_guard.check_all_seasons_preserved(swapped))

        truncated = copy.deepcopy(DATASET)
        truncated["artworks"] = truncated["artworks"][:59]
        self.assertTrue(any("중간에 끊겼" in p for p in season1_guard.check_season2_preserved(truncated)))

        partial = copy.deepcopy(DATASET)
        partial["artworks"] = partial["artworks"][:45]
        self.assertTrue(any("중간에 끊겼" in p for p in season1_guard.check_all_seasons_preserved(partial)))

    def test_season2_url_mutation_fails(self):
        mutated = copy.deepcopy(DATASET)
        url = mutated["artworks"][44]["source"]["object_url"]
        mutated["artworks"][44]["source"]["object_url"] = url + "/"
        problems = season1_guard.check_season2_preserved(mutated)
        self.assertTrue(any("시즌 2 NO.45" in p and "레코드 해시" in p for p in problems))

    def test_season1_only_dataset_passes_season2_check(self):
        season1_only = copy.deepcopy(DATASET)
        season1_only["artworks"] = season1_only["artworks"][:30]
        season1_only["range"]["end"] = "2027-01-01"
        self.assertEqual(season1_guard.check_season2_preserved(season1_only), [])
        self.assertEqual(season1_guard.check_all_seasons_preserved(season1_only), [])
        self.assertEqual(season1_guard.mutation_selftest(season1_only), [])

    def test_extension_after_season2_is_allowed(self):
        extended = copy.deepcopy(DATASET)
        extra = copy.deepcopy(DATASET["artworks"][-1])
        extra["schedule"]["day"] = "2027-02-01"
        extra["artwork_id"] = "synthetic-season3-extension"
        extended["artworks"].append(extra)
        extended["range"]["end"] = "2027-02-01"
        self.assertEqual(season1_guard.check_season2_preserved(extended), [])
        self.assertEqual(season1_guard.check_all_seasons_preserved(extended), [])
        # 시즌 2 구간(30:60)은 그대로, 61번째 한 항목만 붙은 모양이라 이 가드는 통과합니다.
        self.assertEqual(len(extended["artworks"]), 61)


class BuilderCheckTests(unittest.TestCase):
    def test_serialization_round_trips_current_file(self):
        raw = (REPO / "daily-art.json").read_bytes()
        self.assertEqual(build_season2.serialize_dataset(DATASET), raw)

    def test_layout_accepts_60_contiguous_days(self):
        season2 = synthetic_season2()
        ids = tuple(item["artwork_id"] for item in season2)
        candidate = build_season2.build_candidate(DATASET, season2, "2026-12-30T09:00:00+09:00")
        self.assertEqual(build_season2.check_layout(candidate, DATASET, expected_slot_ids=ids), [])

    def test_layout_detects_gap_duplicate_and_range_end(self):
        season2 = synthetic_season2()
        ids = tuple(item["artwork_id"] for item in season2)
        candidate = build_season2.build_candidate(DATASET, season2, "2026-12-30T09:00:00+09:00")

        gap = copy.deepcopy(candidate)
        gap["artworks"][40]["schedule"]["day"] = "2027-01-13"  # NO.41 기대값 2027-01-12 → 하루 밀기(구멍)
        self.assertTrue(any("날짜 연속성" in p for p in build_season2.check_layout(gap, DATASET, ids)))

        duplicate = copy.deepcopy(candidate)
        duplicate["artworks"][31]["artwork_id"] = duplicate["artworks"][30]["artwork_id"]
        self.assertTrue(any("artwork_id 중복" in p for p in build_season2.check_layout(duplicate, DATASET, ids)))

        bad_end = copy.deepcopy(candidate)
        bad_end["range"]["end"] = "2027-01-30"
        self.assertTrue(any("range.end" in p for p in build_season2.check_layout(bad_end, DATASET, ids)))

        short = copy.deepcopy(candidate)
        short["artworks"] = short["artworks"][:-1]
        self.assertTrue(any("작품 수" in p for p in build_season2.check_layout(short, DATASET, ids)))

    def test_layout_detects_season1_mutation(self):
        season2 = synthetic_season2()
        ids = tuple(item["artwork_id"] for item in season2)
        candidate = build_season2.build_candidate(DATASET, season2, "2026-12-30T09:00:00+09:00")
        candidate["artworks"][2]["title"] = candidate["artworks"][2]["title"] + "!"
        problems = build_season2.check_layout(candidate, DATASET, ids)
        self.assertTrue(any("시즌 1 보존 가드" in p for p in problems))

    def test_generated_at_must_increase(self):
        candidate = build_season2.build_candidate(DATASET, synthetic_season2(), "2026-12-30T09:00:00+09:00")
        self.assertEqual(build_season2.check_generated_at(candidate, DATASET), [])
        same = copy.deepcopy(candidate)
        same["generated_at"] = DATASET["generated_at"]
        self.assertTrue(build_season2.check_generated_at(same, DATASET))
        older = copy.deepcopy(candidate)
        older["generated_at"] = "2026-12-24T09:00:00+09:00"
        self.assertTrue(build_season2.check_generated_at(older, DATASET))

    def test_gongu_urls_must_be_pinned_40_hex(self):
        sha = build_season2.GONGU_COMMIT_SHA
        artworks = []
        for wrt_sn in build_season2.GONGU_WRTSNS:
            url = build_season2.expected_gongu_url(wrt_sn, sha)
            artworks.append({
                "artwork_id": f"gongu-{wrt_sn}",
                "image": {"full": url, "thumbnail": url, "fallback": url},
            })
        dataset = {"artworks": artworks}
        self.assertEqual(build_season2.check_gongu_urls(dataset, sha), [])

        branch = copy.deepcopy(dataset)
        branch["artworks"][0]["image"]["full"] = branch["artworks"][0]["image"]["full"].replace(sha, "main")
        self.assertTrue(build_season2.check_gongu_urls(branch, sha))

        short = copy.deepcopy(dataset)
        short["artworks"][1]["image"]["thumbnail"] = short["artworks"][1]["image"]["thumbnail"].replace(sha, sha[:-1])
        self.assertTrue(build_season2.check_gongu_urls(short, sha))

        not_hex = copy.deepcopy(dataset)
        not_hex["artworks"][2]["image"]["fallback"] = not_hex["artworks"][2]["image"]["fallback"].replace(sha, "Z" * 40)
        self.assertTrue(build_season2.check_gongu_urls(not_hex, sha))

        bad_sha = build_season2.check_gongu_urls(dataset, "main")
        self.assertTrue(bad_sha)

    def test_size_limit(self):
        small = {"artworks": [{"story": {"body": "x" * 100}}]}
        self.assertEqual(build_season2.check_size(build_season2.serialize_dataset(small), small), [])
        big = {"artworks": [{"story": {"body": "가" * build_season2.MAX_DATASET_BYTES}}]}
        self.assertTrue(build_season2.check_size(build_season2.serialize_dataset(big), big))

    def test_gongu_commit_contains_files(self):
        if not (REPO / ".git").exists():
            self.skipTest("git 체크아웃이 아닙니다")
        dataset = {"artworks": [
            {"artwork_id": f"gongu-{sn}", "image": {
                "full": build_season2.expected_gongu_url(sn, build_season2.GONGU_COMMIT_SHA),
                "thumbnail": build_season2.expected_gongu_url(sn, build_season2.GONGU_COMMIT_SHA),
                "fallback": build_season2.expected_gongu_url(sn, build_season2.GONGU_COMMIT_SHA),
            }} for sn in build_season2.GONGU_WRTSNS
        ]}
        self.assertEqual(
            build_season2.check_gongu_urls(dataset, build_season2.GONGU_COMMIT_SHA, repo=REPO), []
        )


if __name__ == "__main__":
    unittest.main(verbosity=2)
