#!/usr/bin/env python3
"""범용 시즌 빌더 `build_season.py` 단위 테스트 (2027-01-01 · 제안 1 ⓐ)

실행: 저장소 루트에서
    python3 -m unittest discover -s ios/tools -p "test_*.py" -v
또는 `python3 ios/tools/test_build_season.py`

실제 라이브 `daily-art.json`(60점, 2026-12-03 ~ 2027-01-31)을 기존 구간으로 두고,
**합성** 시즌 3 레코드(`synthetic_artworks`, 실제 콘텐츠 아님)로 28일(2027-02-01 ~ 02-28)·
30일(2027-02-01 ~ 03-02) 후보를 만들어 검사합니다. 라이브 파일은 바꾸지 않습니다.
"""

from __future__ import annotations

import contextlib
import copy
import io
import json
import os
import pathlib
import sys
import tempfile
import unittest

TOOLS = pathlib.Path(__file__).resolve().parent
if str(TOOLS) not in sys.path:
    sys.path.insert(0, str(TOOLS))

import build_season  # noqa: E402

REPO = TOOLS.parent.parent
DATASET = json.loads((REPO / "daily-art.json").read_text(encoding="utf-8"))
BASE_COUNT = len(DATASET["artworks"])
GENERATED_AT = "2027-01-31T09:00:00+09:00"
KEY_PATH = pathlib.Path(os.environ.get("DAILYART_SIGNING_KEY", "/workspace/.keys/dailyart-ed25519.key"))


def draft_for(days: int, start: str = "2027-02-01") -> list[dict]:
    return build_season.synthetic_artworks(DATASET, start, days)


def candidate_for(days: int, start: str = "2027-02-01") -> tuple[dict, str, str]:
    start_day, end_day, count = build_season.resolve_window(start, days=days)
    candidate = build_season.build_candidate(DATASET, draft_for(days, start), GENERATED_AT)
    return candidate, start_day, end_day


class WindowTests(unittest.TestCase):
    """--start / --end / --days — 시즌 3 의 28일·30일 두 길이를 모두 지원."""

    def test_28_day_window_with_end_or_days(self):
        self.assertEqual(build_season.resolve_window("2027-02-01", end="2027-02-28"), ("2027-02-01", "2027-02-28", 28))
        self.assertEqual(build_season.resolve_window("2027-02-01", days=28), ("2027-02-01", "2027-02-28", 28))
        self.assertEqual(
            build_season.resolve_window("2027-02-01", end="2027-02-28", days=28),
            ("2027-02-01", "2027-02-28", 28),
        )

    def test_30_day_window_spills_into_march(self):
        self.assertEqual(build_season.resolve_window("2027-02-01", end="2027-03-02"), ("2027-02-01", "2027-03-02", 30))
        self.assertEqual(build_season.resolve_window("2027-02-01", days=30), ("2027-02-01", "2027-03-02", 30))
        # 2027년 2월은 28일 — --days 30 을 --end 2027-02-28 과 함께 주면 서로 맞지 않습니다.
        with self.assertRaises(build_season.WindowError):
            build_season.resolve_window("2027-02-01", end="2027-02-28", days=30)

    def test_invalid_window_rejected(self):
        with self.assertRaises(build_season.WindowError):
            build_season.resolve_window("2027-02-01")  # --end 도 --days 도 없음
        with self.assertRaises(build_season.WindowError):
            build_season.resolve_window("2027-02-30", days=28)  # 없는 날짜
        with self.assertRaises(build_season.WindowError):
            build_season.resolve_window("2027-02-01", end="2027-01-31")  # 끝이 시작보다 앞
        with self.assertRaises(build_season.WindowError):
            build_season.resolve_window("2027-02-01", days=0)
        with self.assertRaises(build_season.WindowError):
            build_season.resolve_window("", days=28)

    def test_day_after_base_range_end(self):
        self.assertEqual(build_season.base_range_end(DATASET), "2027-01-31")
        self.assertEqual(build_season.day_after("2027-01-31"), "2027-02-01")
        self.assertEqual(build_season.day_after("2027-02-28"), "2027-03-01")


