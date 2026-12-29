#!/usr/bin/env python3
"""시즌 2 이어붙이기 빌드·검증 도구 (2026-12-29 · 12/29 제안 2 ⓐ)

시즌 1 30점(`daily-art.json` 앞 30점, 무변경) + 시즌 2 30점 작업 사본
(기본 경로 `저장소 옆 drafts/season2_artworks_20261229.json`, `--season2` 로 지정)을 합쳐
**60점 후보**(NO.1~60, 2026-12-03 ~ 2027-01-31)를 만듭니다.

검사 항목
  1. 시즌 1 30점 접두 보존 — `season1_guard.check_season1_preserved` (정규화 SHA-256 앵커·레코드별 해시·날짜)
  2. 날짜 연속성(NO.1~60, 하루 1점·구멍 0, 2026-12-03 ~ 2027-01-31), `range` == 첫·마지막 `day`
  3. `artwork_id` 중복 0 (시즌 1·2 통틀어), 시즌 2 30칸 순서가 확정 라인업(`SEASON2_SLOT_IDS`)과 일치
  4. 공유마당 5점 — 이미지 URL 이 `https://raw.githubusercontent.com/yunsumin94/daily-art-data/<40자리 커밋 SHA>/
     images/gongu/<wrtSn>/full.jpg` (full·thumbnail·fallback 모두) 이고, 그 커밋에 파일이 있으며
     커밋 안 blob 이 저장소 작업 트리 파일과 같은지(git) 확인
  5. `generated_at` 이 이전 값보다 엄격히 증가(ISO 8601)
  6. 스키마(필수 키·타입·길이·CC BY 4.0 표시 요건·api_record 형식)·크기(직렬화 1 MiB 이하, RemoteFetchPolicy.maxDatasetBytes)

`--dry-run`
  저장소를 임시 폴더로 복사해 후보를 넣고 `sign → verify → fixture 복사·비교 → validate_project.py` 를
  그 안에서 실행합니다. **라이브 `daily-art.json`·`ios/Shared/daily-art.json`·`daily-art.json.sig`·
  테스트 픽스처(`ios/DailyMasterpieceTests/Fixtures/daily-art.json.sig`)는 바꾸지 않으며**, 시작·끝의
  SHA-256 을 비교해 무변경을 확인합니다.

이 도구는 라이브 파일에 쓰지 않습니다. `--out` 은 저장소 밖 경로만 허용합니다.
(12/30 실제 주입은 검토된 후보를 별도 절차로 복사·재서명합니다.)

예
  python3 ios/tools/build_season2.py --season2 ../drafts/season2_artworks_20261229.json \
      --out /tmp/daily-art-60.json
  python3 ios/tools/build_season2.py --season2 ../drafts/season2_artworks_20261229.json \
      --dry-run --key ~/.dailyart/keys/dailyart-ed25519.key
  python3 ios/tools/build_season2.py --selftest
"""

from __future__ import annotations

import argparse
import copy
import datetime
import hashlib
import json
import os
import pathlib
import re
import shutil
import subprocess
import sys
import tempfile

REPO = pathlib.Path(__file__).resolve().parent.parent.parent          # 저장소 루트
IOS = REPO / "ios"
TOOLS = IOS / "tools"

LIVE_JSON = REPO / "daily-art.json"
BUNDLE_JSON = IOS / "Shared" / "daily-art.json"
LIVE_SIG = REPO / "daily-art.json.sig"
FIXTURE_SIG = IOS / "DailyMasterpieceTests" / "Fixtures" / "daily-art.json.sig"

DEFAULT_DRAFT = REPO.parent / "drafts" / "season2_artworks_20261229.json"

SEASON1_COUNT = 30
SEASON2_COUNT = 30
TOTAL_COUNT = 60
SEASON1_FIRST_DAY = "2026-12-03"
SEASON2_FIRST_DAY = "2027-01-02"
SEASON2_LAST_DAY = "2027-01-31"

# 공유마당 5점 파생본 `images/gongu/<wrtSn>/full.jpg` 가 들어간 squash-merge 커밋 (PR #29, 2026-12-28)
GONGU_COMMIT_SHA = "a2ca300b8b85fa4ab14f7e5fac5818139624516c"
GONGU_WRTSNS = ("13216448", "13216263", "13364846", "13216329", "13363976")
RAW_BASE = "https://raw.githubusercontent.com/yunsumin94/daily-art-data"
SHA40 = re.compile(r"^[0-9a-f]{40}$")

# 확정 라인업 NO.31~60 (ios/docs/SEASON2_LINEUP.md · 2026-12-28 승인)
SEASON2_SLOT_IDS = (
    "cleveland-1997.148", "met-65397", "gongu-13216448", "gongu-13216263", "gongu-13364846",
    "gongu-13216329", "met-39888", "gongu-13363976", "cleveland-1918.472", "cleveland-1987.187",
    "cleveland-1989.87", "met-438417", "met-441933", "met-436839", "met-56915",
    "cleveland-2006.4", "met-263157", "met-204758", "cleveland-2011.172", "cleveland-1984.7",
    "cleveland-1980.141", "met-270389", "cleveland-1946.354", "cleveland-1993.28", "cleveland-1942.51",
    "wikisource-han-yongun-nimui-chimmuk", "cleveland-2025.17", "cleveland-1964.295",
    "wikisource-iyuksa-jeoljeong", "wikisource-kim-youngrang-moran",
)

