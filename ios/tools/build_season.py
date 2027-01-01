#!/usr/bin/env python3
"""범용 시즌 빌드·검증 도구 — 시즌 3(2027-02-01~) 이후 (2027-01-01 · 제안 1 ⓐ)

`build_season2.py`(시즌 2 전용 하드코딩)는 그대로 두고, 그 뒤 시즌을 이어 붙일 때 쓰는 범용 빌더입니다.
지금 라이브 데이터(기본 `daily-art.json`, `--base` 로 교체)의 **모든 기존 작품을 한 글자도 바꾸지 않고**
앞에 두고, `--draft` 로 받은 새 시즌 작품 목록을 뒤에 이어 붙인 후보를 만듭니다.

시즌 3 은 길이가 아직 정해지지 않았습니다(2027-01-01 기준 28일 vs 30일). 둘 다 인자로 지원합니다.
  · 28일 — `--season 3 --start 2027-02-01 --end 2027-02-28` (또는 `--days 28`) → NO. 61~88
  · 30일 — `--season 3 --start 2027-02-01 --end 2027-03-02` (또는 `--days 30`) → NO. 61~90
`--end` 와 `--days` 를 둘 다 주면 서로 맞는지 확인하고, 다르면 거부합니다. 둘 중 하나는 반드시 필요합니다.

검사 항목
  1. 기존 구간 보존 — `season1_guard.check_all_seasons_preserved`(시즌 1·2 앵커) + 기존 작품 배열 정규화 해시 비교
  2. 새 시즌 시작일이 기존 `range.end` 다음 날인지(하루도 빠지지 않는 연속), 새 시즌 날짜가 `--start` 부터 하루 1점인지
  3. 작품 수 == 기존 + 창 길이, `artwork_id`·`day` 중복 0, `range ==` 첫·마지막 `day`, `--end` == 마지막 날
  4. (선택) `--lineup` 으로 받은 확정 슬롯 ID 순서와 일치
  5. `generated_at` 이 이전 값보다 엄격히 증가(ISO 8601)
  6. 스키마(필수 키·타입·길이·CC BY 4.0 표시 요건·api_record 형식·`teaser_hint` 에 작품명 금지)
  7. `raw.githubusercontent.com` 이미지 URL 은 40자리 커밋 SHA 고정(브랜치 경로 금지)
  8. 직렬화 1 MiB 이하(`RemoteFetchPolicy.maxDatasetBytes`) · 작품 수 400 이하(`maxArtworks`)

`--dry-run`
  저장소를 임시 폴더로 복사해 후보를 넣고 `sign → verify → fixture 복사·비교 → validate_project.py` 를
  그 안에서 실행합니다. 라이브 `daily-art.json`·`ios/Shared/daily-art.json`·`daily-art.json.sig`·테스트 픽스처는
  바꾸지 않으며 시작·끝 SHA-256 으로 무변경을 확인합니다.
  시즌 3 후보는 `range.end` 가 달라지므로, **임시 사본 안에서만** `validate_project.py` 의
  `DATA_COVERAGE_END` 를 후보 마지막 날로 바꿔 정적 검증을 끝까지 돌립니다(라이브 파일은 그대로).
  실제 주입 때는 `CURATION_GUIDE.md` §3.4 6단계대로 `DATA_COVERAGE_END` 와 문서 만료일을 함께 고칩니다.

이 도구는 라이브 파일에 쓰지 않습니다. `--out` 은 저장소 밖 경로만 허용합니다.

예
  python3 ios/tools/build_season.py --season 3 --draft ../drafts/season3_artworks.json \\
      --start 2027-02-01 --days 28 --out /tmp/daily-art-88.json
  python3 ios/tools/build_season.py --season 3 --draft ../drafts/season3_artworks.json \\
      --start 2027-02-01 --end 2027-03-02 --dry-run --key ~/.dailyart/keys/dailyart-ed25519.key
  python3 ios/tools/build_season.py --selftest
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

# ios/Shared/RemoteFetcher.swift `RemoteFetchPolicy.maxDatasetBytes` / `maxArtworks`
MAX_DATASET_BYTES = 1_048_576
MAX_ARTWORKS = 400
KST = datetime.timezone(datetime.timedelta(hours=9))
RAW_BASE = "https://raw.githubusercontent.com/yunsumin94/daily-art-data"
SHA40 = re.compile(r"^[0-9a-f]{40}$")
DATA_COVERAGE_PATTERN = re.compile(r'^DATA_COVERAGE_END = "(\d{4}-\d{2}-\d{2})"$', re.M)


class WindowError(ValueError):
    """--start / --end / --days 조합이 올바르지 않습니다."""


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
    """daily-art.json 배포 형식 — `indent=2` + 끝 개행, UTF-8 (build_season2.serialize_dataset 과 같은 바이트)."""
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


def load_lineup(value: str | None) -> list[str] | None:
    """`--lineup` — 쉼표로 이은 ID 목록 또는 JSON 파일(문자열 배열 / {"slot_ids": [...]} / {"artworks": [...]})."""
    if not value:
        return None
    text = value.strip()
    candidate = pathlib.Path(text).expanduser()
    if candidate.exists() and candidate.is_file():
        data = json.loads(candidate.read_text(encoding="utf-8"))
        if isinstance(data, dict):
            data = data.get("slot_ids") or data.get("artwork_ids") or data.get("artworks") or []
        ids: list[str] = []
        for item in data:
            if isinstance(item, dict):
                ids.append(str(item.get("artwork_id") or ""))
            else:
                ids.append(str(item))
        return ids
    return [part.strip() for part in text.split(",") if part.strip()]


# ---------------------------------------------------------------- 창(기간) 계산
def resolve_window(start: str, end: str | None = None, days: int | None = None) -> tuple[str, str, int]:
    """시작일 + (마지막 날 또는 일수) → (시작일, 마지막 날, 일수). 28일·30일 모두 지원."""
    if not start:
        raise WindowError("--start 가 필요합니다 (예: 2027-02-01)")
    try:
        start_date = datetime.date.fromisoformat(start)
    except ValueError as exc:
        raise WindowError(f"--start 가 날짜가 아닙니다: {start!r} (YYYY-MM-DD)") from exc

    end_date: datetime.date | None = None
    if end:
        try:
            end_date = datetime.date.fromisoformat(end)
        except ValueError as exc:
            raise WindowError(f"--end 가 날짜가 아닙니다: {end!r} (YYYY-MM-DD)") from exc

    if days is None and end_date is None:
        raise WindowError("--end 또는 --days 중 하나는 필요합니다 (시즌 3 예: --days 28 또는 --days 30)")
    if days is not None:
        if not isinstance(days, int) or days < 1:
            raise WindowError(f"--days 가 1 이상의 정수가 아닙니다: {days!r}")
        if days > 3660:
            raise WindowError(f"--days 가 너무 큽니다: {days}")
        from_days = start_date + datetime.timedelta(days=days - 1)
        if end_date is not None and end_date != from_days:
            raise WindowError(
                f"--end {end} 와 --days {days} 가 서로 다릅니다 "
                f"(시작 {start}, {days}일이면 마지막 날 {from_days.isoformat()})"
            )
        end_date = from_days

    assert end_date is not None
    if end_date < start_date:
        raise WindowError(f"--end {end_date.isoformat()} 가 --start {start_date.isoformat()} 보다 앞입니다")
    resolved_days = (end_date - start_date).days + 1
    return start_date.isoformat(), end_date.isoformat(), resolved_days


def day_after(day: str) -> str:
    return (datetime.date.fromisoformat(day) + datetime.timedelta(days=1)).isoformat()


def base_range_end(base_dataset: dict) -> str | None:
    artworks = base_dataset.get("artworks") or []
    if artworks:
        last_day = (artworks[-1].get("schedule") or {}).get("day")
        if isinstance(last_day, str):
            return last_day
    data_range = base_dataset.get("range") or {}
    return data_range.get("end")


# ---------------------------------------------------------------- 후보 만들기
def build_candidate(base_dataset: dict, season_artworks: list[dict], generated_at: str) -> dict:
    """기존 작품 전부(그대로 복사) + 새 시즌 작품 → 이어 붙인 후보 dataset."""
    base_artworks = copy.deepcopy(base_dataset.get("artworks") or [])
    new_artworks = copy.deepcopy(season_artworks)
    artworks = base_artworks + new_artworks
    data_range = base_dataset.get("range") or {}
    start = data_range.get("start") or (((artworks[0].get("schedule") or {}).get("day")) if artworks else None)
    end = None
    if new_artworks:
        end = (new_artworks[-1].get("schedule") or {}).get("day")
    if end is None:
        end = base_range_end(base_dataset)
    return {
        "schema_version": base_dataset.get("schema_version", "1.0"),
        "generated_at": generated_at,
        "timezone": base_dataset.get("timezone", "Asia/Seoul"),
        "range": {"start": start, "end": end},
        "artworks": artworks,
    }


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


def check_layout(
    dataset: dict,
    base_dataset: dict,
    season: int,
    start_day: str,
    end_day: str,
    count: int,
    slot_ids: list[str] | None = None,
) -> list[str]:
    """기존 구간 보존 · 날짜 연속 · 개수 · artwork_id/day 중복 · range · 라인업 순서."""
    problems: list[str] = []
    label = f"시즌 {season}"
    artworks = dataset.get("artworks")
    if not isinstance(artworks, list):
        return ["artworks 가 목록이 아닙니다"]

    base_artworks = base_dataset.get("artworks") or []
    base_count = len(base_artworks)
    total = base_count + count

    if len(artworks) != total:
        problems.append(f"작품 수 {len(artworks)} != {total}(기존 {base_count} + {label} {count})")

    # 기존 구간은 배열 전체가 원본과 정확히 같아야 한다 (정규화 해시 비교)
    if len(artworks) >= base_count and normalized_sha256(artworks[:base_count]) != normalized_sha256(base_artworks):
        problems.append(f"기존 {base_count}점 구간이 원본과 다릅니다 (기존 시즌은 한 글자도 바꾸지 않습니다)")

    # 고정 시즌(시즌 1·2) 무변경 가드
    problems.extend(f"시즌 보존 가드 — {p}" for p in _guard().check_all_seasons_preserved(dataset))

    base_end = base_range_end(base_dataset)
    expected_start = day_after(base_end) if base_end else None
    if expected_start and start_day != expected_start:
        problems.append(f"{label} 시작일 {start_day!r} 이 기존 데이터 마지막 날 다음 날 {expected_start!r} 과 다릅니다 (하루도 빠지면 안 됩니다)")

    start_date = datetime.date.fromisoformat(start_day)
    seen_ids: dict[str, int] = {}
    seen_days: dict[str, int] = {}
    for index, item in enumerate(artworks):
        if not isinstance(item, dict):
            problems.append(f"artworks[{index}] 가 객체가 아닙니다")
            continue
        day = (item.get("schedule") or {}).get("day")
        if day in seen_days:
            problems.append(f"schedule.day 중복: {day} (NO.{seen_days[day] + 1:02d} · NO.{index + 1:02d})")
        else:
            seen_days[day] = index
        artwork_id = item.get("artwork_id")
        if artwork_id in seen_ids:
            problems.append(f"artwork_id 중복: {artwork_id} (NO.{seen_ids[artwork_id] + 1:02d} · NO.{index + 1:02d})")
        else:
            seen_ids[artwork_id] = index
        if index >= base_count:
            offset = index - base_count
            expected_day = (start_date + datetime.timedelta(days=offset)).isoformat()
            if day != expected_day:
                problems.append(
                    f"NO.{index + 1:02d} schedule.day {day!r} != 기대 {expected_day!r} ({label} 날짜 연속성·순서)"
                )
            if (item.get("schedule") or {}).get("timezone") != "Asia/Seoul":
                problems.append(f"NO.{index + 1:02d} schedule.timezone 이 Asia/Seoul 이 아닙니다")

    data_range = dataset.get("range") or {}
    base_start = (base_dataset.get("range") or {}).get("start")
    first_day = ((artworks[0].get("schedule") or {}).get("day")) if artworks else None
    last_day = ((artworks[-1].get("schedule") or {}).get("day")) if artworks else None
    if data_range.get("start") != first_day or (base_start and data_range.get("start") != base_start):
        problems.append(
            f"range.start {data_range.get('start')!r} 이 첫 day {first_day!r} / 기존 시작일 {base_start!r} 과 다릅니다"
        )
    if data_range.get("end") != last_day or data_range.get("end") != end_day:
        problems.append(
            f"range.end {data_range.get('end')!r} 이 마지막 day {last_day!r} / {label} 마지막 날 {end_day!r} 과 다릅니다"
        )
    if expected_start and last_day != end_day:
        problems.append(f"마지막 작품 날짜 {last_day!r} 가 {label} 마지막 날 {end_day!r} 과 다릅니다")

    if slot_ids is not None:
        if len(slot_ids) != count:
            problems.append(f"--lineup 슬롯 수 {len(slot_ids)} != {label} {count}점")
        new_artworks = artworks[base_count:base_count + count]
        for offset, item in enumerate(new_artworks):
            expected_id = slot_ids[offset] if offset < len(slot_ids) else None
            if not isinstance(item, dict):
                continue
            if item.get("artwork_id") != expected_id:
                problems.append(f"NO.{base_count + offset + 1} artwork_id {item.get('artwork_id')!r} != 확정 라인업 {expected_id!r}")
    return problems


def check_pinned_urls(dataset: dict) -> list[str]:
    """`raw.githubusercontent.com` 이미지·출처 URL 은 브랜치가 아니라 40자리 커밋 SHA 로 고정."""
    problems: list[str] = []
    for index, item in enumerate(dataset.get("artworks") or []):
        if not isinstance(item, dict):
            continue
        artwork_id = item.get("artwork_id")
        image = item.get("image") if isinstance(item.get("image"), dict) else {}
        urls = [(f"image.{key}", image.get(key)) for key in ("full", "thumbnail", "fallback")]
        source = item.get("source") if isinstance(item.get("source"), dict) else {}
        urls.append(("source.object_url", source.get("object_url")))
        for key, url in urls:
            if isinstance(url, str) and url.startswith(f"{RAW_BASE}/"):
                tail = url[len(RAW_BASE) + 1:]
                if not re.match(r"^[0-9a-f]{40}/", tail):
                    problems.append(
                        f"NO.{index + 1:02d} ({artwork_id}) {key} 가 커밋 SHA 고정이 아닙니다: {url}"
                    )
    return problems


def check_records(dataset: dict, first_index: int) -> list[str]:
    """새 시즌 레코드(first_index 부터 끝)의 스키마 검사 — validate_project.py 와 같은 규칙."""
    vp = _validator()
    problems: list[str] = []
    artworks = dataset.get("artworks") or []
    if dataset.get("schema_version") != "1.0":
        problems.append("schema_version != 1.0")
    for key in vp.SWIFT_TOP_KEYS - set(dataset):
        problems.append(f"최상위 키 누락: {key}")

    for index in range(first_index, len(artworks)):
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
        problems.append(
            f"직렬화 크기 {len(candidate_bytes):,} B > 상한 {MAX_DATASET_BYTES:,} B (RemoteFetchPolicy.maxDatasetBytes)"
        )
    if len(dataset.get("artworks") or []) > MAX_ARTWORKS:
        problems.append(f"작품 수 > MAX_ARTWORKS({MAX_ARTWORKS})")
    return problems


def validate_candidate(
    dataset: dict,
    base_dataset: dict,
    season: int,
    start_day: str,
    end_day: str,
    count: int,
    slot_ids: list[str] | None = None,
) -> list[str]:
    """후보 전체 검사 — 문제 목록(빈 목록 = 통과)."""
    problems: list[str] = []
    problems.extend(check_layout(dataset, base_dataset, season, start_day, end_day, count, slot_ids))
    problems.extend(check_generated_at(dataset, base_dataset))
    problems.extend(check_pinned_urls(dataset))
    problems.extend(check_records(dataset, len(base_dataset.get("artworks") or [])))
    problems.extend(check_size(serialize_dataset(dataset), dataset))
    return problems


# ---------------------------------------------------------------- 합성 시험 자료 (셀프테스트·단위 테스트용)
def synthetic_artworks(base_dataset: dict, start_day: str, count: int, prefix: str = "selftest-s3") -> list[dict]:
    """기존 데이터의 문학 레코드 하나를 복제해 날짜·id·제목만 바꾼 합성 새 시즌 레코드.

    스키마·문학 요건·CC 표시 요건을 그대로 만족하므로, 형식 검사를 통과하는지 확인하는 데 씁니다.
    (실제 시즌 3 콘텐츠가 아닙니다 — 저장소·라이브 데이터에는 절대 쓰지 않습니다.)
    """
    artworks = base_dataset.get("artworks") or []
    template = None
    for item in reversed(artworks):
        if isinstance(item, dict) and item.get("genre") == "literature" and item.get("image") is None:
            template = item
            break
    if template is None and artworks:
        template = artworks[-1]
    if template is None:
        raise ValueError("합성 레코드를 만들 원본 작품이 없습니다")
    start_date = datetime.date.fromisoformat(start_day)
    out: list[dict] = []
    for offset in range(count):
        record = copy.deepcopy(template)
        record["artwork_id"] = f"{prefix}-{offset + 1:02d}"
        record["title"] = f"합성 시험 작품 {offset + 1:02d}"
        record["schedule"]["day"] = (start_date + datetime.timedelta(days=offset)).isoformat()
        source = record.get("source")
        if isinstance(source, dict):
            source.pop("api_record", None)
        out.append(record)
    return out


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


def patch_coverage_end_in_copy(temp_repo: pathlib.Path, end_day: str) -> dict:
    """임시 사본의 validate_project.py 에서만 DATA_COVERAGE_END 를 후보 마지막 날로 바꿉니다.

    라이브 파일은 건드리지 않습니다. 실제 주입 PR 에서는 이 상수와 문서 만료일을 함께 고칩니다.
    """
    path = temp_repo / "ios" / "tools" / "validate_project.py"
    if not path.exists():
        return {"patched": False, "reason": "validate_project.py 가 임시 사본에 없습니다"}
    source = path.read_text(encoding="utf-8")
    match = DATA_COVERAGE_PATTERN.search(source)
    if match is None:
        return {"patched": False, "reason": "DATA_COVERAGE_END 상수 줄을 찾지 못했습니다"}
    original = match.group(1)
    if original == end_day:
        return {"patched": False, "original": original, "temporary": end_day, "reason": "이미 같은 날짜"}
    patched = DATA_COVERAGE_PATTERN.sub(f'DATA_COVERAGE_END = "{end_day}"', source, count=1)
    path.write_text(patched, encoding="utf-8")
    return {"patched": True, "original": original, "temporary": end_day}


def dry_run(
    candidate_bytes: bytes,
    key_path: pathlib.Path | None,
    end_day: str,
    repo: pathlib.Path = REPO,
    keep_temp: bool = False,
) -> dict:
    """임시 저장소 사본에서 sign → verify → fixture → validate_project.py 를 실행한다. 라이브 무변경 확인 포함."""
    before = live_snapshot()
    temp_root = pathlib.Path(tempfile.mkdtemp(prefix="dailyart-season-dryrun-"))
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

        # 시즌이 늘면 range.end 가 바뀌므로, 임시 사본의 고정 기준일만 후보 마지막 날로 맞춥니다.
        report["coverage_end"] = patch_coverage_end_in_copy(temp_repo, end_day)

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
def run_selftest(base_dataset: dict, repo: pathlib.Path = REPO) -> list[str]:
    """28일·30일 창 + 변이 검사 자기 검사 — 실패 목록(빈 목록 = 통과)."""
    failures: list[str] = []
    base_end = base_range_end(base_dataset)
    if not base_end:
        return ["기준선 실패 — 기존 데이터의 마지막 날(range.end)을 찾지 못했습니다"]
    start_day = day_after(base_end)
    generated_at = (parse_iso8601(base_dataset.get("generated_at") or "") + datetime.timedelta(days=1)).isoformat()

    # 1) 28일·30일 두 창 모두 정상 후보가 통과해야 한다
    candidates = {}
    for days, end_day in ((28, (datetime.date.fromisoformat(start_day) + datetime.timedelta(days=27)).isoformat()),
                          (30, (datetime.date.fromisoformat(start_day) + datetime.timedelta(days=29)).isoformat())):
        draft = synthetic_artworks(base_dataset, start_day, days)
        candidate = build_candidate(base_dataset, draft, generated_at)
        problems = validate_candidate(candidate, base_dataset, 3, start_day, end_day, days)
        if problems:
            failures.append(f"기준선 실패 — {days}일 후보가 검사를 통과하지 못합니다: " + "; ".join(problems[:5]))
            continue
        candidates[days] = (candidate, end_day)

    if not candidates:
        return failures

    candidate, end_day = candidates[28]

    def expect_problem(label: str, mutated: dict, keyword: str | None = None, days: int = 28) -> None:
        problems = validate_candidate(mutated, base_dataset, 3, start_day, end_day, days)
        if not problems:
            failures.append(f"자가 검사 실패 — '{label}' 변이를 잡지 못했습니다")
        elif keyword and not any(keyword in p for p in problems):
            failures.append(f"자가 검사 실패 — '{label}' 변이의 사유가 '{keyword}' 가 아닙니다: {problems[:2]}")

    # 2) 새 시즌 artwork_id 중복
    mutated = copy.deepcopy(candidate)
    mutated["artworks"][-1]["artwork_id"] = mutated["artworks"][-2]["artwork_id"]
    expect_problem("새 시즌 artwork_id 중복", mutated, "artwork_id 중복")

    # 3) 날짜 구멍 (새 시즌 5번째를 하루 밀기)
    mutated = copy.deepcopy(candidate)
    new_start_index = len(base_dataset.get("artworks") or [])
    gap_day = (datetime.date.fromisoformat(start_day) + datetime.timedelta(days=5)).isoformat()
    mutated["artworks"][new_start_index + 4]["schedule"]["day"] = gap_day
    expect_problem("새 시즌 날짜 구멍", mutated, "날짜 연속성")

    # 4) 시작일이 기존 마지막 날 다음 날이 아님
    wrong_start = (datetime.date.fromisoformat(start_day) + datetime.timedelta(days=1)).isoformat()
    wrong_end = (datetime.date.fromisoformat(end_day) + datetime.timedelta(days=1)).isoformat()
    problems = check_layout(candidate, base_dataset, 3, wrong_start, wrong_end, 28)
    if not any("시작일" in p for p in problems):
        failures.append("자가 검사 실패 — 하루 늦은 시작일을 잡지 못했습니다")

    # 5) 기존 시즌 변형 (시즌 2 NO.31 제목 1글자)
    mutated = copy.deepcopy(candidate)
    title = mutated["artworks"][30]["title"]
    mutated["artworks"][30]["title"] = title[:-1] + ("X" if title[-1] != "X" else "Y")
    expect_problem("기존 시즌 2 NO.31 제목 1글자", mutated, "시즌 보존 가드")

    # 6) generated_at 미상향(같은 값)
    mutated = copy.deepcopy(candidate)
    mutated["generated_at"] = base_dataset["generated_at"]
    expect_problem("generated_at 동일", mutated, "generated_at")

    # 7) 범위 밖 raw.githubusercontent.com 브랜치 URL
    mutated = copy.deepcopy(candidate)
    mutated["artworks"][new_start_index]["source"]["object_url"] = (
        "https://raw.githubusercontent.com/yunsumin94/daily-art-data/main/images/x/full.jpg"
    )
    expect_problem("브랜치 고정 raw URL", mutated, "커밋 SHA 고정")

    # 8) 크기 상한 (직렬화 1 MiB)
    big = copy.deepcopy(candidate)
    big["artworks"][new_start_index]["story"]["body"] = "가" * (MAX_DATASET_BYTES // 2)
    if not check_size(serialize_dataset(big), big):
        failures.append("자가 검사 실패 — 크기 상한 초과를 잡지 못했습니다")

    # 9) 라인업 순서 어긋남 (--lineup)
    ids = [item["artwork_id"] for item in candidate["artworks"][new_start_index:]]
    swapped = list(ids)
    swapped[0], swapped[1] = swapped[1], swapped[0]
    problems = check_layout(candidate, base_dataset, 3, start_day, end_day, 28, slot_ids=swapped)
    if not any("확정 라인업" in p for p in problems):
        failures.append("자가 검사 실패 — 라인업 순서 어긋남을 잡지 못했습니다")

    # 10) 30일 후보: 28일 창으로 검사하면 작품 수가 달라 실패해야 한다
    candidate30, end30 = candidates[30]
    problems = validate_candidate(candidate30, base_dataset, 3, start_day, end_day, 28)
    if not any("작품 수" in p for p in problems):
        failures.append("자가 검사 실패 — 30일 후보를 28일 창으로 검사해도 통과합니다")

    # 11) 정상 후보 — generated_at 이 1초 뒤여도 통과
    later = copy.deepcopy(candidate)
    later["generated_at"] = (parse_iso8601(generated_at) + datetime.timedelta(seconds=1)).isoformat()
    if validate_candidate(later, base_dataset, 3, start_day, end_day, 28):
        failures.append("자가 검사 실패 — generated_at 이 1초 뒤인 정상 후보가 거부됩니다")

    return failures


# ---------------------------------------------------------------- 출력·CLI
def _print_summary(candidate: dict, candidate_bytes: bytes, season: int, base_count: int) -> None:
    artworks = candidate.get("artworks") or []
    print(f"후보: {len(artworks)}점(기존 {base_count} + 시즌 {season} {len(artworks) - base_count}), range {candidate.get('range')}, generated_at {candidate.get('generated_at')}")
    pct = len(candidate_bytes) / MAX_DATASET_BYTES * 100
    print(f"직렬화 {len(candidate_bytes):,} B (상한 {MAX_DATASET_BYTES:,} B 의 {pct:.1f}%) · SHA-256 {hashlib.sha256(candidate_bytes).hexdigest()}")
    for offset, item in enumerate(artworks[base_count:]):
        print(f"  NO.{base_count + offset + 1:02d} {item.get('schedule', {}).get('day')} {item.get('genre'):9s} "
              f"{item.get('artwork_id'):40s} {item.get('title')}")


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="하루 한 점 범용 시즌 빌더 — 시즌 3 이후 이어 붙이기 후보 빌드·검증·드라이런")
    parser.add_argument("--season", type=int, default=3, help="새 시즌 번호 (기본 3)")
    parser.add_argument("--draft", default=None, help="새 시즌 작품 목록 JSON (배열 또는 {\"artworks\": [...]})")
    parser.add_argument("--start", default=None, help="새 시즌 첫날 YYYY-MM-DD (예: 2027-02-01)")
    parser.add_argument("--end", default=None, help="새 시즌 마지막 날 YYYY-MM-DD (예: 2027-02-28 / 2027-03-02)")
    parser.add_argument("--days", type=int, default=None, help="새 시즌 길이(일). 28 또는 30 (--end 와 둘 다 주면 일치 확인)")
    parser.add_argument("--lineup", default=None, help="(선택) 확정 슬롯 artwork_id 순서 — 쉼표 목록 또는 JSON 파일")
    parser.add_argument("--base", default=str(LIVE_JSON), help="기존 데이터셋 경로 (기본: 라이브 daily-art.json)")
    parser.add_argument("--out", default=None, help="후보 JSON 출력 경로 (저장소 밖만 허용)")
    parser.add_argument("--generated-at", default=None, help="후보 generated_at (ISO 8601, 기본: 지금 KST)")
    parser.add_argument("--dry-run", action="store_true", help="임시 사본에서 sign→verify→fixture→validate_project 확인")
    parser.add_argument("--key", default=None, help="Ed25519 개인키 경로 (드라이런 서명용 · 또는 DAILYART_SIGNING_KEY)")
    parser.add_argument("--keep-temp", action="store_true", help="드라이런 임시 폴더를 남깁니다")
    parser.add_argument("--selftest", action="store_true", help="합성 새 시즌(28·30일)으로 검사 함수 자기 검사만 실행")
    parser.add_argument("--json-report", default=None, help="드라이런/셀프테스트 결과 JSON 저장 경로")
    args = parser.parse_args(argv)

    base_path = pathlib.Path(args.base).expanduser()
    if not base_path.is_absolute():
        base_path = (pathlib.Path.cwd() / base_path).resolve()
    if not base_path.exists():
        print(f"기존 데이터셋이 없습니다: {base_path}", file=sys.stderr)
        return 2
    base_dataset = json.loads(base_path.read_text(encoding="utf-8"))

    if args.selftest:
        failures = run_selftest(base_dataset, repo=REPO)
        if args.json_report:
            pathlib.Path(args.json_report).write_text(json.dumps({"selftest_failures": failures}, ensure_ascii=False, indent=1), encoding="utf-8")
        if failures:
            print("자가 검사 실패:")
            for failure in failures:
                print(f"  - {failure}")
            return 1
        print("OK — build_season 자가 검사 통과 (28일·30일 기준선 후보 + 변이 10종)")
        return 0

    if args.season < 2:
        print("--season 은 2 이상이어야 합니다", file=sys.stderr)
        return 2
    if not args.draft:
        print("--draft <새 시즌 작품 JSON> 이 필요합니다 (자기 검사만 하려면 --selftest)", file=sys.stderr)
        return 2
    try:
        start_day, end_day, count = resolve_window(args.start or "", args.end, args.days)
    except WindowError as exc:
        print(f"기간 오류: {exc}", file=sys.stderr)
        return 2

    draft_path = pathlib.Path(args.draft).expanduser()
    if not draft_path.is_absolute():
        draft_path = (pathlib.Path.cwd() / draft_path).resolve()
    if not draft_path.exists():
        print(f"새 시즌 작업 사본이 없습니다: {draft_path}", file=sys.stderr)
        return 2
    try:
        draft = load_draft(draft_path)
    except (ValueError, json.JSONDecodeError) as exc:
        print(f"새 시즌 작업 사본을 읽지 못했습니다: {exc}", file=sys.stderr)
        return 2
    slot_ids = load_lineup(args.lineup)
    generated_at = args.generated_at or now_kst_iso()

    candidate = build_candidate(base_dataset, draft, generated_at)
    problems = validate_candidate(candidate, base_dataset, args.season, start_day, end_day, count, slot_ids)
    candidate_bytes = serialize_dataset(candidate)
    if problems:
        print("후보 검사 실패:")
        for problem in problems:
            print(f"  - {problem}")
        return 1

    _print_summary(candidate, candidate_bytes, args.season, len(base_dataset.get("artworks") or []))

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
        report = dry_run(candidate_bytes, key_path, end_day, repo=REPO, keep_temp=args.keep_temp)
        if args.json_report:
            pathlib.Path(args.json_report).write_text(json.dumps(report, ensure_ascii=False, indent=1), encoding="utf-8")
        print("드라이런 결과:")
        steps = report.get("steps", {})
        for name in ("sign", "verify"):
            if name in steps:
                output = (steps[name]["stdout"] or steps[name]["stderr"]).strip()
                print(f"  {name}: rc={steps[name]['returncode']} {output.splitlines()[-1] if output else ''}")
        validate_step = steps.get("validate")
        if validate_step:
            print(f"  validate: rc={validate_step['returncode']} ok={validate_step['ok']}")
            for line in validate_step["tail"].splitlines()[-4:]:
                print(f"    {line}")
        coverage = report.get("coverage_end") or {}
        if coverage.get("patched"):
            print(f"  임시 사본 DATA_COVERAGE_END: {coverage.get('original')} → {coverage.get('temporary')} (라이브 무변경)")
        print(f"  fixture == 서명: {report.get('fixture_matches_signature')} · 서명 후 데이터 바이트 불변: {report.get('candidate_bytes_unchanged_by_sign')}")
        print(f"  라이브 4파일 무변경: {report.get('live_files_unchanged')}")
        print(f"  validate 경고 {len(report.get('validate_warnings') or [])}건")
        if report.get("problems"):
            print("드라이런 실패:")
            for problem in report["problems"]:
                print(f"  - {problem}")
            return 1
        print("OK — 후보 드라이런 통과 (sign → verify → fixture → validate_project, 라이브 무변경)")
        return 0

    if not wrote_out:
        print("후보 검사만 통과했습니다. 후보를 쓰려면 --out <저장소 밖 경로>, 서명·검증까지 확인하려면 --dry-run.", file=sys.stderr)
        return 0
    return 0


if __name__ == "__main__":
    sys.exit(main())