class BuildSeasonTests(unittest.TestCase):
    def test_serialize_round_trips_live_file(self):
        raw = (REPO / "daily-art.json").read_bytes()
        self.assertEqual(build_season.serialize_dataset(DATASET), raw)
        # build_season2 의 직렬화와도 같은 바이트입니다.
        import build_season2  # noqa: PLC0415

        self.assertEqual(build_season.serialize_dataset(DATASET), build_season2.serialize_dataset(DATASET))

    def test_28_day_candidate_passes(self):
        candidate, start_day, end_day = candidate_for(28)
        self.assertEqual(start_day, "2027-02-01")
        self.assertEqual(end_day, "2027-02-28")
        self.assertEqual(len(candidate["artworks"]), BASE_COUNT + 28)
        self.assertEqual(candidate["range"], {"start": "2026-12-03", "end": "2027-02-28"})
        self.assertEqual(candidate["artworks"][60]["schedule"]["day"], "2027-02-01")
        self.assertEqual(candidate["artworks"][87]["schedule"]["day"], "2027-02-28")
        self.assertEqual(build_season.validate_candidate(candidate, DATASET, 3, start_day, end_day, 28), [])
        # 기존 60점 앞 구간은 정규화 해시 그대로
        self.assertEqual(
            build_season.normalized_sha256(candidate["artworks"][:30]),
            "bb0eea24790006bbf1fecb5a2ccb02ffd132271f16f992e657ccdb9e61d4d735",
        )
        self.assertEqual(
            build_season.normalized_sha256(candidate["artworks"][30:60]),
            "dd6a44265b08dffb51a55076938683749f5413efa98ed9c62cf3e38b14fd4f61",
        )

    def test_30_day_candidate_passes(self):
        candidate, start_day, end_day = candidate_for(30)
        self.assertEqual(end_day, "2027-03-02")
        self.assertEqual(len(candidate["artworks"]), BASE_COUNT + 30)
        self.assertEqual(candidate["range"], {"start": "2026-12-03", "end": "2027-03-02"})
        self.assertEqual(candidate["artworks"][89]["schedule"]["day"], "2027-03-02")
        self.assertEqual(build_season.validate_candidate(candidate, DATASET, 3, start_day, end_day, 30), [])
        # 같은 후보를 28일 창으로 검사하면 개수가 달라 실패합니다.
        problems = build_season.validate_candidate(candidate, DATASET, 3, start_day, "2027-02-28", 28)
        self.assertTrue(any("작품 수" in p for p in problems))

    def test_layout_detects_gap_duplicate_range_and_count(self):
        candidate, start_day, end_day = candidate_for(28)

        gap = copy.deepcopy(candidate)
        gap["artworks"][65]["schedule"]["day"] = "2027-02-08"  # NO.66 기대 2027-02-07 → 하루 밀기(구멍)
        self.assertTrue(any("날짜 연속성" in p for p in build_season.check_layout(gap, DATASET, 3, start_day, end_day, 28)))

        duplicate = copy.deepcopy(candidate)
        duplicate["artworks"][61]["artwork_id"] = duplicate["artworks"][60]["artwork_id"]
        self.assertTrue(any("artwork_id 중복" in p for p in build_season.check_layout(duplicate, DATASET, 3, start_day, end_day, 28)))

        bad_end = copy.deepcopy(candidate)
        bad_end["range"]["end"] = "2027-02-27"
        self.assertTrue(any("range.end" in p for p in build_season.check_layout(bad_end, DATASET, 3, start_day, end_day, 28)))

        short = copy.deepcopy(candidate)
        short["artworks"] = short["artworks"][:-1]
        self.assertTrue(any("작품 수" in p for p in build_season.check_layout(short, DATASET, 3, start_day, end_day, 28)))

    def test_start_must_follow_base_last_day(self):
        candidate, _, _ = candidate_for(28)
        problems = build_season.check_layout(candidate, DATASET, 3, "2027-02-02", "2027-03-01", 28)
        self.assertTrue(any("시작일" in p and "2027-02-01" in p for p in problems))

    def test_layout_detects_base_season_mutation(self):
        candidate, start_day, end_day = candidate_for(28)
        mutated_s2 = copy.deepcopy(candidate)
        mutated_s2["artworks"][30]["title"] = mutated_s2["artworks"][30]["title"] + "X"
        problems = build_season.validate_candidate(mutated_s2, DATASET, 3, start_day, end_day, 28)
        self.assertTrue(any("시즌 보존 가드" in p and "시즌 2" in p for p in problems))

        mutated_s1 = copy.deepcopy(candidate)
        mutated_s1["artworks"][0]["title"] = mutated_s1["artworks"][0]["title"] + "X"
        problems = build_season.validate_candidate(mutated_s1, DATASET, 3, start_day, end_day, 28)
        self.assertTrue(any("시즌 보존 가드" in p and "시즌 1" in p for p in problems))
        self.assertTrue(any("기존 60점 구간" in p for p in problems))

    def test_generated_at_must_increase(self):
        candidate, start_day, end_day = candidate_for(28)
        self.assertEqual(build_season.check_generated_at(candidate, DATASET), [])
        same = copy.deepcopy(candidate)
        same["generated_at"] = DATASET["generated_at"]
        self.assertTrue(build_season.check_generated_at(same, DATASET))
        older = copy.deepcopy(candidate)
        older["generated_at"] = "2026-12-24T09:00:00+09:00"
        self.assertTrue(build_season.check_generated_at(older, DATASET))
        self.assertTrue(
            any("generated_at" in p for p in build_season.validate_candidate(same, DATASET, 3, start_day, end_day, 28))
        )

    def test_pinned_raw_urls_required(self):
        candidate, start_day, end_day = candidate_for(28)
        commit = "a2ca300b8b85fa4ab14f7e5fac5818139624516c"
        ok = copy.deepcopy(candidate)
        ok["artworks"][60]["source"]["object_url"] = (
            f"https://raw.githubusercontent.com/yunsumin94/daily-art-data/{commit}/images/gongu/13216448/full.jpg"
        )
        self.assertEqual(build_season.check_pinned_urls(ok), [])
        branch = copy.deepcopy(candidate)
        branch["artworks"][60]["source"]["object_url"] = (
            "https://raw.githubusercontent.com/yunsumin94/daily-art-data/main/images/gongu/13216448/full.jpg"
        )
        self.assertTrue(any("커밋 SHA 고정" in p for p in build_season.check_pinned_urls(branch)))
        self.assertTrue(any("커밋 SHA 고정" in p for p in build_season.validate_candidate(branch, DATASET, 3, start_day, end_day, 28)))

    def test_lineup_order_checked_when_given(self):
        candidate, start_day, end_day = candidate_for(28)
        ids = [item["artwork_id"] for item in candidate["artworks"][60:]]
        self.assertEqual(build_season.check_layout(candidate, DATASET, 3, start_day, end_day, 28, slot_ids=ids), [])
        swapped = list(ids)
        swapped[0], swapped[1] = swapped[1], swapped[0]
        self.assertTrue(
            any("확정 라인업" in p for p in build_season.check_layout(candidate, DATASET, 3, start_day, end_day, 28, slot_ids=swapped))
        )
        self.assertEqual(build_season.load_lineup(",".join(ids[:3])), ids[:3])
        self.assertIsNone(build_season.load_lineup(None))

    def test_size_limit(self):
        candidate, _, _ = candidate_for(28)
        small = {"artworks": [{"story": {"body": "x" * 100}}]}
        self.assertEqual(build_season.check_size(build_season.serialize_dataset(small), small), [])
        big = copy.deepcopy(candidate)
        big["artworks"][60]["story"]["body"] = "가" * build_season.MAX_DATASET_BYTES
        self.assertTrue(build_season.check_size(build_season.serialize_dataset(big), big))
        # 88점 후보는 상한의 40% 안쪽입니다.
        size = len(build_season.serialize_dataset(candidate))
        self.assertLess(size, build_season.MAX_DATASET_BYTES)
        self.assertLess(size / build_season.MAX_DATASET_BYTES, 0.45)

    def test_selftest_passes(self):
        self.assertEqual(build_season.run_selftest(DATASET), [])

    def test_candidate_bytes_do_not_touch_live_files(self):
        before = build_season.live_snapshot()
        candidate, start_day, end_day = candidate_for(28)
        raw = build_season.serialize_dataset(candidate)
        self.assertEqual(build_season.validate_candidate(candidate, DATASET, 3, start_day, end_day, 28), [])
        self.assertEqual(build_season.live_snapshot(), before)
        self.assertEqual(len(raw), len(build_season.serialize_dataset(candidate)))
        # 라이브 파일 4개의 지문은 변하지 않았습니다.
        live = (REPO / "daily-art.json").read_bytes()
        self.assertEqual(build_season.normalized_sha256(json.loads(live.decode("utf-8"))["artworks"][:30]),
                         "bb0eea24790006bbf1fecb5a2ccb02ffd132271f16f992e657ccdb9e61d4d735")