# ios/Shared/RemoteFetcher.swift `RemoteFetchPolicy.maxDatasetBytes` / `maxArtworks`
MAX_DATASET_BYTES = 1_048_576
MAX_ARTWORKS = 400
KST = datetime.timezone(datetime.timedelta(hours=9))


# ---------------------------------------------------------------- 공통
def _validator():
    """같은 폴더의 `validate_project.py` 규칙(키 목록·CC BY 4.0·api_record)을 빌려 씁니다."""
    if str(TOOLS) not in sys.path:
        sys.path.insert(0, str(TOOLS))
    import validate_project  # noqa: PLC0415

    return validate_project


def _guard():
    if str(TOOLS) not in sys.path:
        sys.path.insert(0, str(TOOLS))
    import season1_guard  # noqa: PLC0415

    return season1_guard


def expected_days() -> list[str]:
    start = datetime.date.fromisoformat(SEASON1_FIRST_DAY)
    return [(start + datetime.timedelta(days=i)).isoformat() for i in range(TOTAL_COUNT)]


def parse_iso8601(text: str) -> datetime.datetime | None:
    if not isinstance(text, str) or "T" not in text:
        return None
    try:
        value = datetime.datetime.fromisoformat(text.strip().replace("Z", "+00:00"))
    except ValueError:
        return None
    if value.tzinfo is None:
        value = value.replace(tzinfo=KST)
    return value


def now_kst_iso() -> str:
    return datetime.datetime.now(KST).replace(microsecond=0).isoformat()


def serialize_dataset(dataset: dict) -> bytes:
    """daily-art.json 배포 형식 — 시즌 1 파일과 같은 `indent=2` + 끝 개행, UTF-8."""
    return (json.dumps(dataset, ensure_ascii=False, indent=2) + "\n").encode("utf-8")


def normalized_sha256(value) -> str:
    raw = json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(",", ":")).encode("utf-8")
    return hashlib.sha256(raw).hexdigest()


def load_draft(path: pathlib.Path) -> list[dict]:
    data = json.loads(path.read_text(encoding="utf-8"))
    artworks = data.get("artworks") if isinstance(data, dict) else data
    if not isinstance(artworks, list):
        raise ValueError(f"{path}: artworks 목록이 없습니다")
    return artworks


def expected_gongu_url(wrt_sn: str, gongu_sha: str) -> str:
    return f"{RAW_BASE}/{gongu_sha}/images/gongu/{wrt_sn}/full.jpg"


# ---------------------------------------------------------------- 후보 만들기
def build_candidate(season1: dict, season2: list[dict], generated_at: str) -> dict:
    """시즌 1 30점(앞 30점) + 시즌 2 30점 → 60점 후보 dataset (시즌 1 레코드는 그대로 복사)."""
    season1_artworks = copy.deepcopy((season1.get("artworks") or [])[:SEASON1_COUNT])
    season2_artworks = copy.deepcopy(season2)
    artworks = season1_artworks + season2_artworks
    start = (season1.get("range") or {}).get("start") or SEASON1_FIRST_DAY
    end = ((season2_artworks[-1].get("schedule") or {}).get("day")) if season2_artworks else SEASON1_FIRST_DAY
    candidate = {
        "schema_version": season1.get("schema_version", "1.0"),
        "generated_at": generated_at,
        "timezone": season1.get("timezone", "Asia/Seoul"),
        "range": {"start": start, "end": end},
        "artworks": artworks,
    }
    return candidate


# ---------------------------------------------------------------- 검사 조각들
def check_generated_at(candidate: dict, previous: dict) -> list[str]:
    problems: list[str] = []
    new_dt = parse_iso8601(candidate.get("generated_at") or "")
    old_dt = parse_iso8601(previous.get("generated_at") or "")
    if new_dt is None:
        problems.append(f"generated_at 이 ISO 8601 이 아닙니다: {candidate.get('generated_at')!r}")
    elif old_dt is None:
        problems.append(f"이전 generated_at 을 해석하지 못했습니다: {previous.get('generated_at')!r}")
    elif new_dt <= old_dt:
        problems.append(
            f"generated_at 이 이전 값({previous.get('generated_at')})보다 뒤가 아닙니다: {candidate.get('generated_at')!r} "
            "(앱이 롤백으로 거부합니다)"
        )
    return problems


def check_layout(dataset: dict, season1: dict, expected_slot_ids: tuple[str, ...] = SEASON2_SLOT_IDS) -> list[str]:
    """날짜 연속성·개수·artwork_id 중복·range·시즌 1 접두·라인업 순서."""
    problems: list[str] = []
    artworks = dataset.get("artworks")
    if not isinstance(artworks, list):
        return ["artworks 가 목록이 아닙니다"]

    if len(artworks) != TOTAL_COUNT:
        problems.append(f"작품 수 {len(artworks)} != {TOTAL_COUNT}(시즌 1 30 + 시즌 2 30)")

    days = expected_days()
    seen_ids: dict[str, int] = {}
    for index, item in enumerate(artworks):
        if not isinstance(item, dict):
            problems.append(f"artworks[{index}] 가 객체가 아닙니다")
            continue
        day = (item.get("schedule") or {}).get("day")
        if index < len(days):
            if day != days[index]:
                problems.append(
                    f"NO.{index + 1:02d} schedule.day {day!r} != 기대 {days[index]!r} (날짜 연속성·순서)"
                )
        artwork_id = item.get("artwork_id")
        if artwork_id in seen_ids:
            problems.append(f"artwork_id 중복: {artwork_id} (NO.{seen_ids[artwork_id] + 1:02d} · NO.{index + 1:02d})")
        else:
            seen_ids[artwork_id] = index

    data_range = dataset.get("range") or {}
    first_day = ((artworks[0].get("schedule") or {}).get("day")) if artworks else None
    last_day = ((artworks[-1].get("schedule") or {}).get("day")) if artworks else None
    if data_range.get("start") != first_day or data_range.get("start") != SEASON1_FIRST_DAY:
        problems.append(
            f"range.start {data_range.get('start')!r} 이 첫 day {first_day!r} / 시즌 1 시작일 {SEASON1_FIRST_DAY!r} 과 다릅니다"
        )
    if data_range.get("end") != last_day or data_range.get("end") != SEASON2_LAST_DAY:
        problems.append(
            f"range.end {data_range.get('end')!r} 이 마지막 day {last_day!r} / 시즌 2 마지막 날 {SEASON2_LAST_DAY!r} 과 다릅니다"
        )

    # 시즌 1 30점 접두 보존 (정규화 앵커 + 레코드별 해시 + 날짜)
    problems.extend(f"시즌 1 보존 가드 — {p}" for p in _guard().check_season1_preserved(dataset))

    # 시즌 1 원본과 30점 접두가 정확히 같은지 (한 번 더 — 원본 dataset 과 비교)
    original = season1.get("artworks") or []
    if len(original) >= SEASON1_COUNT:
        if normalized_sha256(artworks[:SEASON1_COUNT]) != normalized_sha256(original[:SEASON1_COUNT]):
            problems.append("시즌 1 30점 접두가 원본 daily-art.json 과 다릅니다")

    # 시즌 2 30칸 — 확정 라인업 순서(NO.31~60)와 날짜
    season2 = artworks[SEASON1_COUNT:]
    for offset, item in enumerate(season2):
        slot_no = SEASON1_COUNT + offset + 1
        expected_id = expected_slot_ids[offset] if offset < len(expected_slot_ids) else None
        if not isinstance(item, dict):
            continue
        if item.get("artwork_id") != expected_id:
            problems.append(f"NO.{slot_no} artwork_id {item.get('artwork_id')!r} != 확정 라인업 {expected_id!r}")
        expected_day = (datetime.date.fromisoformat(SEASON2_FIRST_DAY) + datetime.timedelta(days=offset)).isoformat()
        day = (item.get("schedule") or {}).get("day")
        if day != expected_day:
            problems.append(f"NO.{slot_no} schedule.day {day!r} != {expected_day!r}")
    return problems


def check_gongu_urls(dataset: dict, gongu_sha: str = GONGU_COMMIT_SHA, repo: pathlib.Path | None = None) -> list[str]:
    """공유마당 5점의 40자리 커밋 SHA 고정 URL 검사 (+ git 으로 커밋 안 파일 확인)."""
    problems: list[str] = []
    if not isinstance(gongu_sha, str) or not SHA40.fullmatch(gongu_sha):
        return [f"공유마당 커밋 SHA 가 40자리 소문자 16진수가 아닙니다: {gongu_sha!r} (브랜치 경로 금지)"]

    by_id = {item.get("artwork_id"): item for item in dataset.get("artworks") or [] if isinstance(item, dict)}
    for wrt_sn in GONGU_WRTSNS:
        artwork_id = f"gongu-{wrt_sn}"
        item = by_id.get(artwork_id)
        if item is None:
            problems.append(f"{artwork_id} 레코드가 없습니다")
            continue
        image = item.get("image")
        if not isinstance(image, dict):
            problems.append(f"{artwork_id} image 가 없습니다")
            continue
        expected = expected_gongu_url(wrt_sn, gongu_sha)
        for key in ("full", "thumbnail", "fallback"):
            actual = image.get(key)
            if actual != expected:
                problems.append(f"{artwork_id} image.{key} 가 40자리 SHA 고정 URL 이 아닙니다: {actual!r} (기대 {expected!r})")

    # raw.githubusercontent.com URL 은(공유마당 외에도) 모두 40자리 커밋 SHA 로 고정
    for item in dataset.get("artworks") or []:
        image = item.get("image") if isinstance(item, dict) else None
        if not isinstance(image, dict):
            continue
        for key in ("full", "thumbnail", "fallback"):
            url = image.get(key)
            if isinstance(url, str) and url.startswith(f"{RAW_BASE}/"):
                tail = url[len(RAW_BASE) + 1:]
                if not re.match(r"^[0-9a-f]{40}/", tail):
                    problems.append(f"{item.get('artwork_id')} image.{key} 가 커밋 SHA 고정이 아닙니다: {url}")

    if repo is not None:
        for wrt_sn in GONGU_WRTSNS:
            rel = f"images/gongu/{wrt_sn}/full.jpg"
            blob = _git(repo, "rev-parse", f"{gongu_sha}:{rel}")
            if blob is None:
                problems.append(f"커밋 {gongu_sha[:12]} 에 {rel} 가 없습니다")
                continue
            local = _git(repo, "hash-object", str(repo / rel))
            if local is not None and local != blob:
                problems.append(f"{rel}: 커밋 blob {blob[:12]} != 작업 트리 {local[:12]}")
    return problems