class CliTests(unittest.TestCase):
    def run_cli(self, argv: list[str]) -> tuple[int, str]:
        buffer = io.StringIO()
        with contextlib.redirect_stdout(buffer), contextlib.redirect_stderr(buffer):
            code = build_season.main(argv)
        return code, buffer.getvalue()

    def test_cli_selftest(self):
        code, out = self.run_cli(["--selftest"])
        self.assertEqual(code, 0)
        self.assertIn("build_season 자가 검사 통과", out)

    def test_cli_rejects_bad_arguments(self):
        code, out = self.run_cli(["--season", "3", "--start", "2027-02-01", "--days", "28"])
        self.assertEqual(code, 2)
        self.assertIn("--draft", out)

        code, out = self.run_cli(["--season", "3", "--draft", "/nonexistent/draft.json", "--start", "2027-02-01"])
        self.assertEqual(code, 2)

        with tempfile.TemporaryDirectory() as tmp:
            draft = pathlib.Path(tmp) / "draft28.json"
            draft.write_text(json.dumps(draft_for(28), ensure_ascii=False), encoding="utf-8")
            code, out = self.run_cli(["--season", "3", "--draft", str(draft), "--start", "2027-02-01", "--end", "2027-03-02", "--days", "28"])
            self.assertEqual(code, 2)
            self.assertIn("기간 오류", out)

    def test_cli_writes_candidate_outside_repo_only(self):
        with tempfile.TemporaryDirectory() as tmp:
            draft = pathlib.Path(tmp) / "draft28.json"
            draft.write_text(json.dumps(draft_for(28), ensure_ascii=False), encoding="utf-8")
            out_path = pathlib.Path(tmp) / "candidate28.json"
            code, out = self.run_cli([
                "--season", "3", "--draft", str(draft), "--start", "2027-02-01", "--days", "28",
                "--generated-at", GENERATED_AT, "--out", str(out_path),
            ])
            self.assertEqual(code, 0, out)
            self.assertTrue(out_path.exists())
            written = json.loads(out_path.read_text(encoding="utf-8"))
            self.assertEqual(len(written["artworks"]), BASE_COUNT + 28)
            self.assertEqual(written["range"]["end"], "2027-02-28")

            # 저장소 안(--out)은 거부합니다.
            inside = REPO / "tmp-candidate-should-not-exist.json"
            code, out = self.run_cli([
                "--season", "3", "--draft", str(draft), "--start", "2027-02-01", "--days", "28",
                "--out", str(inside),
            ])
            self.assertEqual(code, 2)
            self.assertIn("저장소 안", out)
            self.assertFalse(inside.exists())

    @unittest.skipUnless(KEY_PATH.exists() and (REPO / ".git").exists(), "서명 개인키·git 체크아웃이 없으면 드라이런 통합 시험을 건너뜁니다")
    def test_cli_dry_run_28_and_30_days_keep_live_unchanged(self):
        before = build_season.live_snapshot()
        with tempfile.TemporaryDirectory() as tmp:
            for days, end_arg, end_day in ((28, ["--days", "28"], "2027-02-28"), (30, ["--end", "2027-03-02"], "2027-03-02")):
                draft = pathlib.Path(tmp) / f"draft{days}.json"
                draft.write_text(json.dumps(draft_for(days), ensure_ascii=False), encoding="utf-8")
                report_path = pathlib.Path(tmp) / f"report{days}.json"
                code, out = self.run_cli([
                    "--season", "3", "--draft", str(draft), "--start", "2027-02-01", *end_arg,
                    "--generated-at", GENERATED_AT, "--dry-run", "--key", str(KEY_PATH),
                    "--json-report", str(report_path),
                ])
                self.assertEqual(code, 0, out)
                report = json.loads(report_path.read_text(encoding="utf-8"))
                self.assertEqual(report["problems"], [])
                self.assertTrue(report["steps"]["validate"]["ok"])
                self.assertTrue(report["fixture_matches_signature"])
                self.assertTrue(report["candidate_bytes_unchanged_by_sign"])
                self.assertTrue(report["live_files_unchanged"])
                self.assertEqual(
                    report["coverage_end"],
                    {"patched": True, "original": "2027-01-31", "temporary": end_day},
                    "임시 사본에서만 DATA_COVERAGE_END 를 후보 마지막 날로 보정합니다",
                )
        self.assertEqual(build_season.live_snapshot(), before)


if __name__ == "__main__":
    unittest.main(verbosity=2)