def _git(repo: pathlib.Path, *args: str) -> str | None:
    try:
        done = subprocess.run(["git", "-C", str(repo), *args], capture_output=True, text=True, timeout=20)
    except (OSError, subprocess.TimeoutExpired):
        return None
    if done.returncode != 0:
        return None
    return done.stdout.strip()


def check_records(dataset: dict) -> list[str]:
    """시즌 2 30점의 스키마 검사 — validate_project.py 와 같은 규칙(키·타입·길이·CC BY·api_record)."""
    vp = _validator()
    problems: list[str] = []
    artworks = dataset.get("artworks") or []
    if dataset.get("schema_version") != "1.0":
        problems.append("schema_version != 1.0")
    for key in vp.SWIFT_TOP_KEYS - set(dataset):
        problems.append(f"최상위 키 누락: {key}")

    for index in range(SEASON1_COUNT, len(artworks)):
        item = artworks[index]
        slot_no = index + 1
        missing = vp.SWIFT_ART_KEYS - set(item)
        if missing:
            problems.append(f"NO.{slot_no} 키 누락: {sorted(missing)}")
            continue
        if item.get("genre") not in {"painting", "photo", "sculpture", "literature"}:
            problems.append(f"NO.{slot_no} genre 오류: {item.get('genre')!r}")
        if not isinstance(item.get("date_start"), int) or not isinstance(item.get("date_end"), int):
            problems.append(f"NO.{slot_no} date_start/date_end 정수 아님")
        for key, limit in (("title", 200), ("creator", 200), ("date_display", 200), ("media", 200)):
            value = item.get(key)
            if not isinstance(value, str) or not value.strip() or len(value) > limit:
                problems.append(f"NO.{slot_no} {key} 길이/형식 오류")
        schedule = item.get("schedule") or {}
        if schedule.get("timezone") != "Asia/Seoul":
            problems.append(f"NO.{slot_no} schedule.timezone 이 Asia/Seoul 이 아닙니다: {schedule.get('timezone')!r}")

        source = item.get("source") or {}
        for key in ("provider", "license", "rights_url", "object_url", "verified_at", "image_license"):
            if key not in source:
                problems.append(f"NO.{slot_no} source.{key} 키가 없습니다")
        if not vp.is_day_key(source.get("verified_at") or ""):
            problems.append(f"NO.{slot_no} source.verified_at 형식 오류: {source.get('verified_at')!r}")
        for key in ("rights_url", "object_url"):
            if not str(source.get(key) or "").startswith("https://"):
                problems.append(f"NO.{slot_no} source.{key} 가 https 가 아닙니다")
        if source.get("api_record") is not None:
            problem = vp.api_record_error(item.get("artwork_id") or "", source.get("api_record"))
            if problem:
                problems.append(f"NO.{slot_no} source.api_record {problem}")
        elif str(item.get("artwork_id") or "").startswith(("aic-", "met-")):
            problems.append(f"NO.{slot_no} source.api_record 가 없습니다")
        if not str(source.get("verification") or "").strip():
            problems.append(f"NO.{slot_no} source.verification 이 비었습니다")

        story = item.get("story") or {}
        for key in ("teaser_hint", "headline", "facts", "body", "author", "reviewed", "references"):
            if key not in story:
                problems.append(f"NO.{slot_no} story.{key} 키가 없습니다")
        if len(story.get("body") or "") < 20:
            problems.append(f"NO.{slot_no} story.body 가 너무 짧습니다")
        for key, limit in (("body", 10000), ("headline", 400), ("facts", 4000), ("teaser_hint", 400)):
            value = story.get(key)
            if value is not None and (not isinstance(value, str) or len(value) > limit):
                problems.append(f"NO.{slot_no} story.{key} 길이 오류")
        if story.get("reviewed") is not True:
            problems.append(f"NO.{slot_no} story.reviewed 가 true 가 아닙니다")
        references = story.get("references") or []
        if not isinstance(references, list) or not (2 <= len(references) <= 12):
            problems.append(f"NO.{slot_no} story.references 개수 오류: {len(references) if isinstance(references, list) else references!r}")
        else:
            for ref_index, reference in enumerate(references):
                label = (reference or {}).get("label") or ""
                url = (reference or {}).get("url") or ""
                if not label.strip() or len(label) > 120:
                    problems.append(f"NO.{slot_no} references[{ref_index}].label 오류")
                if not str(url).startswith("https://") or len(url) > 2048:
                    problems.append(f"NO.{slot_no} references[{ref_index}].url 오류: {url!r}")
            # teaser_hint 는 작품명·작가명을 넣지 않는다 (사람이 확인 — 제목·작가명 부분 문자열 검사)
            teaser = str(story.get("teaser_hint") or "")
            title = str(item.get("title") or "")
            if title and title in teaser:
                problems.append(f"NO.{slot_no} teaser_hint 에 작품명({title})이 들어 있습니다")

        image = item.get("image")
        if item.get("genre") == "literature":
            if image is not None:
                problems.append(f"NO.{slot_no} 문학 항목 image 는 null 이어야 합니다")
            extras = item.get("extras") or {}
            for key in ("text_excerpt", "text_note", "source_edition"):
                if not str(extras.get(key) or "").strip():
                    problems.append(f"NO.{slot_no} 문학 extras.{key} 가 비었습니다")
        else:
            if not isinstance(image, dict):
                problems.append(f"NO.{slot_no} image 가 없습니다")
            else:
                for key in ("full", "thumbnail", "fallback", "credit"):
                    if not str(image.get(key) or "").strip():
                        problems.append(f"NO.{slot_no} image.{key} 가 비었습니다")
                for key in ("full", "thumbnail", "fallback"):
                    value = image.get(key) or ""
                    if not value.startswith("https://") or len(value) > 2048:
                        problems.append(f"NO.{slot_no} image.{key} URL 오류")
                if not re.fullmatch(r"#[0-9A-Fa-f]{6}", str(image.get("dominant_color") or "")):
                    problems.append(f"NO.{slot_no} image.dominant_color 오류")
                focal = image.get("focal_point")
                if not (isinstance(focal, list) and len(focal) == 2
                        and all(isinstance(v, (int, float)) and 0 <= v <= 1 for v in focal)):
                    problems.append(f"NO.{slot_no} image.focal_point 오류")

        extras = item.get("extras") or {}
        unknown = set(extras) - vp.SWIFT_EXTRA_KEYS
        if unknown:
            problems.append(f"NO.{slot_no} extras 미지원 키: {sorted(unknown)}")
        for key in ("accent_color", "background_color"):
            if key in extras and not re.fullmatch(r"#[0-9A-Fa-f]{6}", str(extras.get(key) or "")):
                problems.append(f"NO.{slot_no} extras.{key} 색 표기 오류")
        if not re.fullmatch(r"#[0-9A-Fa-f]{6}", str(extras.get("accent_color") or "")):
            problems.append(f"NO.{slot_no} extras.accent_color 누락/오류")
        if extras.get("genre_label") not in {"회화", "조각", "사진", "문학"}:
            problems.append(f"NO.{slot_no} extras.genre_label 오류: {extras.get('genre_label')!r}")

        for problem in vp.ccby_attribution_problems(item):
            problems.append(f"NO.{slot_no} {problem}")

    return problems


def check_size(candidate_bytes: bytes, dataset: dict) -> list[str]:
    problems: list[str] = []
    if len(candidate_bytes) > MAX_DATASET_BYTES:
        problems.append(f"직렬화 크기 {len(candidate_bytes):,} B > 상한 {MAX_DATASET_BYTES:,} B (RemoteFetchPolicy.maxDatasetBytes)")
    if len(dataset.get("artworks") or []) > MAX_ARTWORKS:
        problems.append(f"작품 수 > MAX_ARTWORKS({MAX_ARTWORKS})")
    return problems


def validate_candidate(dataset: dict, season1: dict, gongu_sha: str = GONGU_COMMIT_SHA,
                       repo: pathlib.Path | None = None) -> list[str]:
    """60점 후보 전체 검사 — 문제 목록(빈 목록 = 통과)."""
    problems: list[str] = []
    problems.extend(check_layout(dataset, season1))
    problems.extend(check_generated_at(dataset, season1))
    problems.extend(check_gongu_urls(dataset, gongu_sha=gongu_sha, repo=repo))
    problems.extend(check_records(dataset))
    problems.extend(check_size(serialize_dataset(dataset), dataset))
    return problems


# ---------------------------------------------------------------- 드라이런
def _fingerprint(path: pathlib.Path) -> dict | None:
    if not path.exists():
        return None
    data = path.read_bytes()
    return {"sha256": hashlib.sha256(data).hexdigest(), "bytes": len(data), "mtime_ns": path.stat().st_mtime_ns}


def live_snapshot() -> dict[str, dict | None]:
    return {str(path): _fingerprint(path) for path in (LIVE_JSON, BUNDLE_JSON, LIVE_SIG, FIXTURE_SIG)}


def _run(cmd: list[str], cwd: pathlib.Path | None = None, env: dict | None = None) -> dict:
    done = subprocess.run(cmd, cwd=str(cwd) if cwd else None, env=env, capture_output=True, text=True, timeout=300)
    return {"cmd": cmd, "returncode": done.returncode, "stdout": done.stdout, "stderr": done.stderr}


def dry_run(candidate_bytes: bytes, key_path: pathlib.Path | None, repo: pathlib.Path = REPO,
            keep_temp: bool = False) -> dict:
    """임시 저장소 사본에서 sign → verify → fixture → validate_project.py 를 실행한다. 라이브 무변경 확인 포함."""
    before = live_snapshot()
    temp_root = pathlib.Path(tempfile.mkdtemp(prefix="dailyart-season2-dryrun-"))
    temp_repo = temp_root / "repo"
    report: dict = {"temp_root": str(temp_root), "steps": {}, "problems": []}
    try:
        shutil.copytree(
            repo, temp_repo,
            ignore=shutil.ignore_patterns(".git", "DerivedData", "build", "node_modules", ".icon-preview"),
        )
        # 후보를 임시 사본의 라이브 자리에 씁니다 (실제 저장소는 건드리지 않음)
        (temp_repo / "daily-art.json").write_bytes(candidate_bytes)
        (temp_repo / "ios" / "Shared" / "daily-art.json").write_bytes(candidate_bytes)

        env = os.environ.copy()
        if key_path is not None:
            env["DAILYART_SIGNING_KEY"] = str(key_path)
        sign_script = temp_repo / "ios" / "tools" / "sign_dataset.py"
        validate_script = temp_repo / "ios" / "tools" / "validate_project.py"

        sign = _run([sys.executable, str(sign_script), "sign"], cwd=temp_repo, env=env)
        report["steps"]["sign"] = {k: sign[k] for k in ("returncode", "stdout", "stderr")}
        if sign["returncode"] != 0:
            report["problems"].append("sign 실패: " + (sign["stderr"] or sign["stdout"]).strip()[-500:])
            return report

        verify = _run([sys.executable, str(sign_script), "verify"], cwd=temp_repo, env=env)
        report["steps"]["verify"] = {k: verify[k] for k in ("returncode", "stdout", "stderr")}
        if verify["returncode"] != 0:
            report["problems"].append("verify 실패: " + (verify["stderr"] or verify["stdout"]).strip()[-500:])
            return report

        # 서명 전후로 데이터 바이트가 그대로인지 (sign 은 서명만 만들고 JSON 은 쓰지 않음)
        bundle_after = (temp_repo / "ios" / "Shared" / "daily-art.json").read_bytes()
        root_after = (temp_repo / "daily-art.json").read_bytes()
        report["candidate_bytes_unchanged_by_sign"] = (bundle_after == candidate_bytes and root_after == candidate_bytes)
        if not report["candidate_bytes_unchanged_by_sign"]:
            report["problems"].append("sign 이 데이터 바이트를 바꿨습니다")

        temp_sig = (temp_repo / "daily-art.json.sig").read_bytes()
        fixture = temp_repo / "ios" / "DailyMasterpieceTests" / "Fixtures" / "daily-art.json.sig"
        fixture.write_bytes(temp_sig)
        report["fixture_matches_signature"] = fixture.read_bytes() == temp_sig
        if not report["fixture_matches_signature"]:
            report["problems"].append("fixture 서명 복사본이 루트 서명과 다릅니다")

        validation = _run([sys.executable, str(validate_script)], cwd=temp_repo, env=env)
        ok_line = "OK — 정적 검증 통과"
        report["steps"]["validate"] = {
            "returncode": validation["returncode"],
            "tail": "\n".join(validation["stdout"].strip().splitlines()[-14:]),
            "stderr": validation["stderr"][-500:],
            "ok": validation["returncode"] == 0 and ok_line in validation["stdout"],
        }
        if not report["steps"]["validate"]["ok"]:
            report["problems"].append("validate_project.py 가 임시 사본에서 실패했습니다")
        # 경고 줄 수집
        warnings = []
        lines = validation["stdout"].splitlines()
        if "경고" in lines:
            idx = lines.index("경고")
            for line in lines[idx + 1:]:
                if line.startswith("  - "):
                    warnings.append(line.strip())
                elif not line.startswith(" "):
                    break
        report["validate_warnings"] = warnings
        report["signature_bytes"] = len(temp_sig)

        after = live_snapshot()
        report["live_files_unchanged"] = (before == after)
        report["live_before"] = before
        report["live_after"] = after
        if not report["live_files_unchanged"]:
            report["problems"].append("드라이런이 라이브 파일을 바꿨습니다!")
    finally:
        if keep_temp:
            report["kept_temp"] = str(temp_root)
        else:
            shutil.rmtree(temp_root, ignore_errors=True)
            report["temp_root"] = "(삭제됨)"
    return report


# ---------------------------------------------------------------- 자기 검사
def run_selftest(season1: dict, draft: list[dict], generated_at: str, gongu_sha: str = GONGU_COMMIT_SHA,
                 repo: pathlib.Path = REPO) -> list[str]:
    """후보·검사 함수의 단위 자기 검사 — 실패 목록(빈 목록 = 통과)."""
    failures: list[str] = []

    candidate = build_candidate(season1, draft, generated_at)
    base = validate_candidate(candidate, season1, gongu_sha=gongu_sha, repo=repo)
    if base:
        return ["기준선 실패 — 정상 후보가 검사를 통과하지 못합니다: " + "; ".join(base[:5])]

    def expect_problem(label: str, mutated: dict, keyword: str | None = None) -> None:
        problems = validate_candidate(mutated, season1, gongu_sha=gongu_sha, repo=repo)
        if not problems:
            failures.append(f"자가 검사 실패 — '{label}' 변이를 잡지 못했습니다")
        elif keyword and not any(keyword in p for p in problems):
            failures.append(f"자가 검사 실패 — '{label}' 변이의 사유가 '{keyword}' 가 아닙니다: {problems[:2]}")

    # 1) artwork_id 중복
    mutated = copy.deepcopy(candidate)
    mutated["artworks"][40]["artwork_id"] = mutated["artworks"][39]["artwork_id"]
    expect_problem("artwork_id 중복", mutated, "artwork_id 중복")

    # 2) 날짜 구멍 (NO.45 를 하루 밀기)
    mutated = copy.deepcopy(candidate)
    mutated["artworks"][44]["schedule"]["day"] = "2027-01-17"
    expect_problem("날짜 구멍", mutated, "날짜 연속성")

    # 3) 공유마당 URL — 브랜치(main) 경로
    mutated = copy.deepcopy(candidate)
    for item in mutated["artworks"]:
        if item["artwork_id"] == "gongu-13216448":
            item["image"]["full"] = item["image"]["full"].replace(gongu_sha, "main")
    expect_problem("공유마당 main 브랜치 URL", mutated, "40자리 SHA")

    # 4) 공유마당 URL — 39자리 SHA
    mutated = copy.deepcopy(candidate)
    for item in mutated["artworks"]:
        if item["artwork_id"] == "gongu-13216263":
            item["image"]["thumbnail"] = item["image"]["thumbnail"].replace(gongu_sha, gongu_sha[:-1])
    expect_problem("공유마당 39자리 SHA", mutated, "40자리 SHA")

    # 5) generated_at 미상향(같은 값)
    mutated = copy.deepcopy(candidate)
    mutated["generated_at"] = season1["generated_at"]
    expect_problem("generated_at 동일", mutated, "generated_at")

    # 6) 시즌 1 1글자 변형
    mutated = copy.deepcopy(candidate)
    mutated["artworks"][0]["title"] = mutated["artworks"][0]["title"][:-1] + "!"
    expect_problem("시즌 1 NO.01 제목 1글자", mutated, "시즌 1 보존 가드")

    # 7) 시즌 2 항목 누락 (59점)
    mutated = copy.deepcopy(candidate)
    mutated["artworks"] = mutated["artworks"][:-1]
    expect_problem("시즌 2 항목 누락(59점)", mutated, "작품 수")

    # 8) 라인업 순서 어긋남 (NO.31 ↔ NO.32 교환)
    mutated = copy.deepcopy(candidate)
    mutated["artworks"][30], mutated["artworks"][31] = mutated["artworks"][31], mutated["artworks"][30]
    expect_problem("라인업 순서 교환", mutated, "확정 라인업")

    # 9) 크기 상한 (직렬화 1 MiB)
    dataset = copy.deepcopy(candidate)
    dataset["artworks"][30]["story"]["body"] = "가" * (MAX_DATASET_BYTES // 2)
    problems = check_size(serialize_dataset(dataset), dataset)
    if not problems:
        failures.append("자가 검사 실패 — 크기 상한 초과를 잡지 못했습니다")

    # 10) 정상 후보 — generated_at 이 1초 뒤면 통과해야 한다
    later = copy.deepcopy(candidate)
    dt = parse_iso8601(season1["generated_at"]) + datetime.timedelta(seconds=1)
    later["generated_at"] = dt.isoformat()
    if validate_candidate(later, season1, gongu_sha=gongu_sha, repo=repo):
        failures.append("자가 검사 실패 — generated_at 이 1초 뒤인 정상 후보가 거부됩니다")

    return failures


# ---------------------------------------------------------------- CLI
def _print_summary(candidate: dict, candidate_bytes: bytes) -> None:
    artworks = candidate.get("artworks") or []
    print(f"후보: {len(artworks)}점, range {candidate.get('range')}, generated_at {candidate.get('generated_at')}")
    print(f"직렬화 {len(candidate_bytes):,} B (상한 {MAX_DATASET_BYTES:,} B) · SHA-256 {hashlib.sha256(candidate_bytes).hexdigest()}")
    season2 = artworks[SEASON1_COUNT:]
    print("시즌 2 30점(NO.31~60):")
    for offset, item in enumerate(season2):
        image = item.get("image") or {}
        print(f"  NO.{SEASON1_COUNT + offset + 1:02d} {item.get('schedule', {}).get('day')} {item.get('genre'):9s} "
              f"{item.get('artwork_id'):40s} {item.get('title')}")


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="하루 한 점 시즌 2 60점 후보 빌드·검증·드라이런")
    parser.add_argument("--season2", default=str(DEFAULT_DRAFT), help="시즌 2 30점 작업 사본 JSON (기본: 저장소 옆 drafts/…)")
    parser.add_argument("--out", default=None, help="60점 후보 JSON 출력 경로 (저장소 밖만 허용)")
    parser.add_argument("--generated-at", default=None, help="후보 generated_at (ISO 8601, 기본: 지금 KST)")
    parser.add_argument("--gongu-sha", default=GONGU_COMMIT_SHA, help="공유마당 파생본 40자리 커밋 SHA")
    parser.add_argument("--dry-run", action="store_true", help="임시 사본에서 sign→verify→validate→fixture 확인")
    parser.add_argument("--key", default=None, help="Ed25519 개인키 경로 (드라이런 서명용 · 또는 DAILYART_SIGNING_KEY)")
    parser.add_argument("--keep-temp", action="store_true", help="드라이런 임시 폴더를 남깁니다")
    parser.add_argument("--selftest", action="store_true", help="검사 함수 자기 검사만 실행")
    parser.add_argument("--json-report", default=None, help="드라이런/셀프테스트 결과 JSON 저장 경로")
    args = parser.parse_args(argv)

    season1 = json.loads(LIVE_JSON.read_text(encoding="utf-8"))
    draft_path = pathlib.Path(args.season2).expanduser()
    if not draft_path.is_absolute():
        draft_path = (pathlib.Path.cwd() / draft_path).resolve()
    if not draft_path.exists():
        print(f"시즌 2 작업 사본이 없습니다: {draft_path}", file=sys.stderr)
        return 2
    draft = load_draft(draft_path)
    generated_at = args.generated_at or now_kst_iso()

    if args.selftest:
        failures = run_selftest(season1, draft, generated_at, gongu_sha=args.gongu_sha, repo=REPO)
        if args.json_report:
            pathlib.Path(args.json_report).write_text(json.dumps({"selftest_failures": failures}, ensure_ascii=False, indent=1), encoding="utf-8")
        if failures:
            print("자가 검사 실패:")
            for failure in failures:
                print(f"  - {failure}")
            return 1
        print("OK — build_season2 자가 검사 10종 통과 (기준선 후보 + 변이 9종)")
        return 0

    candidate = build_candidate(season1, draft, generated_at)
    problems = validate_candidate(candidate, season1, gongu_sha=args.gongu_sha, repo=REPO)
    candidate_bytes = serialize_dataset(candidate)
    if problems:
        print("후보 검사 실패:")
        for problem in problems:
            print(f"  - {problem}")
        return 1

    _print_summary(candidate, candidate_bytes)

    wrote_out = False
    if args.out:
        out_path = pathlib.Path(args.out).expanduser()
        if not out_path.is_absolute():
            out_path = (pathlib.Path.cwd() / out_path).resolve()
        resolved = out_path.resolve()
        protected = {p.resolve() for p in (LIVE_JSON, BUNDLE_JSON, LIVE_SIG, FIXTURE_SIG)}
        if resolved in protected:
            print(f"거부: --out 이 라이브 파일입니다: {resolved}", file=sys.stderr)
            return 2
        try:
            resolved.relative_to(REPO.resolve())
            inside = True
        except ValueError:
            inside = False
        if inside:
            print(f"거부: --out 이 저장소 안입니다(저장소 밖 임시 경로만 허용): {resolved}", file=sys.stderr)
            return 2
        resolved.parent.mkdir(parents=True, exist_ok=True)
        resolved.write_bytes(candidate_bytes)
        wrote_out = True
        print(f"후보 기록: {resolved} ({len(candidate_bytes):,} B)")

    if args.dry_run:
        key_path = pathlib.Path(args.key).expanduser() if args.key else None
        if key_path is None and os.environ.get("DAILYART_SIGNING_KEY"):
            key_path = pathlib.Path(os.environ["DAILYART_SIGNING_KEY"]).expanduser()
        if key_path is None or not key_path.exists():
            print("드라이런에는 서명 개인키가 필요합니다: --key <경로> 또는 DAILYART_SIGNING_KEY", file=sys.stderr)
            return 2
        report = dry_run(candidate_bytes, key_path, repo=REPO, keep_temp=args.keep_temp)
        if args.json_report:
            pathlib.Path(args.json_report).write_text(json.dumps(report, ensure_ascii=False, indent=1), encoding="utf-8")
        print("드라이런 결과:")
        steps = report.get("steps", {})
        for name in ("sign", "verify"):
            if name in steps:
                print(f"  {name}: rc={steps[name]['returncode']} {(steps[name]['stdout'] or steps[name]['stderr']).strip().splitlines()[-1] if (steps[name]['stdout'] or steps[name]['stderr']).strip() else ''}")
        validate_step = steps.get("validate")
        if validate_step:
            print(f"  validate: rc={validate_step['returncode']} ok={validate_step['ok']}")
            for line in validate_step["tail"].splitlines()[-4:]:
                print(f"    {line}")
        print(f"  fixture == 서명: {report.get('fixture_matches_signature')} · 서명 후 데이터 바이트 불변: {report.get('candidate_bytes_unchanged_by_sign')}")
        print(f"  라이브 4파일 무변경: {report.get('live_files_unchanged')}")
        print(f"  validate 경고 {len(report.get('validate_warnings') or [])}건")
        if report.get("problems"):
            print("드라이런 실패:")
            for problem in report["problems"]:
                print(f"  - {problem}")
            return 1
        print("OK — 60점 후보 드라이런 통과 (sign → verify → fixture → validate_project, 라이브 무변경)")
        return 0

    if not wrote_out:
        print("후보 검사만 통과했습니다. 후보를 쓰려면 --out <저장소 밖 경로>, 서명·검증까지 확인하려면 --dry-run.", file=sys.stderr)
        return 0
    return 0


if __name__ == "__main__":
    sys.exit(main())
