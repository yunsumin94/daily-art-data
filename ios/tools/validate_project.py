#!/usr/bin/env python3
"""ios 정적 검증 (Linux 에서 Swift 컴파일러 없이 할 수 있는 범위)

1. 모든 Swift 파일의 괄호 균형 (문자열·주석은 건너뛰는 간이 렉서)
2. import 위치·중복, 타깃 경계(공용 코드가 앱 전용 타입을 쓰지 않는지)
3. daily-art.json 파싱 + 스키마 1.0 필드·타입 확인, `schedule.day` 엄격 오름차순·하루씩 연속·`range` 일치,
   모든 작품 이미지 URL 의 호스트가
   `Shared/Models.swift` 의 `URLLinkPolicy.imageHosts` 안에 있는지(데이터 → 앱 드리프트 방지,
   `raw.githubusercontent.com`·`thumb.wikimedia.org`·Met 이미지 호스트(`images`·`images2`) 는 경로 접두어까지),
   `source.api_record` 의 URL 형식·artwork_id 숫자 ID 일치(실제 응답 200 은 보장하지 않음 — 네트워크 확인은 별도),
   CC BY 4.0 자료(시즌 2 공유마당 등)의 출처·변경 표시 필수 필드(시즌 1 30점은 CC BY 4.0 이 없어 그대로 통과)
4. project.yml YAML 유효성 + 타깃·App Group·딥링크 확인
5. 확정 카피·팔레트·딥링크·알림 상수가 코드에 실제로 있는지
6. @main 이 타깃당 하나인지
7. P2 서명: `daily-art.json.sig` 가 앱에 박힌 공개키로 실제 검증되는지, Swift 가
   `Curve25519` 서명·롤백 방어를 쓰는지, 저장소에 개인키가 없는지
8. 단위 테스트 타깃: `DailyMasterpieceTests` 파일 문법·서명 픽스처 동기화 (§8)

실행: 저장소 루트에서 python3 ios/tools/validate_project.py (또는 ios/ 안에서 python3 tools/validate_project.py)
"""

from __future__ import annotations

import base64
import binascii
import datetime
import hashlib
import json
import pathlib
import re
import sys
import urllib.parse

ROOT = pathlib.Path(__file__).resolve().parent.parent

APP_DIR = ROOT / "DailyMasterpieceApp"
WIDGET_DIR = ROOT / "DailyMasterpieceWidget"
SHARED_DIR = ROOT / "Shared"
TESTS_DIR = ROOT / "DailyMasterpieceTests"

errors: list[str] = []
warnings: list[str] = []

# 데이터 커버리지 '고정 기준일' (2026-12-31 제안 1 ⓐ — GPT 검토 반영)
#   실행 시각(datetime.date.today())으로 실패 여부를 정하는 가드(`range.end - 오늘 < 7일` 실패)는
#   쓰지 않습니다 — 시간이 지나면 CI·주말·휴일 빌드가 저절로 깨집니다.
#   대신 문서화된 데이터 마지막 날을 고정 기준일로 두고, 데이터 range.end 가 그 날과 같은지만 봅니다.
#   다음 시즌을 이어 붙일 때는 이 상수와 docs/CURATION_GUIDE.md §3.4 · docs/POLICIES_AND_SECURITY.md §3.5 ·
#   ios/README.md §6 의 만료일·갱신 절차를 함께 고칩니다.
DATA_COVERAGE_END = "2027-01-31"


# ---------------------------------------------------------------- Swift 렉서
def _scan_code(source: str, start: int, stop_on_close_paren: bool = False) -> tuple[str, int]:
    """코드 문맥을 스캔하며 주석·문자열을 공백으로 바꿉니다.

    문자열 보간(\\( ... ))은 다시 코드로 보고 재귀 스캔합니다.
    stop_on_close_paren=True 이면 짝이 맞는 ')' 직전에서 멈춥니다.
    """
    out: list[str] = []
    i = start
    n = len(source)
    depth = 0

    while i < n:
        ch = source[i]
        nxt = source[i + 1] if i + 1 < n else ""

        if ch == "/" and nxt == "/":
            while i < n and source[i] != "\n":
                out.append(" ")
                i += 1
            continue

        if ch == "/" and nxt == "*":
            level = 0
            while i < n:
                if source[i] == "/" and i + 1 < n and source[i + 1] == "*":
                    level += 1
                    out.extend("  ")
                    i += 2
                    continue
                if source[i] == "*" and i + 1 < n and source[i + 1] == "/":
                    level -= 1
                    out.extend("  ")
                    i += 2
                    if level == 0:
                        break
                    continue
                out.append("\n" if source[i] == "\n" else " ")
                i += 1
            continue

        if source.startswith('"""', i):
            out.extend("   ")
            i += 3
            while i < n:
                if source.startswith('"""', i):
                    out.extend("   ")
                    i += 3
                    break
                out.append("\n" if source[i] == "\n" else " ")
                i += 1
            continue

        if ch == '"':
            out.append(" ")
            i += 1
            while i < n:
                inner = source[i]
                if inner == "\\":
                    if i + 1 < n and source[i + 1] == "(":
                        out.extend("  ")
                        i += 2
                        fragment, i = _scan_code(source, i, stop_on_close_paren=True)
                        out.append(fragment)
                        if i < n and source[i] == ")":
                            out.append(" ")
                            i += 1
                        continue
                    out.extend("  ")
                    i += 2
                    continue
                if inner == '"':
                    out.append(" ")
                    i += 1
                    break
                out.append("\n" if inner == "\n" else " ")
                i += 1
            continue

        if stop_on_close_paren:
            if ch == "(":
                depth += 1
            elif ch == ")":
                if depth == 0:
                    return "".join(out), i
                depth -= 1

        out.append(ch)
        i += 1

    return "".join(out), i


def strip_strings_and_comments(source: str) -> str:
    code, _ = _scan_code(source, 0)
    return code


def swift_files() -> dict[str, list[pathlib.Path]]:
    return {
        "app": sorted(APP_DIR.rglob("*.swift")),
        "widget": sorted(WIDGET_DIR.rglob("*.swift")),
        "shared": sorted(SHARED_DIR.rglob("*.swift")),
    }


def check_balance(path: pathlib.Path) -> None:
    source = path.read_text(encoding="utf-8")
    code = strip_strings_and_comments(source)
    pairs = [("{", "}"), ("(", ")"), ("[", "]")]
    for opener, closer in pairs:
        opened = code.count(opener)
        closed = code.count(closer)
        if opened != closed:
            errors.append(f"{path.relative_to(ROOT)}: '{opener}{closer}' 불균형 ({opened} vs {closed})")

    depth = 0
    for line_no, line in enumerate(code.splitlines(), start=1):
        depth += line.count("{") - line.count("}")
        if depth < 0:
            errors.append(f"{path.relative_to(ROOT)}:{line_no}: 닫는 중괄호가 먼저 나옵니다")
            depth = 0
    if depth != 0:
        errors.append(f"{path.relative_to(ROOT)}: 파일 끝 중괄호 깊이 {depth}")

    if not source.endswith("\n"):
        warnings.append(f"{path.relative_to(ROOT)}: 파일 끝 개행 없음")


def check_imports(path: pathlib.Path) -> None:
    source = path.read_text(encoding="utf-8")
    lines = source.splitlines()
    imports: list[str] = []
    seen_declaration = False
    for line in lines:
        stripped = line.strip()
        if not stripped or stripped.startswith("//"):
            continue
        if stripped.startswith("import "):
            if seen_declaration:
                errors.append(f"{path.relative_to(ROOT)}: import 가 선언 뒤에 있습니다 ({stripped})")
            imports.append(stripped)
            continue
        seen_declaration = True
    if len(imports) != len(set(imports)):
        errors.append(f"{path.relative_to(ROOT)}: 중복 import")


def check_target_boundaries(files: dict[str, list[pathlib.Path]]) -> None:
    app_only_tokens = [
        "DailyArtModel",
        "AppRouter",
        "NotificationScheduler",
        "NotificationDelegate",
        "ContentView",
        "MuseumPage",
        "CardDeckReveal",
        "CardDrawSheet",
        "CardDrawEntry",
        "ArtworkLightbox",
        "ArtworkImageView",
        "InfoSheetView",
        "UNUserNotificationCenter",
        "import UserNotifications",
    ]
    for path in files["shared"] + files["widget"]:
        source = path.read_text(encoding="utf-8")
        for token in app_only_tokens:
            if token in source:
                errors.append(f"{path.relative_to(ROOT)}: 앱 전용 심볼 '{token}' 사용 (공용/위젯 타깃)")

    # 위젯 타깃에서 네트워크 fetch 를 직접 호출하면 안 됩니다.
    for path in files["widget"]:
        source = path.read_text(encoding="utf-8")
        if "RemoteFetcher.fetchAndCache" in source:
            errors.append(f"{path.relative_to(ROOT)}: 위젯이 원격 fetch 를 호출합니다 (네트워크 0회 원칙)")


def check_main(files: dict[str, list[pathlib.Path]]) -> None:
    for target, paths in files.items():
        hits = []
        for path in paths:
            source = path.read_text(encoding="utf-8")
            if re.search(r"^\s*@main\b", source, re.MULTILINE):
                hits.append(path.relative_to(ROOT))
        expected = {"app": 1, "widget": 1, "shared": 0}[target]
        if len(hits) != expected:
            errors.append(f"{target} 타깃의 @main 개수가 {len(hits)} (기대 {expected}) — {hits}")


# ---------------------------------------------------------------- 데이터
SWIFT_TOP_KEYS = {"schema_version", "generated_at", "timezone", "range", "artworks"}
MAX_ARTWORKS = 400
MAX_ARTWORK_ID_LENGTH = 80
SWIFT_ART_KEYS = {
    "schedule", "artwork_id", "genre", "title", "creator", "date_start", "date_end",
    "date_display", "media", "source", "image", "story", "extras",
}
SWIFT_EXTRA_KEYS = {
    "schema_version", "original_title", "excerpt_label", "medium_ko", "technique", "dimensions",
    "credit_line", "museum", "gallery", "location", "style", "accent_color",
    "background_color", "dominant_color", "focal_point", "genre_label", "translator",
    "text_excerpt", "text_note", "translation_excerpt", "source_edition", "verification",
}


def is_day_key(value: object) -> bool:
    """YYYY-MM-DD + 실제로 존재하는 날짜인지."""
    if not isinstance(value, str) or not re.fullmatch(r"\d{4}-\d{2}-\d{2}", value):
        return False
    import datetime

    try:
        datetime.date.fromisoformat(value)
    except ValueError:
        return False
    return True


def is_iso8601(value: object) -> bool:
    """`2026-12-07T09:40:00+09:00` 같은 ISO 8601 시각인지."""
    if not isinstance(value, str) or "T" not in value:
        return False
    import datetime

    text = value.strip().replace("Z", "+00:00")
    try:
        datetime.datetime.fromisoformat(text)
    except ValueError:
        return False
    return True


# ---------------------------------------------------------------- 출처 API 레코드
# 2026-12-24 — AIC(시카고 미술관) API 는 `/api/v1/artworks/{id}/{slug}` 처럼 슬러그를 붙이면 404 이고
# `/api/v1/artworks/{숫자 id}` 만 200 을 줍니다(12/7 추가 4점이 슬러그 때문에 전부 404 였음). Met 도
# `/objects/{숫자 id}` 만 받습니다. `source.api_record` 는 소장처의 정식 API 레코드 주소여야 합니다.
#
# 여기서 보는 것은 **주소 형식과 artwork_id 의 숫자 ID 일치**뿐입니다. 형식이 맞아도 실제 응답이 200 인지는
# 보장하지 않으므로(네트워크 200 확인과는 구분), 새 작품을 넣을 때는 GET 으로 한 번 더 확인해 결과를
# `source.verification` 에 남깁니다.
AIC_API_RECORD_PREFIX = "https://api.artic.edu/api/v1/artworks/"
MET_API_RECORD_PREFIX = "https://collectionapi.metmuseum.org/public/collection/v1/objects/"
NUMERIC_ID = re.compile(r"^[0-9]+$")


def api_record_error(artwork_id: str, api_record: object) -> str | None:
    """`source.api_record` 의 URL 형식과 `artwork_id` 숫자 ID 일치를 봅니다 (네트워크 200 확인 아님)."""
    if not isinstance(api_record, str) or not api_record.strip():
        return "가 비어 있거나 문자열이 아닙니다"
    parsed = urllib.parse.urlsplit(api_record)
    if parsed.scheme != "https" or not parsed.netloc or parsed.query or parsed.fragment:
        return f"가 https URL 형식이 아닙니다: {api_record!r}"

    if artwork_id.startswith("aic-"):
        numeric = artwork_id[len("aic-"):]
        if not NUMERIC_ID.fullmatch(numeric):
            return f"를 검사하려면 artwork_id `{artwork_id}` 의 AIC ID 가 숫자여야 합니다"
        expected = f"{AIC_API_RECORD_PREFIX}{numeric}"
        if api_record != expected:
            return (
                f"가 AIC 정식 API 주소 `{expected}` 와 다릅니다 "
                f"(`/api/v1/artworks/{{숫자 id}}/{{슬러그}}` 처럼 슬러그를 붙이면 404): {api_record!r}"
            )
    elif artwork_id.startswith("met-"):
        numeric = artwork_id[len("met-"):]
        if not NUMERIC_ID.fullmatch(numeric):
            return f"를 검사하려면 artwork_id `{artwork_id}` 의 Met ID 가 숫자여야 합니다"
        expected = f"{MET_API_RECORD_PREFIX}{numeric}"
        if api_record != expected:
            return f"가 Met 정식 API 주소 `{expected}` 와 다릅니다: {api_record!r}"
    return None


# ---------------------------------------------------------------- 날짜 순서·연속성·range
# 2026-12-25 — 데이터셋의 전제는 "하루 1점·날짜 구멍 없음·day 오름차순" 입니다(CURATION_GUIDE §1.5·§3.2).
# 앱의 `ArtworkStore.resolveEntry`(lastIndex 루프)와 위젯 `NO.`(index + 1), 마지막 날 푸터가 모두 배열
# 순서를 그대로 쓰므로 역순·빈 날·range 불일치는 화면을 조용히 어긋나게 합니다. GPT 합의(12/25 ⓑ)대로
# 두 검증기(이 파일 `check_dataset` · `RemoteFetcher.swift` `DatasetValidator.validate`)가 같은 세 가지를
# 오류로 거부합니다. Swift 는 자동 정렬 사본을 만들어 고치지 않고 받은 데이터를 거부하며, 그때 앱은
# 마지막 정상 캐시 데이터를 유지합니다.
def day_sequence_problems(ordered_days: list[tuple[int, str]]) -> list[str]:
    """입력 순서대로 나열한 (index, day) 가 엄격 오름차순이고 하루씩 이어지는지 봅니다.

    같은 날짜(중복)는 `check_dataset` 의 중복 검사가 따로 보고하므로 여기서는 건너뜁니다.
    날짜 형식이 틀린 항목은 호출 쪽에서 걸러 전달하지 않습니다.
    """
    problems: list[str] = []
    for (prev_index, prev_day), (index, day) in zip(ordered_days, ordered_days[1:]):
        prev_date = datetime.date.fromisoformat(prev_day)
        date = datetime.date.fromisoformat(day)
        if date < prev_date:
            problems.append(
                f"artworks[{index}] schedule.day {day} 가 앞 항목 artworks[{prev_index}] {prev_day} 보다 앞입니다 "
                "(day 는 입력 순서대로 엄격 오름차순이어야 합니다)"
            )
            continue
        if date == prev_date:
            continue  # 중복 오류는 check_dataset 의 days 집합 검사가 보고합니다.
        gap = (date - prev_date).days - 1
        if gap > 0:
            problems.append(
                f"artworks[{index}] schedule.day {day} 와 앞 항목 {prev_day} 사이에 빈 날 {gap}일이 있습니다 "
                "(하루 1점·날짜 구멍 없음 — 하루씩 이어져야 합니다)"
            )
    return problems


# ---------------------------------------------------------------- CC BY 4.0 표시 요건
# 2026-12-26 — 시즌 2 한국 작품(김홍도 「씨름」 등 공유마당 CC BY 4.0)을 대비합니다. GPT 합의(12/26)대로
# CC BY 4.0 은 출처 표시와 함께 "변경 시 표시"가 조건이고, 긴 변 1,600px 리사이즈도 변경으로 적습니다.
# 앱은 작품 상세 `출처 · 라이선스`(ContentView.sources — story.references 링크 + provider · license +
# image.credit)와 명판(PlacardView — 작품명·작가)에만 데이터를 그대로 보여 주므로, 그 자리에 닿는 필드가
# 비면 검증 오류로 처리합니다. 라이선스 문자열에 `CC BY 4.0` 이 없는 작품(시즌 1 30점 전부)은 빈 목록.
CCBY_LICENSE_PATTERN = re.compile(r"CC[\s-]*BY\s*4\.0", re.I)
CCBY_LICENSE_URL = "creativecommons.org/licenses/by/4.0"
CCBY_CHANGE_MARKERS = ("축소", "리사이즈", "잘라", "자르기", "크롭", "색 보정", "색보정", "변경")


def ccby_attribution_problems(item: dict) -> list[str]:
    """CC BY 4.0 자료에만 적용 — 출처 표시 + 변경 표시 요건. 다른 라이선스는 빈 목록."""
    source = item.get("source") or {}
    image = item.get("image") or {}
    license_text = " ".join(str(source.get(key) or "") for key in ("license", "image_license"))
    if not CCBY_LICENSE_PATTERN.search(license_text):
        return []

    problems: list[str] = []
    if not str(source.get("provider") or "").strip():
        problems.append("CC BY 4.0 자료인데 source.provider(제공처)가 없습니다")
    object_url = str(source.get("object_url") or "")
    if not object_url.startswith("https://"):
        problems.append("CC BY 4.0 자료인데 source.object_url(원본 페이지 링크)이 https 주소가 아닙니다")
    rights_urls = " ".join(str(source.get(key) or "") for key in ("image_rights_url", "rights_url"))
    if CCBY_LICENSE_URL not in rights_urls:
        problems.append("CC BY 4.0 자료인데 source.image_rights_url 에 CC BY 4.0 라이선스 링크가 없습니다")
    credit = str(image.get("credit") or "")
    if "CC BY 4.0" not in credit:
        problems.append("CC BY 4.0 자료인데 image.credit 에 'CC BY 4.0' 표기가 없습니다")
    if not any(marker in credit for marker in CCBY_CHANGE_MARKERS):
        problems.append("CC BY 4.0 자료인데 image.credit 에 변경 표시(예: 긴 변 1,600px로 축소)가 없습니다")
    references = (item.get("story") or {}).get("references") or []
    reference_urls = [str(reference.get("url") or "") for reference in references]
    if not any(CCBY_LICENSE_URL in url for url in reference_urls):
        problems.append("CC BY 4.0 자료인데 story.references 에 라이선스 링크(creativecommons.org/licenses/by/4.0)가 없습니다")
    if not any(url.rstrip("/") == object_url.rstrip("/") for url in reference_urls):
        problems.append("CC BY 4.0 자료인데 story.references 에 원본 페이지(object_url) 링크가 없습니다")
    return problems


def check_dataset() -> None:
    path = SHARED_DIR / "daily-art.json"
    if not path.exists():
        errors.append("Shared/daily-art.json 이 없습니다")
        return
    try:
        dataset = json.loads(path.read_text(encoding="utf-8"))
    except json.JSONDecodeError as exc:
        errors.append(f"daily-art.json 파싱 실패: {exc}")
        return

    if dataset.get("schema_version") != "1.0":
        errors.append("daily-art.json schema_version != 1.0")
    missing = SWIFT_TOP_KEYS - set(dataset)
    if missing:
        errors.append(f"daily-art.json 최상위 키 누락: {sorted(missing)}")

    if not is_iso8601(dataset.get("generated_at") or ""):
        errors.append(f"daily-art.json generated_at 이 ISO 8601 이 아닙니다: {dataset.get('generated_at')!r}")
    data_range = dataset.get("range") or {}
    if not (is_day_key(data_range.get("start")) and is_day_key(data_range.get("end"))
            and data_range["start"] <= data_range["end"]):
        errors.append(f"daily-art.json range.start/end 가 올바르지 않습니다: {data_range!r}")

    artworks = dataset.get("artworks") or []
    if len(artworks) != 30:
        warnings.append(
            f"작품 수 {len(artworks)} — 참고: 시즌 1 단독은 30점입니다 "
            "(시즌 2 이어 붙이기로 늘어난 것이라면 정상 · 검증 오류 아님)"
        )
    if not 1 <= len(artworks) <= MAX_ARTWORKS:
        errors.append(f"작품 수 {len(artworks)} 가 상한(1~{MAX_ARTWORKS})을 벗어났습니다")

    days = set()
    ordered_days: list[tuple[int, str]] = []
    artwork_ids = set()
    for index, item in enumerate(artworks):
        missing = SWIFT_ART_KEYS - set(item)
        if missing:
            errors.append(f"artworks[{index}] 키 누락: {sorted(missing)}")
        day = (item.get("schedule") or {}).get("day", "")
        if not re.fullmatch(r"\d{4}-\d{2}-\d{2}", day):
            errors.append(f"artworks[{index}] schedule.day 형식 오류: {day!r}")
        elif not is_day_key(day):
            errors.append(f"artworks[{index}] schedule.day 가 존재하지 않는 날짜입니다: {day!r}")
        else:
            ordered_days.append((index, day))
        if day in days:
            errors.append(f"schedule.day 중복: {day}")
        days.add(day)
        if item.get("genre") not in {"painting", "photo", "sculpture", "literature"}:
            errors.append(f"artworks[{index}] genre 값 오류: {item.get('genre')!r}")
        if not isinstance(item.get("date_start"), int) or not isinstance(item.get("date_end"), int):
            errors.append(f"artworks[{index}] date_start/date_end 가 정수가 아닙니다")

        artwork_id = item.get("artwork_id") or ""
        if not artwork_id.strip() or len(artwork_id) > MAX_ARTWORK_ID_LENGTH:
            errors.append(f"artworks[{index}] artwork_id 길이 오류")
        elif artwork_id in artwork_ids:
            errors.append(f"artworks[{index}] artwork_id 중복: {artwork_id}")
        artwork_ids.add(artwork_id)

        source = item.get("source") or {}
        api_record = source.get("api_record")
        if api_record is not None:
            problem = api_record_error(artwork_id, api_record)
            if problem:
                errors.append(f"artworks[{index}] source.api_record {problem}")
        elif artwork_id.startswith(("aic-", "met-")):
            errors.append(f"artworks[{index}] source.api_record 가 없습니다 (소장처 API 레코드 주소 필요)")

        for key, limit in (
            ("title", 200), ("creator", 200), ("date_display", 200), ("media", 200),
        ):
            value = item.get(key)
            if not isinstance(value, str) or len(value) > limit or (key == "title" and not value.strip()):
                errors.append(f"artworks[{index}] {key} 길이/형식 오류")

        story = item.get("story") or {}
        if len(story.get("body", "")) < 20:
            errors.append(f"artworks[{index}] story.body 가 너무 짧습니다")
        for key, limit in (("body", 10000), ("headline", 400), ("facts", 4000), ("teaser_hint", 400)):
            value = story.get(key)
            if value is not None and (not isinstance(value, str) or len(value) > limit):
                errors.append(f"artworks[{index}] story.{key} 길이 오류 (상한 {limit})")

        references = story.get("references") or []
        if len(references) > 12:
            errors.append(f"artworks[{index}] references {len(references)}개 (상한 12)")
        for ref_index, reference in enumerate(references):
            label = reference.get("label") or ""
            url = reference.get("url") or ""
            if not label.strip() or len(label) > 120:
                errors.append(f"artworks[{index}] references[{ref_index}].label 길이 오류")
            if len(url) > 2048:
                errors.append(f"artworks[{index}] references[{ref_index}].url 길이 오류")
            if url and not url.startswith("https://"):
                errors.append(f"artworks[{index}] references[{ref_index}].url 이 https 가 아닙니다: {url!r}")

        image = item.get("image")
        if image is not None and not (image.get("full") or image.get("thumbnail")):
            errors.append(f"artworks[{index}] image 에 full/thumbnail 이 없습니다")
        if image:
            for key in ("full", "thumbnail", "fallback"):
                value = image.get(key)
                if value is not None and len(value) > 2048:
                    errors.append(f"artworks[{index}] image.{key} URL 길이 오류")
                if value and not value.startswith("https://"):
                    errors.append(f"artworks[{index}] image.{key} 가 https 가 아닙니다: {value!r}")
        for problem in ccby_attribution_problems(item):
            errors.append(f"artworks[{index}] {problem}")
        extras = item.get("extras") or {}
        unknown = set(extras) - SWIFT_EXTRA_KEYS
        if unknown:
            warnings.append(f"artworks[{index}] extras 미지원 키(무시됨): {sorted(unknown)}")
        if extras.get("focal_point") is not None and not isinstance(extras["focal_point"], list):
            errors.append(f"artworks[{index}] extras.focal_point 타입 오류")

        colors = [
            (image or {}).get("dominant_color"),
            extras.get("accent_color"),
            extras.get("dominant_color"),
            extras.get("background_color"),
        ]
        for color in colors:
            if color and not re.fullmatch(r"#[0-9A-Fa-f]{6}", color):
                errors.append(f"artworks[{index}] 색상 표기 오류: {color!r}")
        for label, focal in (("image.focal_point", (image or {}).get("focal_point")), ("extras.focal_point", extras.get("focal_point"))):
            if focal is None:
                continue
            if (not isinstance(focal, list) or len(focal) != 2
                    or not all(isinstance(v, (int, float)) and 0 <= v <= 1 for v in focal)):
                errors.append(f"artworks[{index}] {label} 값 오류")

    # 하루 1점·날짜 구멍 없음·day 엄격 오름차순·range 정확 일치 (2026-12-25, GPT 합의 ⓑ)
    errors.extend(day_sequence_problems(ordered_days))
    if ordered_days and ordered_days[0][0] == 0 and data_range.get("start") != ordered_days[0][1]:
        errors.append(
            f"daily-art.json range.start {data_range.get('start')!r} 가 "
            f"첫 작품 schedule.day {ordered_days[0][1]!r} 와 다릅니다"
        )
    if ordered_days and ordered_days[-1][0] == len(artworks) - 1 and data_range.get("end") != ordered_days[-1][1]:
        errors.append(
            f"daily-art.json range.end {data_range.get('end')!r} 가 "
            f"마지막 작품 schedule.day {ordered_days[-1][1]!r} 와 다릅니다"
        )

    # 고정 기준일 검증 — 현재 날짜와 무관하게, 문서화된 데이터 만료일과 range.end 가 같은지 봅니다.
    if data_range.get("end") != DATA_COVERAGE_END:
        errors.append(
            f"daily-art.json range.end {data_range.get('end')!r} 가 문서화된 데이터 만료일 "
            f"{DATA_COVERAGE_END!r} 와 다릅니다 — 시즌을 이어 붙였으면 validate_project.py 의 "
            "DATA_COVERAGE_END 와 CURATION_GUIDE.md §3.4 · POLICIES_AND_SECURITY.md §3.5 · README.md §6 의 "
            "만료일·갱신 절차를 함께 고치세요"
        )

    if not dataset.get("range", {}).get("start") or not dataset.get("range", {}).get("end"):
        errors.append("daily-art.json range.start/end 가 비었습니다")

    # 루트 배포본과 앱 번들 사본이 같은지 (원격 = 번들 드리프트 방지)
    deployed = ROOT.parent / "daily-art.json"
    if deployed.exists() and deployed.read_bytes() != path.read_bytes():
        errors.append("루트 daily-art.json 과 ios/Shared/daily-art.json 이 다릅니다")


# ---------------------------------------------------------------- 시즌 1·2 무변경 가드 (2026-12-29 시즌 1 · 2027-01-01 시즌 2 확장)
# 12/30 시즌 2 이어붙이기(60점)를 하기 전에 「기존 시즌 1 30점은 한 글자도 바꾸지 않는다」를 자동으로 확인합니다.
# GPT 검토 합의(2026-12-29): 정규화 직렬화 규칙(UTF-8 · sort_keys=True · separators=(',', ':') · ensure_ascii=False)을
# `season1_guard.py` 에 명시 고정하고, ① 시즌 1 30점 전체 정규화 SHA-256 앵커
# (`bb0eea24790006bbf1fecb5a2ccb02ffd132271f16f992e657ccdb9e61d4d735`) ② 레코드별 정규화 해시 30개 +
# 핵심 필드 비교 ③ range.start·NO.1~30 날짜 연속성 ④ 변이 자기 검사(제목 1글자 변형 등)를 봅니다.
# 시즌 1 단독(30점)과 시즌 2 이어붙이기(60점) 모두에서 artworks[:30] 접두를 검사합니다.
# 2027-01-01 제안 1 ⓐ — 같은 가드를 시즌 2 30점(`artworks[30:60]`, 2027-01-02 ~ 2027-01-31, NO.31~60,
# 정규화 SHA-256 앵커 dd6a44265b08dffb51a55076938683749f5413efa98ed9c62cf3e38b14fd4f61)까지 확장했습니다.
# 시즌 2 가 30점 초과 60점 미만으로 끊긴 데이터도 실패합니다. 뒤에 시즌 3 를 이어 붙여도 이 구간만 봅니다.
def check_season1_preserved() -> None:
    dataset_path = SHARED_DIR / "daily-art.json"
    if not dataset_path.exists():
        return  # check_dataset 이 이미 오류를 냈습니다.
    try:
        dataset = json.loads(dataset_path.read_text(encoding="utf-8"))
    except json.JSONDecodeError:
        return  # check_dataset 이 이미 오류를 냈습니다.
    try:
        import season1_guard
    except ImportError as exc:  # pragma: no cover - 파일이 사라진 경우
        errors.append(f"season1_guard.py 를 불러오지 못했습니다: {exc}")
        return
    for problem in season1_guard.check_all_seasons_preserved(dataset):
        errors.append(f"보존 가드 — {problem}")
    for failure in season1_guard.mutation_selftest(dataset):
        errors.append(f"보존 가드 {failure}")


# ---------------------------------------------------------------- 이미지 호스트
IMAGE_HOSTS_BLOCK = re.compile(
    r"static\s+let\s+imageHosts\s*:\s*Set<String>\s*=\s*\[(?P<body>.*?)\]",
    re.S,
)
IMAGE_LINK_KEYS = ("full", "thumbnail", "fallback")
RAW_IMAGE_HOST = "raw.githubusercontent.com"
RAW_IMAGE_PATH_PREFIX = "/yunsumin94/daily-art-data/"
THUMB_IMAGE_HOST = "thumb.wikimedia.org"
THUMB_IMAGE_PATH_PREFIX = "/wikipedia/commons/thumb/"
# 2026-12-23 — Met 이미지는 `images.metmuseum.org` → 302 → `images2.metmuseum.org/CRDImages/…`.
# 두 호스트 모두 `/CRDImages/` 경로 아래만 받습니다.
MET_IMAGE_HOSTS = ("images.metmuseum.org", "images2.metmuseum.org")
MET_IMAGE_PATH_PREFIX = "/CRDImages/"
# GitHub 의 브랜치(`/main/`)는 나중에 내용이 바뀔 수 있어 이미 서명된 과거 데이터셋의 그림도
# 함께 바뀝니다. `raw.githubusercontent.com` 이미지 URL 은 40자리 커밋 SHA 로 고정합니다.
RAW_IMAGE_PINNED_PATH = re.compile(r"^/yunsumin94/daily-art-data/[0-9a-fA-F]{40}/.+")


def raw_image_path_error(path: str) -> str | None:
    """`raw.githubusercontent.com` 이미지 경로가 저장소·커밋 SHA 규칙에 맞는지 봅니다."""
    if not path.startswith(RAW_IMAGE_PATH_PREFIX):
        return f"경로가 `{RAW_IMAGE_PATH_PREFIX}` 로 시작하지 않습니다"
    if not RAW_IMAGE_PINNED_PATH.fullmatch(path):
        return (
            "브랜치 경로 대신 40자리 커밋 SHA 로 고정해야 합니다 "
            f"(`{RAW_IMAGE_PATH_PREFIX}<40자리 커밋 SHA>/…`)"
        )
    return None


def swift_image_hosts() -> set[str]:
    """`Shared/Models.swift` 의 `URLLinkPolicy.imageHosts` 를 그대로 읽습니다.

    목록을 파이썬에 다시 적으면 두 곳이 어긋나므로, 허용목록의 유일한 기준은 Swift 소스입니다.
    """
    path = SHARED_DIR / "Models.swift"
    if not path.exists():
        errors.append("Shared/Models.swift 가 없습니다")
        return set()
    source = path.read_text(encoding="utf-8")
    block = IMAGE_HOSTS_BLOCK.search(source)
    if block is None:
        errors.append("Models.swift 에서 URLLinkPolicy.imageHosts 목록을 찾지 못했습니다")
        return set()
    body = re.sub(r"//[^\n]*", "", block.group("body"))
    return set(re.findall(r'"([^"\n]*)"', body))


def check_image_hosts() -> None:
    """데이터셋의 모든 작품 이미지 호스트가 앱 허용목록 안에 있는지.

    앱은 `URLLinkPolicy.safeImageURL` 을 통과하지 못한 이미지를 조용히 버리고 '이미지를
    불러오지 못했어요'를 띄웁니다. 데이터만 먼저 넣으면 그 작품이 빈 액자로 나오므로
    데이터 검증 단계에서 막습니다. (수집 경계 = 허용목록, 검증 = 스킴만 확인하던 구멍)

    `raw.githubusercontent.com` 은 GitHub 전체 저장소를 내주는 호스트라 호스트 일치만으로는
    충분하지 않습니다. 이 저장소(`/yunsumin94/daily-art-data/`) 경로이면서 40자리 커밋 SHA 로
    고정된 경로만 허용합니다(브랜치 경로는 나중에 내용이 바뀔 수 있음).
    """
    hosts = swift_image_hosts()
    if not hosts:
        return

    for host in sorted(hosts):
        if not host or not re.fullmatch(r"[a-z0-9]([a-z0-9.-]*[a-z0-9])?", host):
            errors.append(
                f"URLLinkPolicy.imageHosts 항목이 호스트 형식이 아닙니다: {host!r} "
                "(스킴·포트·대문자·경로를 넣지 않고 호스트만 적습니다)"
            )

    paths = [ROOT.parent / "daily-art.json", SHARED_DIR / "daily-art.json"]
    checked_urls = 0
    for path in paths:
        if not path.exists():
            errors.append(f"{path.relative_to(ROOT.parent)} 가 없습니다")
            continue
        try:
            dataset = json.loads(path.read_text(encoding="utf-8"))
        except json.JSONDecodeError as exc:
            # 문법 오류는 check_dataset 이 자세히 보고합니다.
            warnings.append(f"{path.relative_to(ROOT.parent)} 이미지 호스트 검사를 건너뜁니다: {exc}")
            continue
        label = path.relative_to(ROOT.parent)
        for index, item in enumerate(dataset.get("artworks") or []):
            image = item.get("image")
            if not isinstance(image, dict):
                continue
            day = (item.get("schedule") or {}).get("day", f"artworks[{index}]")
            for key in IMAGE_LINK_KEYS:
                raw = image.get(key)
                if not isinstance(raw, str) or not raw:
                    continue
                parts = urllib.parse.urlsplit(raw)
                host = parts.hostname or ""
                checked_urls += 1
                if not host:
                    errors.append(f"{label} {day} image.{key} 에서 호스트를 읽지 못했습니다: {raw!r}")
                elif host not in hosts:
                    errors.append(
                        f"{label} {day} image.{key} 호스트 `{host}` 가 URLLinkPolicy.imageHosts 에 없습니다"
                        " (이대로 배포하면 그 작품 이미지가 표시되지 않습니다)"
                    )
                elif host == RAW_IMAGE_HOST:
                    violation = raw_image_path_error(parts.path)
                    if violation:
                        errors.append(
                            f"{label} {day} image.{key} {RAW_IMAGE_HOST} {violation}: {raw!r}"
                        )
                elif host == THUMB_IMAGE_HOST and not parts.path.startswith(THUMB_IMAGE_PATH_PREFIX):
                    errors.append(
                        f"{label} {day} image.{key} {THUMB_IMAGE_HOST} 는 "
                        f"`{THUMB_IMAGE_PATH_PREFIX}` 경로만 허용합니다: {raw!r}"
                    )
                elif host in MET_IMAGE_HOSTS and not parts.path.startswith(MET_IMAGE_PATH_PREFIX):
                    errors.append(
                        f"{label} {day} image.{key} {host} 는 "
                        f"`{MET_IMAGE_PATH_PREFIX}` 경로만 허용합니다: {raw!r}"
                    )

    if checked_urls == 0:
        warnings.append("데이터셋에 검사한 이미지 URL 이 없습니다 (이미지 호스트 가드가 비어 있음)")


def check_image_redirect_guard() -> None:
    """12/22·12/23 데일리 디벨롭 — 이미지 리다이렉트 홉 가드 + Wikimedia·Met 리다이렉트 호스트.

    시작 주소만 허용목록으로 검사하면 리다이렉트 한 번으로 허용목록 밖 호스트에 닿을 수
    있습니다. 앱은 `ArtworkImageLoader` 의 `URLSession` 에 `URLSessionTaskDelegate` 를 붙여
    `willPerformHTTPRedirection` 홉마다 `URLLinkPolicy.safeImageURL` 로 다음 주소를 다시
    검사하고, 허용 밖이면 `completionHandler(nil)` 로 차단합니다.

    · `Models.swift` — `thumb.wikimedia.org` 는 Commons 축소판 경로(`/wikipedia/commons/thumb/`)만
    · `Models.swift` — Met 이미지 호스트 `images`·`images2` 는 `/CRDImages/` 경로만(2026-12-23)
    · `ArtworkImageView.swift` — 세션 delegate 배선 + 홉 검사
    """
    models = (SHARED_DIR / "Models.swift").read_text(encoding="utf-8")
    for label, needle in {
        "Wikimedia 축소판 호스트": f'"{THUMB_IMAGE_HOST}"',
        "Wikimedia 축소판 경로 접두어": f'thumbImagePathPrefix = "{THUMB_IMAGE_PATH_PREFIX}"',
        "축소판 경로 가드": "hasPrefix(thumbImagePathPrefix)",
        "Met 이미지 CDN 호스트": '"images2.metmuseum.org"',
        "Met 이미지 경로 접두어": f'metImagePathPrefix = "{MET_IMAGE_PATH_PREFIX}"',
        "Met 경로 가드": "hasPrefix(metImagePathPrefix)",
    }.items():
        if needle not in models:
            errors.append(f"URLLinkPolicy 이미지 리다이렉트 가드 누락 — {label}")

    view = (APP_DIR / "ArtworkImageView.swift").read_text(encoding="utf-8")
    for label, needle in {
        "리다이렉트 정책": "enum ImageRedirectPolicy",
        "리다이렉트 delegate": "URLSessionTaskDelegate",
        "리다이렉트 홉 콜백": "willPerformHTTPRedirection",
        "홉 주소 재검사": "URLLinkPolicy.safeImageURL",
        "허용 밖 차단": "completionHandler(nil)",
        "세션 delegate 배선": "URLSession(configuration: configuration, delegate:",
    }.items():
        if needle not in view:
            errors.append(f"이미지 리다이렉트 홉 가드 누락 — {label}")


def check_image_recovery_and_literature_copy() -> None:
    """12/20·12/21 데일리 디벨롭 — 이미지 실패 복구(12/20 제안 1)와 문학 발췌·도착 문구(12/21 제안 1·2).

    · `ArtworkImageView.swift` — `다시 시도` 버튼(`ImageFailureView(onRetry:)`) → 재시도 카운터를
      `.task(id:)` 키에 합쳐 다시 불러옴, 실패 이유 두 갈래(오프라인 / 그 외), 로딩 호흡의
      동작 줄이기(`accessibilityReduceMotion`), 라이트박스 이미지 라벨
    · `CardDrawView.swift` — `CardDeckReveal` 드래그 복귀의 동작 줄이기 분기
    · `Models.swift` — 문학 도착 문구는 `오늘의 글 한 편이 도착했어요.` 로 통일, 문학 본문 제목은
      `extras.excerpt_label`(예: `동백꽃 발췌`) → `원문 · 원제` → 중립 `본문` 순(`excerptHeading`)
    · `daily-art.json` — 「동백꽃」은 괄호 복원 + 끝 중략(…) + `text_note` 발췌 명시
    """
    image_view = (APP_DIR / "ArtworkImageView.swift").read_text(encoding="utf-8")
    for label, needle in {
        "실패 이유 두 갈래": "enum ImageLoadFailureReason",
        "실패 문구": "enum ImageFailureCopy",
        "다시 시도 버튼 라벨": 'static let retryButton = "다시 시도"',
        "실패 화면 재시도 콜백": "var onRetry: (() -> Void)?",
        "재시도 키": "static func loadTaskKey(image: ArtworkImage, retryCount: Int)",
        "재시도 카운터": "@State private var retryCount = 0",
        "호흡 동작 줄이기": "accessibilityReduceMotion",
        "실패 이유 합산": "static func combined(",
        "라이트박스 이미지 라벨": ".accessibilityLabel(item.title)",
    }.items():
        if needle not in image_view:
            errors.append(f"이미지 실패 복구 누락 — {label}")

    card_view = (APP_DIR / "CardDrawView.swift").read_text(encoding="utf-8")
    if "} else if reduceMotion {" not in card_view:
        errors.append("CardDeckReveal 드래그 복귀에 동작 줄이기 분기가 없습니다")

    models = (SHARED_DIR / "Models.swift").read_text(encoding="utf-8")
    for label, needle in {
        "문학 도착 문구": r'case .literature: return "오늘의 글 한 편이\n도착했어요."',
        "발췌 라벨 필드": 'case excerptLabel = "excerpt_label"',
        "본문 제목 함수": "var excerptHeading: String",
        "중립 기본 본문": 'return "본문"',
    }.items():
        if needle not in models:
            errors.append(f"문학 문구·발췌 표기 누락 — {label}")

    content = (APP_DIR / "ContentView.swift").read_text(encoding="utf-8")
    if "entry.excerptHeading" not in content:
        errors.append("문학 지면이 excerptHeading(발췌 라벨)을 쓰지 않습니다")

    share = (SHARED_DIR / "ArtworkShareText.swift").read_text(encoding="utf-8")
    if "entry.excerptHeading" not in share:
        errors.append("공유문이 excerptHeading(발췌 라벨)을 쓰지 않습니다")

    # 12/21 제안 1·2 이전 문구가 코드에 남아 있지 않은지 (문서·CHANGELOG 는 제외)
    code = all_code()
    for banned, label in (
        ('"시 전문"', "문학 기본 제목 '시 전문'"),
        ("오늘의 시 한 편이", "문학 도착 문구 '시 한 편'"),
    ):
        if banned in code:
            errors.append(f"옛 문구가 코드에 남아 있습니다 — {label}: {banned}")

    dataset_path = SHARED_DIR / "daily-art.json"
    if dataset_path.exists():
        try:
            dataset = json.loads(dataset_path.read_text(encoding="utf-8"))
        except json.JSONDecodeError:
            dataset = None
        entries = [
            a for a in (dataset or {}).get("artworks", [])
            if a.get("artwork_id") == "wikisource-dongbaekkkot"
        ]
        if len(entries) != 1:
            errors.append("daily-art.json 에 wikisource-dongbaekkkot 항목이 하나가 아닙니다")
        else:
            extras = entries[0].get("extras") or {}
            excerpt = extras.get("text_excerpt") or ""
            if "(은 대강이가 크고 똑 오소리같이 실팍하게 생긴 놈)" not in excerpt:
                errors.append("「동백꽃」 text_excerpt 에서 누락된 괄호가 복원되지 않았습니다")
            if not excerpt.endswith("…"):
                errors.append("「동백꽃」 text_excerpt 끝에 중략 표시(…)가 없습니다")
            if "발췌" not in (extras.get("text_note") or ""):
                errors.append("「동백꽃」 text_note 에 발췌임을 명시하지 않았습니다")
            if extras.get("excerpt_label") != "동백꽃 발췌":
                errors.append(
                    f"「동백꽃」 extras.excerpt_label 이 '동백꽃 발췌' 가 아닙니다: {extras.get('excerpt_label')!r}"
                )
            if extras.get("original_title") != "동백꽃":
                errors.append(
                    f"「동백꽃」 원제는 그대로 '동백꽃' 이어야 합니다(카탈로그 원제 행): {extras.get('original_title')!r}"
                )


# ---------------------------------------------------------------- project.yml
def check_project_yml() -> None:
    path = ROOT / "project.yml"
    if not path.exists():
        errors.append("project.yml 이 없습니다")
        return
    try:
        import yaml
    except ImportError:
        warnings.append("PyYAML 이 없어 project.yml 검사를 건너뜁니다")
        return
    try:
        data = yaml.safe_load(path.read_text(encoding="utf-8"))
    except yaml.YAMLError as exc:
        errors.append(f"project.yml YAML 오류: {exc}")
        return

    if data.get("name") != "DailyMasterpiece":
        errors.append("project.yml name != DailyMasterpiece")
    if data.get("options", {}).get("deploymentTarget", {}).get("iOS") != "17.0":
        errors.append("project.yml iOS 배포 타깃이 17.0 이 아닙니다")

    targets = data.get("targets") or {}
    for name, kind in [("DailyMasterpiece", "application"), ("DailyMasterpieceWidget", "app-extension")]:
        target = targets.get(name)
        if not target:
            errors.append(f"project.yml 에 {name} 타깃이 없습니다")
            continue
        if target.get("type") != kind:
            errors.append(f"project.yml {name} type != {kind}")
        entitlements = (target.get("entitlements") or {}).get("properties", {})
        groups = entitlements.get("com.apple.security.application-groups") or []
        if "group.com.dailyart.masterpiece" not in groups:
            errors.append(f"project.yml {name} 에 App Group 이 없습니다")
        sources = [entry.get("path") for entry in target.get("sources", [])]
        for required in (["DailyMasterpieceApp", "Shared"] if name == "DailyMasterpiece" else ["DailyMasterpieceWidget", "Shared"]):
            if required not in sources:
                errors.append(f"project.yml {name} sources 에 {required} 가 없습니다")

    app_deps = [dep.get("target") for dep in targets.get("DailyMasterpiece", {}).get("dependencies", [])]
    if "DailyMasterpieceWidget" not in app_deps:
        errors.append("앱 타깃이 위젯 확장을 의존하지 않습니다 (임베드 안 됨)")

    app_plist = (targets.get("DailyMasterpiece", {}).get("info") or {}).get("properties", {})
    url_types = app_plist.get("CFBundleURLTypes") or []
    schemes = [scheme for entry in url_types for scheme in entry.get("CFBundleURLSchemes", [])]
    if "dailyart" not in schemes:
        errors.append("Info.plist 에 dailyart URL Scheme 이 없습니다")

    widget_plist = (targets.get("DailyMasterpieceWidget", {}).get("info") or {}).get("properties", {})
    point = (widget_plist.get("NSExtension") or {}).get("NSExtensionPointIdentifier")
    if point != "com.apple.widgetkit-extension":
        errors.append("위젯 Info.plist NSExtensionPointIdentifier 오류")

    # 단위 테스트 타깃 (2026-12-13) — `xcodebuild test` 가 도는 대상
    tests = targets.get("DailyMasterpieceTests")
    if not tests:
        errors.append("project.yml 에 DailyMasterpieceTests 타깃이 없습니다 (xcodebuild test)")
    else:
        if tests.get("type") != "bundle.unit-test":
            errors.append("project.yml DailyMasterpieceTests type 이 bundle.unit-test 가 아닙니다")
        test_dependencies = [dep.get("target") for dep in tests.get("dependencies") or []]
        if "DailyMasterpiece" not in test_dependencies:
            errors.append(
                "테스트 타깃이 앱 타깃을 의존하지 않습니다 "
                "(XcodeGen 이 TEST_HOST 를 채우지 못해 @testable import 가 깨집니다)"
            )
        test_sources = [entry.get("path") for entry in tests.get("sources") or []]
        if "DailyMasterpieceTests" not in test_sources:
            errors.append("project.yml DailyMasterpieceTests sources 에 DailyMasterpieceTests 가 없습니다")

    # 공유 스킴 — XcodeGen 은 `schemes:`/`target.scheme` 에 적은 스킴만 .xcscheme 로 만들고,
    # Xcode GUI 가 열리며 만드는 스킴은 커밋되지 않습니다. 없으면 CI 의 `xcodebuild -scheme` 이 죽습니다.
    scheme = (data.get("schemes") or {}).get("DailyMasterpiece") or {}
    if not scheme:
        errors.append("project.yml 에 공유 스킴 DailyMasterpiece 가 없습니다 (xcodebuild -scheme 이 찾지 못함)")
    else:
        scheme_tests = []
        for entry in (scheme.get("test") or {}).get("targets") or []:
            scheme_tests.append(entry.get("name") if isinstance(entry, dict) else entry)
        if "DailyMasterpieceTests" not in scheme_tests:
            errors.append("공유 스킴 DailyMasterpiece 의 테스트 대상에 DailyMasterpieceTests 가 없습니다")


# ---------------------------------------------------------------- 카피·상수
def all_code() -> str:
    chunks = []
    for paths in swift_files().values():
        for path in paths:
            chunks.append(path.read_text(encoding="utf-8"))
    return "\n".join(chunks)


def check_constants() -> None:
    code = all_code()
    required = {
        "태그라인": "매일 한 점. 회화도 사진도, 문학도.",
        "원격 실패 안내": "최신 작품을 불러오지 못해 저장된 내용을 보여드립니다.",
        "알림 제목": "오늘의 작품이 도착했어요",
        "원격 URL": "https://raw.githubusercontent.com/yunsumin94/daily-art-data/main/daily-art.json",
        "딥링크 스킴": '"dailyart"',
        "App Group": "group.com.dailyart.masterpiece",
        "시즌 종료 문구": "이번 시즌의 마지막 작품이에요 · 지난 전시실에서 다시 만나요",
    }
    for label, needle in required.items():
        if needle not in code:
            errors.append(f"필수 문구/상수 누락 — {label}: {needle!r}")

    # 2026-12-23 — 마지막 날 푸터는 시즌 번호 없는 중립 문구입니다(시즌 2 이어 붙이기 대비).
    # 문서·주석 설명이 아니라 코드의 문자열 리터럴에 박힌 경우를 막습니다.
    if '"시즌 1의 마지막' in code:
        errors.append("푸터에 시즌 번호가 박혀 있습니다 — '이번 시즌의 마지막 작품이에요' 중립 문구를 쓰세요")

    palette = ["0xE4DBCD", "0xA2B4C3", "0xF6F0E7", "0x74313B", "0x1C1B18", "0xEEEAE2"]
    for hex_value in palette:
        if hex_value not in code:
            errors.append(f"팔레트 색 누락: {hex_value}")


def check_widget_design() -> None:
    path = WIDGET_DIR / "DailyMasterpieceWidget.swift"
    if not path.exists():
        errors.append("DailyMasterpieceWidget.swift 가 없습니다")
        return
    source = path.read_text(encoding="utf-8")
    checks = {
        "TimelineProvider": "TimelineProvider",
        "Canvas": "Canvas {",
        "widgetURL": ".widgetURL(",
        "small/medium/large": ".systemLarge",
        "자정 갱신": "KST.nextMidnight",
        "NO. 표기": '"NO. ',
        "haru han jeom": "haru han jeom",
        "script line": "A new piece has arrived",
    }
    for label, needle in checks.items():
        if needle not in source:
            errors.append(f"위젯 구현 누락 — {label}")

    # iOS 18 색조 모드 대응 (12/12 합의 ②) — 기본 모드는 1안 그대로, 색조일 때만 단순 구성.
    tint_checks = {
        "색조 모드 환경값": "@Environment(\\.widgetRenderingMode)",
        "전체색 분기": "case .fullColor:",
        "색조 전용 구성": "HoyTintedCard",
        "색조 표시": ".widgetAccentable()",
        "iOS 18 가드": "if #available(iOS 18.0, *)",
        "1안 카드 보존": "HoyWidgetCard(entry: entry)",
        "색조 배경": "Color.clear",
    }
    for label, needle in tint_checks.items():
        if needle not in source:
            errors.append(f"위젯 색조 모드 누락 — {label}")

    # 1안 오리지널의 구성 요소가 그대로 남아 있는지(색조 대응이 기본 모드를 깨지 않았는지).
    for label, needle in {
        "직조 캔버스": "private static func drawFabric",
        "코튼지 카드": "private static func drawCard",
        "찢긴 테이프": "private static func drawTape",
        "손그림": "private static func sketch",
    }.items():
        if needle not in source:
            errors.append(f"1안 오리지널 구성이 사라졌습니다 — {label}")
    # 2026-12-26 — 열린 상태 미니멀 프리뷰(사용자 선택 '✨ 미니멀').
    #   .fullColor 기본 모드 = 봉투(HoyWidgetCard) 또는 열린 프리뷰(HoyOpenedCard) 를 HoyFullColorCard 가 가릅니다.
    #   봉투(Canvas)는 예전처럼 작품 제목·이미지를 쓰지 않고, 열린 상태에서만 제목·프리뷰 이미지·발췌를 씁니다.
    opened_checks = {
        "기본 모드 분기": "struct HoyFullColorCard",
        "열린 프리뷰 카드": "struct HoyOpenedCard",
        "열림 판정": "WidgetPreviewStore.isOpened(",
        "프리뷰 이미지 읽기": "WidgetPreviewStore.loadPreview(for:",
        "프리뷰 종류": "WidgetPreviewStore.openedPreviewKind(",
        "봉투 폴백": "if entry.showsOpenedPreview {",
        "작품 비율 맞춤(fit)": ".scaledToFit()",
        "제목 말줄임": ".truncationMode(.tail)",
    }
    for label, needle in opened_checks.items():
        if needle not in source:
            errors.append(f"위젯 열린 프리뷰 누락 — {label}")
    if source.count(".truncationMode(.tail)") < 3:
        errors.append("위젯 열린 프리뷰의 제목·발췌가 … 말줄임(truncationMode(.tail))을 쓰지 않습니다")
    # 2026-12-26 (2차) — 열린 그림은 절대 잘리지 않습니다. 가로로 긴 작품은 가로가, 세로로 긴 작품은
    # 세로가 위젯 안에 맞도록 scaledToFit 으로 전체를 보여 주고, 남는 자리는 코튼지(Palette.hoyCard) 바탕,
    # 제목은 사진 위가 아니라 작품 아래 코튼지 위에 Palette.hoyInkSoft 한 줄입니다.
    # scaledToFill · 하단 어두운 그라데이션 · 사진 위 흰 글씨는 다시 들어오면 안 됩니다.
    opened_start = source.find("struct HoyOpenedCard")
    opened_end = source.find("// MARK: - 1안 카드", opened_start)
    if opened_start >= 0:
        opened = source[opened_start:opened_end if opened_end > opened_start else len(source)]
        if "scaledToFill" in opened:
            errors.append("위젯 열린 작품 프리뷰가 scaledToFill 로 작품을 잘라 냅니다 — scaledToFit 으로 전체가 보이게 하세요")
        if "LinearGradient" in opened or "scrimOpacity" in opened or "scrimFraction" in opened:
            errors.append("위젯 열린 작품 프리뷰에 하단 어두운 그라데이션 오버레이가 남아 있습니다 — 제목은 작품 아래 코튼지 위에 두세요")
        if "Color.white" in opened:
            errors.append("위젯 열린 작품 프리뷰 제목이 흰 글씨입니다 — 사진 위가 아니라 작품 아래 Palette.hoyInkSoft 로 두세요")
        if opened.count("Palette.hoyCard") < 2:
            errors.append("위젯 열린 프리뷰(그림·문학)가 모두 코튼지(Palette.hoyCard) 바탕을 쓰지 않습니다")
        if "Palette.hoyInkSoft" not in opened:
            errors.append("위젯 열린 프리뷰 제목 색(Palette.hoyInkSoft)이 없습니다")
    # 봉투(1안 오리지널 Canvas)는 작품 제목·이미지 없이 예전 그대로입니다.
    sealed_start = source.find("struct HoyWidgetCard")
    sealed_end = source.find("// MARK: - 배치 값", sealed_start)
    if sealed_start < 0:
        errors.append("위젯 봉투(HoyWidgetCard)가 없습니다")
    else:
        sealed = source[sealed_start:sealed_end if sealed_end > sealed_start else len(source)]
        if "entry.title" in sealed or "previewImage" in sealed:
            errors.append("위젯 봉투(HoyWidgetCard)에 작품 제목·이미지가 들어갔습니다 (봉투 톤 위반)")
    # 위젯은 이미지를 받아오지 않습니다(네트워크 0회) — App Group 프리뷰 파일만 읽습니다.
    if "ArtworkImageView" in source or "URLSession" in source:
        errors.append("위젯이 이미지 로더/네트워크를 씁니다 (프리뷰는 App Group 파일만 읽어야 합니다)")


def check_opened_widget_preview() -> None:
    """2026-12-26 — 열린 상태 위젯 미니멀 프리뷰(사용자 선택 '✨ 미니멀').

    오늘의 카드를 한 번 뽑은 날(`drawnDay == dayKey`)에는 위젯이 봉투 대신 오늘 작품을 최소한으로
    보여 줍니다. 아직 안 뽑았거나 준비 중이거나 보여 줄 그림·발췌가 없으면 1안 오리지널 봉투 그대로입니다.

    · `Shared/WidgetPreviewStore.swift` — App Group `widget_previews/{day}.jpg` · 긴 변 900 px · JPEG 0.82 ·
      300 KB 상한 · 하루 하나만 남기는 정리 · `isOpened(drawnDay:dayKey:pending:now:)` ·
      `openedPreviewKind` · ImageIO 썸네일 디코드 · 앱 전용 API(UIApplication) 없음
    · `Shared/WidgetExcerpt.swift` — 문학 발췌 앞 1~2줄 · 빈 줄 건너뜀 · 줄마다 120자 상한 + …
    · `Shared/WidgetAccessibility.swift` — 열린 상태 라벨 `openedLabel(title:genre:)`
    · 앱 타깃 `WidgetPreviewSync.swift` — `WidgetCenter.shared.reloadAllTimelines()` ·
      `markOpened`(카드를 뽑은 순간) · `cacheIfOpened`(그림이 도착한 순간) · `DailyArtModel.markDrawn` 배선
    · `ArtworkImageView` — `onLoaded` 로 이미지 도착을 알리고, `ContentView` 액자가 `cacheIfOpened` 를 부름
    · 테스트 `WidgetPreviewStoreTests.swift`·`WidgetExcerptTests.swift`·`WidgetAccessibilityTests.swift`
    """
    store = SHARED_DIR / "WidgetPreviewStore.swift"
    if not store.exists():
        errors.append("Shared/WidgetPreviewStore.swift 가 없습니다 (위젯 프리뷰 저장소)")
    else:
        source = store.read_text(encoding="utf-8")
        for label, needle in {
            "프리뷰 폴더": 'directoryName = "widget_previews"',
            "긴 변 상한": "maxLongSide: CGFloat = 900",
            "JPEG 품질": "jpegQuality: CGFloat = 0.82",
            "바이트 상한": "maxPreviewBytes = 300 * 1024",
            "열림 판정": "static func isOpened(drawnDay:",
            "봉투 폴백 판정": "static func openedPreviewKind(",
            "프리뷰 읽기": "static func loadPreview(for day:",
            "프리뷰 저장": "static func savePreview(",
            "지난 프리뷰 정리": "static func prunePreviews(keeping",
            "ImageIO 썸네일": "CGImageSourceCreateThumbnailAtIndex",
            "축소 인코더": "enum WidgetPreviewEncoder",
            "확대 금지": "guard longest > maxLongSide",
        }.items():
            if needle not in source:
                errors.append(f"WidgetPreviewStore 누락 — {label}")
        if "UIApplication" in source:
            errors.append("WidgetPreviewStore.swift 에 UIApplication 이 있습니다 (위젯 익스텐션 안전 아님)")

    excerpt = SHARED_DIR / "WidgetExcerpt.swift"
    if not excerpt.exists():
        errors.append("Shared/WidgetExcerpt.swift 가 없습니다 (위젯 문학 발췌)")
    else:
        source = excerpt.read_text(encoding="utf-8")
        for label, needle in {
            "줄 수": "maxLines = 2",
            "한 줄 글자 수": "maxCharactersPerLine = 120",
            "발췌 추출": "static func lines(",
            "발췌 문자열": "static func snippet(",
            "말줄임표": 'return head + "…"',
        }.items():
            if needle not in source:
                errors.append(f"WidgetExcerpt 누락 — {label}")

    accessibility = SHARED_DIR / "WidgetAccessibility.swift"
    if accessibility.exists() and "static func openedLabel(title:" not in accessibility.read_text(encoding="utf-8"):
        errors.append("WidgetAccessibility 에 열린 상태 라벨(openedLabel)이 없습니다")

    sync = APP_DIR / "WidgetPreviewSync.swift"
    if not sync.exists():
        errors.append("DailyMasterpieceApp/WidgetPreviewSync.swift 가 없습니다 (위젯 프리뷰 동기화)")
    else:
        source = sync.read_text(encoding="utf-8")
        for label, needle in {
            "타임라인 새로 고침": "WidgetCenter.shared.reloadAllTimelines()",
            "카드 뽑기 훅": "static func markOpened(",
            "이미지 도착 훅": "static func cacheIfOpened(",
            "이미 받아 둔 이미지": "ArtworkImageLoader.shared.cachedImage(for:",
        }.items():
            if needle not in source:
                errors.append(f"WidgetPreviewSync 누락 — {label}")

    model = APP_DIR / "DailyArtModel.swift"
    if model.exists():
        source = model.read_text(encoding="utf-8")
        mark_start = source.find("func markDrawn(")
        if mark_start < 0:
            errors.append("DailyArtModel.markDrawn 이 없습니다")
        elif "WidgetPreviewSync.markOpened(" not in source[mark_start:]:
            errors.append("DailyArtModel.markDrawn 이 위젯 프리뷰 저장(WidgetPreviewSync.markOpened)을 부르지 않습니다")

    image_view = APP_DIR / "ArtworkImageView.swift"
    if image_view.exists():
        source = image_view.read_text(encoding="utf-8")
        for label, needle in {
            "이미지 도착 알림": "var onLoaded: (UIImage) -> Void",
            "도착 콜백": "onLoaded(loaded)",
            "받아 둔 이미지 캐시": "func cachedImage(for entry: ArtworkEntry) -> UIImage?",
        }.items():
            if needle not in source:
                errors.append(f"ArtworkImageView 위젯 프리뷰 배선 누락 — {label}")

    content = APP_DIR / "ContentView.swift"
    if content.exists() and "WidgetPreviewSync.cacheIfOpened(day: entry.day" not in content.read_text(encoding="utf-8"):
        errors.append("ContentView 액자가 이미지 도착 시 WidgetPreviewSync.cacheIfOpened 를 부르지 않습니다")

    for name in ("WidgetPreviewStoreTests.swift", "WidgetExcerptTests.swift"):
        if not (TESTS_DIR / name).exists():
            errors.append(f"DailyMasterpieceTests/{name} 가 없습니다 (위젯 열린 프리뷰 테스트)")


def check_app_screens() -> None:
    path = APP_DIR / "ContentView.swift"
    source = path.read_text(encoding="utf-8")
    for label, needle in {
        "마스트헤드": "DAILY MASTERPIECE",
        "지난 전시실": "Past Room",
        "내 서랍": "내 서랍",
        "라이트박스": "ArtworkLightbox",
        "액자": "FramedPlateView",
        "문학 페이지": "LiteraturePageView",
        "명판": "PlacardView",
        "원격 실패 안내": "최신 작품을 불러오지 못해",
        "카드 뽑기 입구": "CardDrawEntry",
        "카드 뽑기 시트": "CardDrawSheet",
    }.items():
        if needle not in source:
            errors.append(f"ContentView 누락 — {label}")

    card = APP_DIR / "CardDrawView.swift"
    if not card.exists():
        errors.append("CardDrawView.swift 가 없습니다")
    else:
        card_source = card.read_text(encoding="utf-8")
        for label, needle in {
            "겹친 카드 스택": "CardBackView",
            "카드 앞면": "CardFaceView",
            "카드 뒤집기": "rotation3DEffect",
            "스와이프 뽑기": "DragGesture",
            "다시 뽑기": "한 장 더 뽑기",
            "그 날짜로 이동": "router.route = .day",
        }.items():
            if needle not in card_source:
                errors.append(f"CardDrawView 누락 — {label}")

    reveal = APP_DIR / "CardDrawView.swift"
    if (APP_DIR / "PaperRevealView.swift").exists():
        errors.append("PaperRevealView.swift 가 남아 있습니다 (종이접기 리빌은 제거됨)")
    reveal_source = reveal.read_text(encoding="utf-8")
    for label, needle in {
        "페이지 안 카드 스택": "struct CardDeckReveal",
        "탭·스와이프 뽑기": "DragGesture",
        "카드 날아가기": "isFlying",
        "오늘의 카드 표기": "오늘의 카드",
        "뽑기 안내": "한 장 뽑기",
        "동작 줄이기": "accessibilityReduceMotion",
        "뽑기 콜백": "onDraw",
    }.items():
        if needle not in reveal_source:
            errors.append(f"CardDeckReveal 누락 — {label}")

    for path in sorted(APP_DIR.rglob("*.swift")):
        source = path.read_text(encoding="utf-8")
        if "PaperReveal" in source or "FlapTriangle" in source:
            errors.append(f"{path.relative_to(ROOT)}: 제거된 PaperReveal 흔적이 남아 있습니다")

    store = SHARED_DIR / "ArtworkStore.swift"
    store_source = store.read_text(encoding="utf-8")
    for label, needle in {
        "뽑은 날짜 키": "static let drawnDayKey",
        "뽑은 날짜 읽기": "static func drawnDay()",
        "뽑기 기록": "static func markDrawn",
    }.items():
        if needle not in store_source:
            errors.append(f"ArtworkStore 누락 — {label}")
    if "openedDays" in store_source:
        errors.append("ArtworkStore 에 제거된 openedDays 가 남아 있습니다")


def check_info_sheet() -> None:
    """12/11 합의 ② — 앱 내 '정보 · 출처 원칙' 시트."""
    path = APP_DIR / "InfoSheetView.swift"
    if not path.exists():
        errors.append("InfoSheetView.swift 가 없습니다 (정보 · 출처 원칙 시트)")
        return

    source = path.read_text(encoding="utf-8")
    for label, needle in {
        "시트 제목": "정보 · 출처 원칙",
        "① 작품의 권리": "작품의 권리",
        "공공누리 유형": "공공누리",
        "CC BY 4.0 라이선스 항목": 'label: "CC BY 4.0"',
        "CC BY 4.0 조건(출처 표시·변경 시 함께 표시)": "출처 표시(변경 시 함께 표시)",
        "② 출처·라이선스 확인": "출처 · 라이선스 확인",
        "③ 오류·권리 문의": "오류 · 권리 문의",
        "이슈 링크": "github.com/yunsumin94/daily-art-data/issues",
        "지원 페이지 링크(GitHub Pages)": "https://yunsumin94.github.io/daily-art-data/",
        "개인정보 처리방침 링크(GitHub Pages)": "https://yunsumin94.github.io/daily-art-data/privacy.html",
        "개인정보 처리방침 표기": "개인정보 처리방침",
        "지원 표기": "지원",
        "라이트 고정": ".preferredColorScheme(.light)",
    }.items():
        if needle not in source:
            errors.append(f"InfoSheetView 누락 — {label}")

    # 개인 연락처는 앱 안에 넣지 않습니다.
    if re.search(r"\b01[016789][- ]?\d{3,4}[- ]?\d{4}\b", source):
        errors.append("InfoSheetView 에 전화번호로 보이는 문자열이 있습니다")
    if re.search(r"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}", source):
        errors.append("InfoSheetView 에 이메일로 보이는 문자열이 있습니다")

    content_path = APP_DIR / "ContentView.swift"
    content_source = content_path.read_text(encoding="utf-8")
    if "InfoSheetView(" not in content_source or "onOpenInfo" not in content_source:
        errors.append("ContentView 에 정보 · 출처 원칙 시트 진입점이 없습니다")


def check_accessibility() -> None:
    """접근성·위젯 안내 (12/17 데일리 디벨롭 · 접근성 ①② 와 제안 2)

    화면을 키우거나 동작 줄이기를 쓸 때의 약속이 코드에서 빠지지 않았는지 확인합니다.
    ① 한 장 뽑기 시트도 동작 줄이기를 따릅니다(CardDeckReveal 만 따르면 반쪽).
    ② 글꼴은 `relativeTo:`/`UIFontMetrics` 로 Dynamic Type 을 따릅니다.
    ③ 첫 카드 뒤 위젯 안내는 부드러운 문구·1회 플래그·iOS 14.0+ 조회 API 를 지킵니다.
    """
    theme = (SHARED_DIR / "DailyArtTheme.swift").read_text(encoding="utf-8")
    for label, needle in {
        "이름 있는 글꼴 relativeTo": "size: size, relativeTo: style",
        "시스템 글꼴 UIFontMetrics": "UIFontMetrics(forTextStyle:",
        "글자 크기 계산": "scaledValue(for: size",
    }.items():
        if needle not in theme:
            errors.append(f"Dynamic Type 누락 — {label}")

    card = APP_DIR / "CardDrawView.swift"
    card_source = card.read_text(encoding="utf-8")
    reduce_motion = card_source.count("@Environment(\\.accessibilityReduceMotion) private var reduceMotion")
    if reduce_motion < 2:
        errors.append(
            "동작 줄이기 누적 — CardDrawView.swift 에 `accessibilityReduceMotion` 선언이 "
            f"{reduce_motion}개뿐입니다 (CardDeckReveal·CardDrawSheet 둘 다 필요)"
        )
    if "if reduceMotion {" not in card_source:
        errors.append("한 장 뽑기 시트의 동작 줄이기 분기(if reduceMotion)가 없습니다")

    sheet = APP_DIR / "InfoSheetView.swift"
    sheet_source = sheet.read_text(encoding="utf-8")
    for label, needle in {
        "홈 화면 위젯 절": "홈 화면 위젯",
        "섹션 이동 값": "case widgets",
        "위젯 절 앵커": ".id(InfoSheetAnchor.widgets)",
    }.items():
        if needle not in sheet_source:
            errors.append(f"정보 시트 위젯 안내 누락 — {label}")

    guide = APP_DIR / "WidgetGuide.swift"
    if not guide.exists():
        errors.append("WidgetGuide.swift 가 없습니다 (홈 화면 위젯 안내 규칙)")
    else:
        guide_source = guide.read_text(encoding="utf-8")
        for label, needle in {
            "위젯 구성 조회": "getCurrentConfigurations",
            "안내 규칙": "shouldOffer(presence:",
            "1회 플래그 키": '"dailyart.widgetGuideShown"',
            "위젯 종류": '"DailyMasterpieceWidget"',
        }.items():
            if needle not in guide_source:
                errors.append(f"WidgetGuide 누락 — {label}")
        if "iOS 14.0+" not in guide_source:
            warnings.append("WidgetGuide.swift 주석에 API 지원 버전(iOS 14.0+) 표기가 없습니다")

    prompt = APP_DIR / "WidgetGuidePrompt.swift"
    if not prompt.exists():
        errors.append("WidgetGuidePrompt.swift 가 없습니다 (첫 카드 뒤 위젯 안내)")
    else:
        prompt_source = prompt.read_text(encoding="utf-8")
        for label, needle in {
            "부드러운 문구": "설치된 위젯을 확인하지 못했어요.",
            "방법 보기 버튼": "위젯 추가하는 방법",
            "쉬운 닫기": "괜찮아요",
        }.items():
            if needle not in prompt_source:
                errors.append(f"WidgetGuidePrompt 누락 — {label}")

    content = APP_DIR / "ContentView.swift"
    content_source = content.read_text(encoding="utf-8")
    for label, needle in {
        "첫 카드 뒤 안내": "WidgetGuidePrompt(",
        "안내 노출 판단": "revealWidgetGuide",
        "위젯 절로 열기": "onOpenWidgetGuide",
    }.items():
        if needle not in content_source:
            errors.append(f"ContentView 위젯 안내 누락 — {label}")

    # 1안 위젯은 폭에 맞춰 글자 크기를 직접 정하는 그림 사양입니다. 앱 글꼴이 Dynamic Type 을 따르면
    # 위젯 글자도 커져 카드·테이프 좌표를 벋어나므로, 위젯 안은 기본 크기로 고정되어 있어야 합니다.
    widget = WIDGET_DIR / "DailyMasterpieceWidget.swift"
    if widget.exists() and ".dynamicTypeSize(.large)" not in widget.read_text(encoding="utf-8"):
        errors.append("1안 위젯이 글자 크기를 기본(Large)으로 고정하지 않습니다")


def check_sharing_and_widget_voiceover() -> None:
    """12/18 데일리 디벨롭 — 문학 공유·복사(제안 1)와 위젯 VoiceOver 라벨(제안 2).

    · 문학 지면: 원문|옮김 세그먼트 · `.textSelection(.enabled)` · 명판 아래 `ShareLink`
    · 공유문은 화면과 분리한 순수 함수(`ArtworkShareText`) — `text_note`(감상·해설)는 넣지 않음
    · 1안 위젯은 Canvas 라 접근성 요소가 없으므로 `.accessibilityElement(children: .ignore)` + 라벨·힌트가 필요
    """
    content = APP_DIR / "ContentView.swift"
    if content.exists():
        source = content.read_text(encoding="utf-8")
        for label, needle in {
            "원문|옮김 세그먼트": "segmentControl",
            "옮김 세그먼트 값": "case translation",
            "텍스트 선택": ".textSelection(.enabled)",
            "공유 버튼": "ShareLink(item:",
            "공유문 순수 함수": "ArtworkShareText.text(for:",
        }.items():
            if needle not in source:
                errors.append(f"문학 공유 누락 — {label}")
        if "translationExcerpt" not in source:
            errors.append("문학 지면이 translation_excerpt 를 읽지 않습니다 (세그먼트 숨김 규칙)")

    share = SHARED_DIR / "ArtworkShareText.swift"
    if not share.exists():
        errors.append("ArtworkShareText.swift 가 없습니다 (공유문 순수 함수)")
    else:
        share_source = share.read_text(encoding="utf-8")
        for label, needle in {
            "장르 분기": "static func text(for entry:",
            "문학 공유문": "static func literatureText(",
            "비문학 요약": "static func metadataText(",
            "작품 번호": "static func numberLine(",
            "서명": 'static let signature = "하루 한 점"',
        }.items():
            if needle not in share_source:
                errors.append(f"ArtworkShareText 누락 — {label}")
        if "textNote" in share_source:
            errors.append("공유문에 text_note(감상·해설)가 들어갔습니다 — 기본 공유문에서는 뺍니다")

    accessibility = SHARED_DIR / "WidgetAccessibility.swift"
    if not accessibility.exists():
        errors.append("WidgetAccessibility.swift 가 없습니다 (위젯 VoiceOver 라벨)")
    else:
        accessibility_source = accessibility.read_text(encoding="utf-8")
        for label, needle in {
            "라벨 함수": "static func label(genre:",
            "장르 도착 문구": "static func arrivalSentence(for genre:",
            "탭 힌트": "탭하면 오늘의 작품을 엽니다",
            "준비 중 문구": "오늘의 작품을 준비 중이에요",
        }.items():
            if needle not in accessibility_source:
                errors.append(f"WidgetAccessibility 누락 — {label}")

    widget = WIDGET_DIR / "DailyMasterpieceWidget.swift"
    if widget.exists():
        widget_source = widget.read_text(encoding="utf-8")
        for label, needle in {
            "접근성 한 요소": ".accessibilityElement(children: .ignore)",
            "접근성 라벨": "WidgetAccessibility.label(",
            "접근성 힌트": ".accessibilityHint(WidgetAccessibility.hint)",
        }.items():
            if needle not in widget_source:
                errors.append(f"위젯 VoiceOver 누락 — {label}")
        # 1안(Canvas) 카드와 색조 카드 두 곳 모두 라벨이 붙어야 합니다.
        if widget_source.count(".accessibilityElement(children: .ignore)") < 2:
            errors.append("위젯 접근성 라벨이 1안 카드·색조 카드 두 곳에 모두 붙지 않았습니다")
        if ".widgetURL(" not in widget_source:
            errors.append("위젯 딥링크(.widgetURL)가 사라졌습니다 — 탭 동작 확인 필요")


def check_nonlit_share_and_past_room_paging() -> None:
    """12/19 데일리 디벨롭 — 비문학 명판 아래 공유(제안 1)와 지난 전시실 '이전 30점 더 보기'(㉡).

    · 액자(`FramedPlateView`)에도 작품 번호·전체 수를 넘겨 `ArtworkShareRow`(`ShareLink`)가 문학 지면과
      같은 자리(명판 아래)에 붙어야 합니다. 라이트박스·이미지 첨부·카드 PNG·데이터는 범위 밖입니다.
    · 지난 전시실 '전체'는 상한 없는 전체 목록(`model.allPastItems` = `pastEntries(limit: nil)`)을
      30점씩 펼칩니다. 한 장 뽑기 풀(`model.pastItems`)과 `pastEntries` 기본값(30)은 그대로 보존합니다.
    """
    content = APP_DIR / "ContentView.swift"
    if content.exists():
        source = content.read_text(encoding="utf-8")
        for label, needle in {
            "비문학 액자에 번호·전체 전달": "FramedPlateView(entry: entry, number: resolved.artworkNumber, total: resolved.total)",
            "액자 명판 아래 공유 줄": "ArtworkShareRow(text: shareText)",
            "지난 전시실 전체 목록": "model.allPastItems",
            "지난 전시실 표시 개수": "pastRoomShownCount",
            "더 보기 남은 개수": "pastRoomLoadMoreCount",
            "더 보기 확장": "pastRoomExpandedCount",
            "지난 전시실 안내 문구": "pastRoomSummaryText",
            "이전 N점 더 보기 버튼": "점 더 보기",
        }.items():
            if needle not in source:
                errors.append(f"비문학 공유·지난 전시실 더 보기 누락 — {label}")
        if "ArtworkShareText.text(for: entry, number: number, total: total)" not in source:
            errors.append("비문학 공유문이 ArtworkShareText.text(for:number:total:) 로 만들어지지 않습니다")

    store = SHARED_DIR / "ArtworkStore.swift"
    if store.exists():
        source = store.read_text(encoding="utf-8")
        for label, needle in {
            "기본 상한 유지(30점)": "limit: Int? = ArtworkStore.pastRoomLimit",
            "상한 없음(limit nil)": "guard let limit else { return sorted }",
            "표시 개수 계산": "static func pastRoomShownCount",
            "더 보기 개수 계산": "static func pastRoomLoadMoreCount",
            "더 보기 확장 계산": "static func pastRoomExpandedCount",
            "안내 문구 계산": "static func pastRoomSummaryText",
        }.items():
            if needle not in source:
                errors.append(f"ArtworkStore 지난 전시실 더 보기 누락 — {label}")

    model = APP_DIR / "DailyArtModel.swift"
    if model.exists():
        source = model.read_text(encoding="utf-8")
        for label, needle in {
            "뽑기 풀 30점 유지": "limit: ArtworkStore.pastRoomLimit",
            # 2026-12-31 — `now: Date()` → 주입 시계 `clock()`(기본 `{ Date() }`, 프로덕션 동작 동일)
            "전체 목록(상한 없음)": "ArtworkStore.pastEntries(in: dataset, now: clock(), limit: nil)",
            "전체 목록 이름": "var allPastItems",
        }.items():
            if needle not in source:
                errors.append(f"DailyArtModel 지난 전시실 더 보기 누락 — {label}")

    card = APP_DIR / "CardDrawView.swift"
    if card.exists() and "model.pastItems" not in card.read_text(encoding="utf-8"):
        errors.append("한 장 뽑기 풀이 model.pastItems(최근 30점)를 쓰지 않습니다")


def check_pages() -> None:
    """App Store 필수 URL — docs/ GitHub Pages 두 장과 문서·앱 안 URL 일관성 (12/12 합의 ①)."""
    docs = ROOT.parent / "docs"
    index = docs / "index.html"
    privacy = docs / "privacy.html"
    style = docs / "style.css"

    base = "https://yunsumin94.github.io/daily-art-data"
    support_url = base + "/"
    privacy_url = base + "/privacy.html"
    email = "insz1375@naver.com"
    issues = "https://github.com/yunsumin94/daily-art-data/issues"

    for label, path in (("지원 페이지", index), ("개인정보 처리방침 페이지", privacy), ("공통 스타일", style)):
        if not path.exists():
            errors.append(f"docs/{path.name} 이 없습니다 ({label})")
    if not index.exists() or not privacy.exists():
        return

    index_source = index.read_text(encoding="utf-8")
    privacy_source = privacy.read_text(encoding="utf-8")

    for label, needle in {
        "지원 페이지 제목": "하루 한 점",
        "GitHub 이슈 링크": issues,
        "공개 연락처 이메일": email,
        "mailto 링크": f"mailto:{email}",
        "개인정보 처리방침 링크": 'href="privacy.html"',
        "운영 주체": "개인 개발자",
        "GitHub Pages 호스팅 표기": "GitHub Pages",
        "언어 표기": 'lang="ko"',
        "CC BY 4.0 라이선스 표기": "CC BY 4.0",
        "공공누리 제1유형 표기": "공공누리 제1유형",
    }.items():
        if needle not in index_source:
            errors.append(f"docs/index.html 누락 — {label}")

    if "PD/CC0" in index_source:
        errors.append("docs/index.html 에 'PD/CC0'(시즌 2 CC BY 4.0 누락) 문구가 남아 있습니다")

    for label, needle in {
        "방침 제목": "개인정보 처리방침",
        "수집하지 않음": "수집하지 않습니다",
        "기기 안 저장": "기기 안에만",
        "UserDefaults 저장 항목": "dailyart.drawnDay",
        "캐시 파일": "daily-art.cache.json",
        "공개 연락처 이메일": email,
        "운영 주체": "개인 개발자 윤수민",
        "GitHub Pages(github.io) 호스팅 주체": "github.io",
        "정식 주소": privacy_url,
        "이슈 링크": issues,
        "영문 요약": "English summary",
        "작품 이미지 GitHub 자체 호스팅 안내": "일부 작품 이미지는 공개 GitHub 저장소에서 제공됩니다",
        "작품 이미지 자체 호스팅 호스트": "raw.githubusercontent.com/yunsumin94/daily-art-data",
        "영문 요약 이미지 GitHub 안내": "public GitHub repository",
    }.items():
        if needle not in privacy_source:
            errors.append(f"docs/privacy.html 누락 — {label}")

    # 두 페이지에 전화번호가 들어가면 안 됩니다(공개 연락은 이메일·이슈만).
    for label, source in (("index.html", index_source), ("privacy.html", privacy_source)):
        if re.search(r"\b01[016789][- ]?\d{3,4}[- ]?\d{4}\b", source):
            errors.append(f"docs/{label} 에 전화번호로 보이는 문자열이 있습니다")

    app_store = ROOT / "APP_STORE.md"
    if not app_store.exists():
        errors.append("APP_STORE.md 가 없습니다")
    else:
        store_source = app_store.read_text(encoding="utf-8")
        for label, needle in {
            "지원 URL": support_url,
            "개인정보 처리방침 URL": privacy_url,
            "CC BY 4.0 라이선스 범위": "CC BY 4.0",
            "작품 이미지 GitHub 안내(심사 메모)": "raw.githubusercontent.com",
        }.items():
            if needle not in store_source:
                errors.append(f"APP_STORE.md 누락 — {label}: {needle!r}")
        if "blob/main/ios/PRIVACY.md" in store_source:
            errors.append("APP_STORE.md 에 예전 PRIVACY.md blob URL 이 남아 있습니다")
        if "PD/CC0" in store_source:
            errors.append("APP_STORE.md 에 'PD/CC0'(시즌 2 CC BY 4.0 누락) 문구가 남아 있습니다")
        # 2026-12-27 — PR #26·#27 열린 위젯 프리뷰: 설명·What's New 한 줄, 스크린샷 6장(① 봉투 · ⑥ 열린 프리뷰), 촬영 순서.
        for label, needle in {
            "위젯 열린 프리뷰 설명(§4)": "위젯이 봉투 대신 오늘 작품을",
            "위젯 열린 프리뷰 What's New": "카드를 뽑으면 봉투 대신 오늘 작품",
            "스크린샷 6장 구성": "### 7.2 6장 구성",
            "촬영 순서 ① 봉투(뽑기 전)": "**① 홈 화면 + 위젯(봉투)**",
            "촬영 순서 ⑥ 열린 프리뷰(뽑은 뒤)": "**⑥ 홈 화면 + 위젯(열린 프리뷰)**",
        }.items():
            if needle not in store_source:
                errors.append(f"APP_STORE.md 누락 — {label}: {needle!r}")
        if "5장" in store_source:
            errors.append("APP_STORE.md 에 옛 스크린샷 기준('5장')이 남아 있습니다 (2026-12-27: 6장)")

    # 앱 코드 어디에도 예전 blob URL 이 남지 않도록(정보 시트 외 화면 포함).
    for paths in swift_files().values():
        for path in paths:
            source = path.read_text(encoding="utf-8")
            if "blob/main/ios/PRIVACY.md" in source:
                errors.append(f"{path.relative_to(ROOT)}: 예전 PRIVACY.md blob URL 이 남아 있습니다")

    # 방침 원본(ios/PRIVACY.md)도 같은 주소·같은 네트워크 안내를 유지해야 합니다(2026-12-26).
    markdown = ROOT / "PRIVACY.md"
    markdown_source = markdown.read_text(encoding="utf-8") if markdown.exists() else ""
    if markdown.exists():
        if privacy_url not in markdown_source:
            errors.append("ios/PRIVACY.md 에 GitHub Pages 주소가 없습니다")
        for label, needle in {
            "작품 이미지 GitHub 자체 호스팅 안내": "일부 작품 이미지는 공개 GitHub 저장소에서 제공됩니다",
            "작품 이미지 자체 호스팅 호스트": "raw.githubusercontent.com/yunsumin94/daily-art-data",
            "영문 요약 이미지 GitHub 안내": "public GitHub repository",
        }.items():
            if needle not in markdown_source:
                errors.append(f"ios/PRIVACY.md 누락 — {label}")

    # 2026-12-27 — PR #26·#27 열린 위젯 프리뷰 뒤 지원 FAQ·방침 정정이 되돌아가지 않게.
    # ① 지원 페이지 FAQ: 카드를 뽑아 작품이 도착해야 오늘 작품 프리뷰로 바뀐다는 안내(옛 문구 금지).
    flat_index = re.sub(r"\s+", " ", index_source)
    if "카드를 뽑아 작품이 도착하면" not in flat_index:
        errors.append("docs/index.html 위젯 FAQ 에 '카드를 뽑아 작품이 도착하면 오늘 작품 프리뷰로 바뀐다'는 안내가 없습니다 (2026-12-27)")
    if "앱을 한 번 열어 주시면 위젯이 그 내용으로 갱신됩니다" in flat_index:
        errors.append("docs/index.html 위젯 FAQ 에 옛 문구('앱을 한 번 열어 주시면 위젯이 그 내용으로 갱신됩니다')가 남아 있습니다 (2026-12-27)")
    # ② 개인정보 처리방침 두 장: 위젯 미니멀 프리뷰 저장 경로·크기·보관 규칙.
    for label, source in (("docs/privacy.html", privacy_source), ("ios/PRIVACY.md", markdown_source)):
        if not source:
            continue
        for needle_label, needle in {
            "위젯 프리뷰 저장 경로": "Library/Caches/dailyart/widget_previews/{day}.jpg",
            "위젯 프리뷰 크기(긴 변 900px)": "긴 변 900px",
            "위젯 프리뷰 크기(300KB)": "300KB",
            "위젯 프리뷰 백업 제외": "백업에서 제외",
            "방침 갱신일 2026-12-31": "2026-12-31",
        }.items():
            if needle not in source:
                errors.append(f"{label} 위젯 프리뷰 저장 안내 누락 — {needle_label}: {needle!r}")

    # ③ 큐레이션 가이드: 시즌 2 이어붙이기 확정 기준(교체·단독 range 금지).
    guide = ROOT / "docs" / "CURATION_GUIDE.md"
    if guide.exists():
        guide_source = guide.read_text(encoding="utf-8")
        for label, needle in {
            "시즌 2 이어붙이기 기준": "교체하지 않고 이어붙입니다",
            "위젯 NO. 31~60": "NO. 31~60",
            "12/30 주입 일정": "12/30(수)",
            "Claire-GPT-Agent 검토 체크리스트": "Claire-GPT-Agent 검토 체크리스트",
            "60점 range 예시": '"start": "2026-12-03", "end": "2027-01-31"',
        }.items():
            if needle not in guide_source:
                errors.append(f"CURATION_GUIDE.md 누락 — {label}: {needle!r}")
        if '"range": { "start": "2027-01-02"' in guide_source:
            errors.append("CURATION_GUIDE.md 에 옛 시즌 2 단독 range 예시가 남아 있습니다 (이어붙이기 2026-12-03~2027-01-31)")


def check_screenshots_and_store_copy() -> None:
    """2026-12-31 제안 2 ⓐ — 스크린샷 합성 도구 + 스토어 카피·Cleveland 출처·낡은 문서 정합성.

    · `ios/tools/compose_screenshots.py` — APP_STORE.md §7.5 규격(1320×2868·1242×2688, 배경 #EDE8DE,
      헤드라인 밴드 430·여백 60, AppleMyungjo 88, 화면 폭 1188 x=66 y=470)과 `--verify`·`--self-test` 옵션.
      (Pillow 는 정적 검증 CI 에 없으므로 파일 존재·문법(struct compile)만 확인한다 — 실제 합성·검증은
      `python3 ios/tools/compose_screenshots.py --self-test` 로 돌립니다.)
    · 스토어 카피(APP_STORE.md)에서 `매일 00:00` 시각 보장 문구가 사라지고 `매일 새로운 작품` 표현이 남아야 합니다.
    · 시즌 2 최대 소장처 Cleveland Museum of Art 가 InfoSheetView·APP_STORE·privacy 페이지·PRIVACY.md 에 있어야 합니다.
    · 낡은 문서 문장(ARCHITECTURE "시즌 1 = 30점", APP_STORE "2027-01-01 이후", README §6 GitHub Pages·URL 200 체크)이
      되살아나면 실패합니다.
    """
    tool = ROOT / "tools" / "compose_screenshots.py"
    if not tool.exists():
        errors.append("tools/compose_screenshots.py 가 없습니다 (App Store 스크린샷 합성기)")
    else:
        source = tool.read_text(encoding="utf-8")
        try:
            compile(source, str(tool), "exec")
        except SyntaxError as exc:
            errors.append(f"compose_screenshots.py 문법 오류: {exc}")
        for label, needle in {
            "6.9형 캔버스 1320×2868": "\"canvas_w\": 1320",
            "6.9형 높이 2868": "\"canvas_h\": 2868",
            "6.5형 캔버스 1242×2688": "\"canvas_w\": 1242",
            "6.5형 높이 2688": "\"canvas_h\": 2688",
            "배경 #EDE8DE": "(0xED, 0xE8, 0xDE)",
            "헤드라인 밴드 430": "\"band\": 430",
            "좌우 여백 60": "\"margin\": 60",
            "헤드라인 88 px": "\"font_size\": 88",
            "자간 +2": "\"tracking\": 2",
            "화면 폭 1188": "\"screen_w\": 1188",
            "화면 x=66": "\"screen_x\": 66",
            "화면 y=470": "\"screen_y\": 470",
            "AppleMyungjo 후보": "AppleMyungjo.ttc",
            "대체 글꼴": "NotoSerifCJK",
            "RGB 저장": 'Image.new("RGB"',
            "--verify 점검": '"--verify"',
            "--self-test": '"--self-test"',
            "자동 점검 알파 금지": 'mode != "RGB"',
        }.items():
            if needle not in source:
                errors.append(f"compose_screenshots.py 누락 — {label}: {needle!r}")

    app_store = ROOT / "APP_STORE.md"
    if app_store.exists():
        store_source = app_store.read_text(encoding="utf-8")
        for banned in ("매일 00:00, 새 작품", "■ 매일 00:00", "· 매일 00:00"):
            if banned in store_source:
                errors.append(f"APP_STORE.md 에 시각 보장 문구가 남아 있습니다: {banned!r} (2026-12-31 제안 2)")
        for label, needle in {
            "설명 매일 새로운 작품": "■ 매일 새로운 작품을 만나보세요",
            "What's New 매일 새로운 작품": "· 매일 새로운 작품 한 점",
            "Cleveland 출처 예시(설명)": "The Met, Cleveland Museum of Art, Art Institute of Chicago",
            "Cleveland 출처 예시(심사 메모)": "The Met, Cleveland Museum of Art, Wikimedia Commons",
            "스크린샷 합성 도구 안내": "compose_screenshots.py",
            "시즌 데이터 만료 안내": "2027-01-31(시즌 2 마지막 날, NO. 60)",
        }.items():
            if needle not in store_source:
                errors.append(f"APP_STORE.md 누락 — {label}: {needle!r}")
        if "2027-01-01 이후로 이어지는지" in store_source:
            errors.append("APP_STORE.md 에 낡은 문장('2027-01-01 이후로 이어지는지')이 남아 있습니다")

    info_sheet = APP_DIR / "InfoSheetView.swift"
    if info_sheet.exists():
        if "Cleveland Museum of Art" not in info_sheet.read_text(encoding="utf-8"):
            errors.append("InfoSheetView.swift 출처 표기 예시에 Cleveland Museum of Art 가 없습니다")

    for label, path in (
        ("docs/privacy.html", ROOT.parent / "docs" / "privacy.html"),
        ("ios/PRIVACY.md", ROOT / "PRIVACY.md"),
    ):
        if path.exists():
            if "Cleveland Museum of Art" not in path.read_text(encoding="utf-8"):
                errors.append(f"{label} 소장처 예시에 Cleveland Museum of Art 가 없습니다")

    architecture = ROOT / "docs" / "ARCHITECTURE.md"
    if architecture.exists():
        source = architecture.read_text(encoding="utf-8")
        for banned in ("시즌 1 = 30점", "시즌 1 의 30점"):
            if banned in source:
                errors.append(f"ARCHITECTURE.md 에 낡은 문장이 남아 있습니다: {banned!r}")
        if "60점 = 시즌 1 30 + 시즌 2 30" not in source:
            errors.append("ARCHITECTURE.md 에 현행 60점 데이터 범위 설명이 없습니다")

    readme = ROOT / "README.md"
    if readme.exists():
        source = readme.read_text(encoding="utf-8")
        for label, needle in {
            "GitHub Pages 체크": "- [x] **GitHub Pages 켜기**",
            "필수 URL 200 체크": "- [x] **필수 URL 200 확인**",
            "스크린샷 합성 도구 목록": "compose_screenshots.py",
        }.items():
            if needle not in source:
                errors.append(f"ios/README.md 누락 — {label}: {needle!r}")


# ---------------------------------------------------------------- 시즌 2 확정 라인업·공유마당 파생본·연령 등급 (2026-12-28)
# 12/28 승인(제안 1 ⓐ 시즌 2 30점 확정 + 공유마당 1,600px 파생본 / 제안 2 ⓑ 연령 등급 문서 정정 + 민감 작품 검토 가드).
# 2026-12-28 — ① docs/SEASON2_LINEUP.md(확정 30점·권리 확인표·파생본 SHA-256)와 images/gongu/<wrtSn>/full.jpg
# 5개가 사라지거나 바이트·해상도·해시가 바뀌면 실패 ② 연령 등급 문서(APP_STORE.md §9·README §6·POLICIES §7.2)에서
# 「민감 작품 목록」·「연령 등급 설문 검토 상태」가 빠지거나 옛 문구가 되살아나면 실패시킵니다.
# "누드가 있으면 13+ 강제" 같은 등급 단정이 아니라, 검토 상태·근거가 문서에 남아 있는지를 봅니다.
GONGU_LONG_SIDE_LIMIT = 1600
GONGU_DERIVED = {
    # wrtSn: 2026-12-28 생성(긴 변 1,600px·JPEG 품질 82·EXIF 제거) — images/gongu/<wrtSn>/full.jpg
    "13216448": {
        "bytes": 509980, "width": 1329, "height": 1600,
        "sha256": "41f96d6b4c8a6366f09377aad25c25ce459264639029448bd7e5e728702912ed",
    },
    "13216263": {
        "bytes": 522689, "width": 1378, "height": 1600,
        "sha256": "51e7beee85c2ca71ab27cc9f4d04800e7f1b7b4191944d55da232c994d1a9e9f",
    },
    "13364846": {
        "bytes": 321852, "width": 1600, "height": 929,
        "sha256": "99c080e3aec9399b6e9940512225127432970a2e7172238adff3db49671b3b64",
    },
    "13216329": {
        "bytes": 496385, "width": 1600, "height": 1384,
        "sha256": "a0a4d843a2a2d950491f0f7c0193fd4075345dd1611aac7f597cb7ee1733fdfb",
    },
    "13363976": {
        "bytes": 453483, "width": 1600, "height": 1096,
        "sha256": "a7e3f40a96b1407bfe4d08cfe99d3532de2a7c744338703b5389681eeae09eb4",
    },
}
SEASON1_SENSITIVE_IDS = ("met-204812", "met-191811", "met-208018")
SEASON2_SENSITIVE_IDS = ("met-436839", "met-204758", "cleveland-1946.354", "cleveland-1942.51")
# 구 문구가 되살아나면 실패 — "시즌 1 에는 누드·폭력 묘사가 없습니다", "권장 4+", "누드가 나오면 13+ 상향" 단정
AGE_RATING_BANNED = (
    "누드·폭력 묘사가 없습니다",
    "누드 묘사가 없습니다",
    "시즌 2 이후 누드가 포함된 명작을 넣는다면",
    "권장: **4+**",
    "새 체제에서 **4+**",
    "새 체제(4+/9+/13+/16+/18+)에서 **4+**",
    "**13+** 로 상향하고",
)


def jpeg_dimensions(data: bytes) -> tuple[int, int] | None:
    """JPEG SOF 마커에서 (width, height)를 읽습니다 (Pillow 없이 CI 에서도 동작)."""
    if len(data) < 4 or data[:2] != b"\xff\xd8":
        return None
    i = 2
    n = len(data)
    while i + 3 < n:
        if data[i] != 0xFF:
            i += 1
            continue
        marker = data[i + 1]
        if marker in (0xD8, 0xD9, 0x01) or 0xD0 <= marker <= 0xD7 or marker == 0xFF:
            i += 2 if marker != 0xFF else 1
            continue
        length = int.from_bytes(data[i + 2:i + 4], "big")
        if length < 2:
            return None
        if marker in (0xC0, 0xC1, 0xC2, 0xC3, 0xC5, 0xC6, 0xC7, 0xC9, 0xCA, 0xCB, 0xCD, 0xCE, 0xCF):
            if i + 9 > n:
                return None
            height = int.from_bytes(data[i + 5:i + 7], "big")
            width = int.from_bytes(data[i + 7:i + 9], "big")
            return width, height
        i += 2 + length
    return None


def jpeg_has_exif(data: bytes) -> bool:
    """APP1 Exif 세그먼트가 있는지 (파생본은 EXIF 를 모두 제거해야 합니다)."""
    return b"Exif\x00\x00" in data[:4096]


def check_season2_lineup_and_gongu_assets() -> None:
    """2026-12-28 — 시즌 2 확정 라인업 문서와 공유마당 5점 1,600px 파생본.

    · `docs/SEASON2_LINEUP.md` — 30칸(2027-01-02~01-31)·배분(회화 13·조각 7·사진 7·문학 3)·한국 14점·
      소장처(The Met 9·Cleveland 13·공유마당 5·위키문헌 3)·공유마당 5점 원본 URL·이용 조건·표기 문구·파생본 SHA-256
    · `images/gongu/<wrtSn>/full.jpg` — JPEG · 긴 변 1,600px 이하 · EXIF 없음 · 바이트/해상도/SHA-256 이 기록과 일치
    · `docs/CURATION_GUIDE.md` — Met API 함정(구 search 410 폐기 · v1.1 검색 필터 불일치 · 개별 `objects/{id}`
      응답의 `isPublicDomain` 재확인)과 공유마당 경로 규칙 `images/gongu/<wrtSn>/full.jpg`
    """
    doc = ROOT / "docs" / "SEASON2_LINEUP.md"
    if not doc.exists():
        errors.append("docs/SEASON2_LINEUP.md 가 없습니다 (시즌 2 확정 라인업·권리 확인표)")
        return
    text = doc.read_text(encoding="utf-8")
    for label, needle in {
        "확정일": "2026-12-28",
        "배분 회화 13": "회화 13",
        "배분 조각 7": "조각 7",
        "배분 사진 7": "사진 7",
        "배분 문학 3": "문학 3",
        "한국 14점": "한국 14점",
        "The Met 9": "The Met 9",
        "Cleveland 13": "Cleveland Museum of Art 13",
        "공유마당 5": "공유마당 5",
        "위키문헌 3": "한국어 위키문헌 3",
        "40자리 커밋 SHA 경로 규칙": "/yunsumin94/daily-art-data/<머지 커밋 40자리 SHA>/images/gongu/<wrtSn>/full.jpg",
        "사료 — 김시 생몰": "1524~1593",
        "사료 — 김시 관지": "萬曆甲申",
        "CC BY 4.0 요건": "creativecommons.org/licenses/by/4.0",
    }.items():
        if needle not in text:
            errors.append(f"SEASON2_LINEUP.md 누락 — {label}: {needle!r}")

    # 30칸 표의 NO.·날짜 행(NO. 31 = 2027-01-02 … NO. 60 = 2027-01-31)이 하나씩 있어야 합니다.
    for offset in range(30):
        slot_no = 31 + offset
        day_key = f"2027-01-{2 + offset:02d}"
        if f"| {slot_no} | {day_key} |" not in text:
            errors.append(f"SEASON2_LINEUP.md 라인업 표에 NO. {slot_no} · {day_key} 행이 없습니다")

    season1_ids: set[str] = set()
    dataset_path = SHARED_DIR / "daily-art.json"
    if dataset_path.exists():
        try:
            dataset = json.loads(dataset_path.read_text(encoding="utf-8"))
            # 2026-12-29 — 60점 이어붙이기 뒤에는 gongu-* 가 시즌 2(NO.31~60)에 정상적으로 있다.
            # 이 검사는 「시즌 1 접두 30점에 겹치지 않는다」만 보므로 앞 30점만 읽습니다(시즌 1 무변경 가드는 season1_guard).
            season1_ids = {item.get("artwork_id") for item in (dataset.get("artworks") or [])[:30]}
        except json.JSONDecodeError:
            pass

    for wrt_sn, expected in GONGU_DERIVED.items():
        path = ROOT.parent / "images" / "gongu" / wrt_sn / "full.jpg"
        rel = path.relative_to(ROOT.parent)
        if not path.exists():
            errors.append(f"{rel} 가 없습니다 (공유마당 wrtSn={wrt_sn} 1,600px 파생본)")
            continue
        data = path.read_bytes()
        dims = jpeg_dimensions(data)
        if dims is None:
            errors.append(f"{rel} 가 JPEG 가 아닙니다")
            continue
        width, height = dims
        if max(width, height) > GONGU_LONG_SIDE_LIMIT:
            errors.append(f"{rel} 긴 변 {max(width, height)}px — 1,600px 이하로 줄여야 합니다")
        if (width, height) != (expected["width"], expected["height"]):
            errors.append(f"{rel} 해상도 {width}×{height} 가 기록({expected['width']}×{expected['height']})과 다릅니다")
        if len(data) != expected["bytes"]:
            errors.append(f"{rel} 바이트 {len(data):,} 가 기록({expected['bytes']:,})과 다릅니다")
        digest = hashlib.sha256(data).hexdigest()
        if digest != expected["sha256"]:
            errors.append(f"{rel} SHA-256 이 기록과 다릅니다: {digest}")
        if jpeg_has_exif(data):
            errors.append(f"{rel} 에 EXIF(APP1)가 남아 있습니다")
        for needle, label in (
            (f"images/gongu/{wrt_sn}/full.jpg", "파생 경로"),
            (expected["sha256"], "파생본 SHA-256"),
            (f"{expected['bytes']:,}", "파생본 바이트"),
            (f"wrtFileImageView.do?wrtSn={wrt_sn}", "원본 URL"),
            (f"wrt/view.do?wrtSn={wrt_sn}", "등록물 페이지"),
        ):
            if needle not in text:
                errors.append(f"SEASON2_LINEUP.md 누락 — wrtSn={wrt_sn} {label}: {needle!r}")
        if f"gongu-{wrt_sn}" in season1_ids:
            errors.append(f"시즌 2 artwork_id `gongu-{wrt_sn}` 가 시즌 1 데이터에 이미 있습니다")

    for license_mark in ("CC BY 4.0", "자유이용 만료"):
        if license_mark not in text:
            errors.append(f"SEASON2_LINEUP.md 에 이용 조건 표기 누락: {license_mark!r}")

    for sensitive_id in SEASON2_SENSITIVE_IDS:
        if sensitive_id not in text:
            errors.append(f"SEASON2_LINEUP.md 라인업에 민감 작품 {sensitive_id} 가 없습니다")

    guide = ROOT / "docs" / "CURATION_GUIDE.md"
    if guide.exists():
        guide_source = guide.read_text(encoding="utf-8")
        for label, needle in {
            "Met 구 검색 410 폐기": "/public/collection/v1/search",
            "410 표기": "410",
            "v1.1 검색": "/public/collection/v1.1/search",
            "검색 필터 불일치": "isPublicDomain=false",
            "개별 objects/{id} 재확인": "개별 `objects/{id}`",
            "공유마당 경로 규칙": "images/gongu/<wrtSn>/full.jpg",
            "SEASON2_LINEUP 링크": "SEASON2_LINEUP.md",
        }.items():
            if needle not in guide_source:
                errors.append(f"CURATION_GUIDE.md 누락 — {label}: {needle!r}")


def check_age_rating_review_guard() -> None:
    """2026-12-28 — 연령 등급 문서 정정·민감 작품 검토 가드 (12/28 제안 2 ⓑ).

    "누드가 있으면 13+ 강제" 같은 등급 단정이 아니라, 실물 기준 「민감 작품 목록」과 「연령 등급 설문 검토
    상태」가 문서에서 빠지거나 옛 문구가 되살아나면 실패시킵니다. 등급은 App Store Connect 현행 설문 결과로
    정한다는 원칙과, 시즌 1 민감 작품이 실제 데이터에 있는지(문서 ↔ 데이터 대조)를 함께 봅니다.
    """
    app_store = ROOT / "APP_STORE.md"
    readme = ROOT / "README.md"
    policies = ROOT / "docs" / "POLICIES_AND_SECURITY.md"
    for path in (app_store, readme, policies):
        if not path.exists():
            errors.append(f"{path.relative_to(ROOT)} 가 없습니다 (연령 등급 문서)")
            return

    app_source = app_store.read_text(encoding="utf-8")
    start = app_source.find("## 9. 연령 등급")
    end = app_source.find("## 10.", start) if start >= 0 else -1
    if start < 0 or end < 0:
        errors.append("APP_STORE.md 에 연령 등급 절(## 9.)이 없습니다")
    else:
        section = app_source[start:end]
        for label, needle in {
            "민감 작품 목록": "민감 작품 목록",
            "연령 등급 설문 검토 상태": "연령 등급 설문 검토 상태",
            "현행 연령 등급 설문 원칙": "현행 연령 등급 설문",
            "단정 금지 원칙": "단정은 불가",
            "등급 미정 표기": "**등급: 미정",
            "보수적 교체 후보 메모": "cleveland-1959.42",
        }.items():
            if needle not in section:
                errors.append(f"APP_STORE.md §9 연령 등급 누락 — {label}: {needle!r}")
        for artwork_id in SEASON1_SENSITIVE_IDS + SEASON2_SENSITIVE_IDS:
            if f"`{artwork_id}`" not in section:
                errors.append(f"APP_STORE.md §9 민감 작품 목록에 `{artwork_id}` 가 없습니다")

        dataset_path = SHARED_DIR / "daily-art.json"
        if dataset_path.exists():
            try:
                dataset = json.loads(dataset_path.read_text(encoding="utf-8"))
            except json.JSONDecodeError:
                dataset = {}
            ids = {item.get("artwork_id") for item in dataset.get("artworks") or []}
            for artwork_id in SEASON1_SENSITIVE_IDS:
                if artwork_id not in ids:
                    errors.append(
                        f"daily-art.json 에 시즌 1 민감 작품 {artwork_id} 가 없는데 APP_STORE.md §9 가 나열합니다"
                    )

    for path, markers in (
        (readme, (
            "민감 작품 목록", "연령 등급 설문 검토 상태", "APP_STORE.md` §9",
            "현행 연령 등급 설문", "단정은 하지 않는다",
        )),
        (policies, (
            "민감 작품 목록", "연령 등급 설문 검토 상태", "APP_STORE.md` §9",
            "현행 연령 등급 설문", "단정을 하지 않고",
        )),
    ):
        source = path.read_text(encoding="utf-8")
        for needle in markers:
            if needle not in source:
                errors.append(f"{path.relative_to(ROOT)} 연령 등급 정정 누락 — {needle!r}")

    for path in (app_store, readme, policies):
        source = path.read_text(encoding="utf-8")
        for banned in AGE_RATING_BANNED:
            if banned in source:
                errors.append(f"{path.relative_to(ROOT)}: 연령 등급 옛 문구가 남아 있습니다 — {banned!r}")


def check_season_tooling() -> None:
    """2027-01-01 제안 1 ⓐ — 시즌 2 무변경 가드 확장 · 범용 빌더 `build_season.py` · 시즌 3 준비 문서.

    · `ios/tools/season1_guard.py` 에 시즌 2 앵커(`SEASON2_ARTWORKS_SHA256` dd6a4426…4f61,
      `artworks[30:60]` · 2027-01-02 ~ 2027-01-31)와 `check_season2_preserved`·`check_all_seasons_preserved` 가 있어야 합니다.
    · `ios/tools/build_season.py` — 시즌 3 이후 `--season`·`--start`·`--end`/`--days`(28일·30일 모두)·`--out`·`--dry-run` 을
      받는 범용 빌더가 있어야 하고, 문법 검사(compile)를 통과해야 합니다. `build_season2.py` 는 시즌 2 전용 그대로 둡니다.
    · `ios/docs/CURATION_GUIDE.md` 에 시즌 3 길이 선택지(28일 vs 30일)·1 MiB 용량 전망·2/1 만료 전 준비 체크리스트가 있어야 합니다.
    """
    guard = ROOT / "tools" / "season1_guard.py"
    if not guard.exists():
        errors.append("tools/season1_guard.py 가 없습니다 (시즌 1·2 무변경 가드)")
    else:
        source = guard.read_text(encoding="utf-8")
        try:
            compile(source, str(guard), "exec")
        except SyntaxError as exc:
            errors.append(f"season1_guard.py 문법 오류: {exc}")
        for label, needle in {
            "시즌 2 배열 앵커": 'SEASON2_ARTWORKS_SHA256 = "dd6a44265b08dffb51a55076938683749f5413efa98ed9c62cf3e38b14fd4f61"',
            "시즌 2 구간 시작 인덱스": "SEASON2_START_INDEX = 30",
            "시즌 2 시작일": 'SEASON2_RANGE_START = "2027-01-02"',
            "시즌 2 마지막 날": 'SEASON2_RANGE_END = "2027-01-31"',
            "시즌 2 검사 함수": "def check_season2_preserved",
            "전체 시즌 검사 함수": "def check_all_seasons_preserved",
            "시즌 2 변이 자기 검사": "시즌 2 NO.31 title 1글자",
        }.items():
            if needle not in source:
                errors.append(f"season1_guard.py 누락 — {label}: {needle!r}")

    builder = ROOT / "tools" / "build_season.py"
    if not builder.exists():
        errors.append("tools/build_season.py 가 없습니다 (시즌 3 이후 범용 빌더)")
    else:
        source = builder.read_text(encoding="utf-8")
        try:
            compile(source, str(builder), "exec")
        except SyntaxError as exc:
            errors.append(f"build_season.py 문법 오류: {exc}")
        for label, needle in {
            "--season 인자": '"--season"',
            "--start 인자": '"--start"',
            "--end 인자": '"--end"',
            "--days 인자": '"--days"',
            "--out 인자": '"--out"',
            "--dry-run 인자": '"--dry-run"',
            "드라이런 고정 기준일 임시 보정": "DATA_COVERAGE_END",
        }.items():
            if needle not in source:
                errors.append(f"build_season.py 누락 — {label}: {needle!r}")

    guide = ROOT / "docs" / "CURATION_GUIDE.md"
    if guide.exists():
        source = guide.read_text(encoding="utf-8")
        for label, needle in {
            "시즌 3 시작일": "2027-02-01",
            "28일 선택지": "28일",
            "30일 선택지": "30일",
            "28일 범위": "2027-02-28",
            "30일 범위": "2027-03-02",
            "용량 전망": "1 MiB",
            "시즌 8 용량 벽": "시즌 8",
            "2/1 만료 전 준비 체크리스트": "만료 전 준비 체크리스트",
            "범용 빌더 안내": "build_season.py",
        }.items():
            if needle not in source:
                errors.append(f"CURATION_GUIDE.md 시즌 3 준비 누락 — {label}: {needle!r}")


def check_tree_sitter() -> None:
    """가능하면 실제 Swift 문법 트리로 파싱해 ERROR 노드가 없는지 확인합니다."""
    try:
        import tree_sitter
        import tree_sitter_swift
    except ImportError:
        warnings.append("tree-sitter(swift) 가 없어 문법 트리 검사를 건너뜁니다")
        return

    parser = tree_sitter.Parser(tree_sitter.Language(tree_sitter_swift.language()))
    for paths in swift_files().values():
        for path in paths:
            source = path.read_bytes()
            tree = parser.parse(source)
            found: list[str] = []

            def walk(node: object) -> None:
                node_type = node.type  # type: ignore[attr-defined]
                if node_type == "ERROR" or node.is_missing:  # type: ignore[attr-defined]
                    row, column = node.start_point  # type: ignore[attr-defined]
                    found.append(f"{row + 1}:{column + 1}")
                for child in node.children:  # type: ignore[attr-defined]
                    walk(child)

            walk(tree.root_node)
            if found:
                errors.append(f"{path.relative_to(ROOT)}: Swift 문법 오류 {', '.join(found[:5])}")


def check_privacy_manifests() -> None:
    """개인정보 수집 없음 + UserDefaults 필수 사유(CA92.1) 선언."""
    import plistlib

    for label, folder in (("앱", APP_DIR), ("위젯", WIDGET_DIR)):
        path = folder / "PrivacyInfo.xcprivacy"
        if not path.exists():
            errors.append(f"{label} 타깃 PrivacyInfo.xcprivacy 가 없습니다")
            continue
        try:
            data = plistlib.loads(path.read_bytes())
        except Exception as exc:  # noqa: BLE001 - plist 형식 오류를 그대로 보고
            errors.append(f"{label} PrivacyInfo.xcprivacy 파싱 실패: {exc}")
            continue
        if data.get("NSPrivacyTracking") is not False:
            errors.append(f"{label} PrivacyInfo NSPrivacyTracking 이 false 가 아닙니다")
        if data.get("NSPrivacyCollectedDataTypes"):
            errors.append(f"{label} PrivacyInfo 에 수집 데이터가 선언되어 있습니다")
        reasons = []
        for item in data.get("NSPrivacyAccessedAPITypes") or []:
            if item.get("NSPrivacyAccessedAPIType") == "NSPrivacyAccessedAPICategoryUserDefaults":
                reasons = item.get("NSPrivacyAccessedAPITypeReasons") or []
        if "CA92.1" not in reasons:
            errors.append(f"{label} PrivacyInfo 에 UserDefaults 사유 CA92.1 이 없습니다")


def check_app_icon() -> None:
    """App Store 필수 아이콘 — 1024×1024, 알파 없는 RGB PNG + 카탈로그 연결."""
    catalog = APP_DIR / "Assets.xcassets"
    icon_set = catalog / "AppIcon.appiconset"
    contents = icon_set / "Contents.json"
    png = icon_set / "AppIcon-1024.png"

    if not (catalog / "Contents.json").exists():
        errors.append("Assets.xcassets/Contents.json 이 없습니다")
    if not contents.exists():
        errors.append("AppIcon.appiconset/Contents.json 이 없습니다")
        return

    try:
        info = json.loads(contents.read_text(encoding="utf-8"))
    except json.JSONDecodeError as exc:
        errors.append(f"AppIcon Contents.json 파싱 실패: {exc}")
        return

    images = info.get("images") or []
    filenames = [entry.get("filename") for entry in images]
    if "AppIcon-1024.png" not in filenames:
        errors.append("AppIcon Contents.json 에 AppIcon-1024.png 가 없습니다")
    for entry in images:
        if entry.get("size") != "1024x1024":
            errors.append(f"AppIcon size 가 1024x1024 가 아닙니다: {entry.get('size')!r}")
        if entry.get("idiom") != "universal":
            errors.append(f"AppIcon idiom 이 universal 이 아닙니다: {entry.get('idiom')!r}")

    if not png.exists():
        errors.append("AppIcon-1024.png 가 없습니다")
        return

    data = png.read_bytes()
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        errors.append("AppIcon-1024.png 가 PNG 가 아닙니다")
        return
    if data[12:16] != b"IHDR":
        errors.append("AppIcon-1024.png IHDR 를 읽을 수 없습니다")
        return

    width = int.from_bytes(data[16:20], "big")
    height = int.from_bytes(data[20:24], "big")
    bit_depth = data[24]
    color_type = data[25]
    if (width, height) != (1024, 1024):
        errors.append(f"AppIcon-1024.png 크기가 {width}×{height} 입니다")
    if bit_depth != 8:
        errors.append(f"AppIcon-1024.png bit depth {bit_depth} (8 기대)")
    if color_type == 6:
        errors.append("AppIcon-1024.png 에 알파 채널이 있습니다 (color type 6)")
    elif color_type not in (0, 2):
        errors.append(f"AppIcon-1024.png 색 형식이 RGB/그레이스케일이 아닙니다 (color type {color_type})")

    project = ROOT / "project.yml"
    if project.exists():
        text = project.read_text(encoding="utf-8")
        if "ASSETCATALOG_COMPILER_APPICON_NAME: AppIcon" not in text:
            errors.append("project.yml 에 ASSETCATALOG_COMPILER_APPICON_NAME: AppIcon 이 없습니다")

    generator = ROOT / "tools" / "make_appicon.py"
    if not generator.exists():
        warnings.append("tools/make_appicon.py 가 없어 아이콘 재생성이 어렵습니다")


def check_hardening() -> None:
    """P0 네트워크·페이로드 경계가 코드에 그대로 남아 있는지 (2026-12-13 강화).

    · Swift 소스에 평문 `http://`, ATS 예외, 토큰 패턴이 없는지
    · 수집 경계(`RemoteFetchPolicy`·`ImageFetchPolicy`·`URLLinkPolicy`)가 실제로 쓰이는지
    · docs 두 페이지에 스크립트·인라인 핸들러가 없고 CSP·referrer 메타가 있는지
    """
    token_patterns = (
        (r"ghp_[A-Za-z0-9]{10,}", "GitHub PAT"),
        (r"github_pat_", "GitHub fine-grained PAT"),
        (r"\bAKIA[0-9A-Z]{16}\b", "AWS access key"),
        (r"\bsk-[A-Za-z0-9]{16,}", "API secret key"),
        (r"\bxox[abprs]-[A-Za-z0-9-]{10,}", "Slack token"),
        (r"-----BEGIN [A-Z ]*PRIVATE KEY-----", "PEM 개인키"),
    )

    for paths in swift_files().values():
        for path in paths:
            source = path.read_text(encoding="utf-8")
            rel = path.relative_to(ROOT)
            if "http://" in source:
                errors.append(f"{rel}: 평문 http:// 리터럴이 있습니다")
            if "NSAllowsArbitraryLoads" in source or "NSExceptionDomains" in source:
                errors.append(f"{rel}: ATS 예외 키가 있습니다")
            for pattern, label in token_patterns:
                if re.search(pattern, source):
                    errors.append(f"{rel}: 토큰으로 보이는 문자열({label})")

    project = ROOT / "project.yml"
    if project.exists():
        project_source = project.read_text(encoding="utf-8")
        for key in ("http://", "NSAllowsArbitraryLoads", "NSExceptionDomains"):
            if key in project_source:
                errors.append(f"project.yml 에 {key} 가 있습니다")

    # 단일 정책 함수를 거치는지 (진입점 회귀 방지)
    required_code = {
        SHARED_DIR / "Models.swift": [
            "enum URLLinkPolicy",
            "static func safeHTTPS",
            "var candidateURLs",
        ],
        SHARED_DIR / "RemoteFetcher.swift": [
            "enum RemoteFetchPolicy",
            "allowedHosts",
            "maxDatasetBytes",
            "bytes(for:",
            "expectedContentLength",
        ],
        SHARED_DIR / "ArtworkStore.swift": [
            "isExcludedFromBackup",
            "completeFileProtectionUntilFirstUserAuthentication",
            "DatasetValidator.decodeAndValidate",
        ],
        APP_DIR / "ArtworkImageView.swift": [
            "enum ImageFetchPolicy",
            "CGImageSourceCreateThumbnailAtIndex",
            "kCGImagePropertyPixelWidth",
            "URLLinkPolicy.safeImageURL",
        ],
        APP_DIR / "ContentView.swift": [
            "URLLinkPolicy.safeHTTPS(reference.url)",
        ],
    }
    for path, needles in required_code.items():
        if not path.exists():
            errors.append(f"{path.relative_to(ROOT)} 가 없습니다")
            continue
        source = path.read_text(encoding="utf-8")
        for needle in needles:
            if needle not in source:
                errors.append(f"{path.relative_to(ROOT)}: 강화 코드 누락 — {needle}")

    content = APP_DIR / "ContentView.swift"
    if content.exists() and re.search(r"URL\(string:\s*reference\.url\)", content.read_text(encoding="utf-8")):
        errors.append("ContentView.swift: references 를 URLLinkPolicy 없이 URL 로 만들고 있습니다")

    docs = ROOT.parent / "docs"
    for name in ("index.html", "privacy.html"):
        path = docs / name
        if not path.exists():
            continue
        source = path.read_text(encoding="utf-8")
        lowered = source.lower()
        if "<script" in lowered:
            errors.append(f"docs/{name} 에 <script 가 있습니다")
        if re.search(r"\son[a-z]{3,}\s*=", lowered):
            errors.append(f"docs/{name} 에 인라인 이벤트 핸들러가 있습니다")
        if "http-equiv=\"content-security-policy\"" not in lowered:
            errors.append(f"docs/{name} 에 CSP meta 가 없습니다")
        elif "default-src 'none'" not in lowered:
            errors.append(f"docs/{name} 의 CSP 가 default-src 'none' 이 아닙니다")
        if 'name="referrer"' not in lowered:
            errors.append(f"docs/{name} 에 referrer 정책 meta 가 없습니다")


def check_signing() -> None:
    """P2 무결성 — 데이터셋 서명이 앱 공개키로 실제 검증되는지 + 개인키 0건.

    · `Shared/DatasetSignature.swift` 에 Ed25519(CryptoKit) 검증과 공개키가 있는지
    · 저장소 루트 `daily-art.json.sig` 가 그 공개키로 `daily-art.json` 원문을 검증하는지
      (cryptography 가 있을 때 실제 서명 검증, 없으면 경고 후 형식만)
    · RemoteFetcher 가 서명을 함께 받아 검증·롤백 방어를 하고, ArtworkStore 가 기준선을 주는지
    · 저장소 어디에도 개인키(PEM·`*.key`·`private_key` 필드)가 없는지
    """
    SIG_BYTES = 64
    MAX_SIG_FILE_BYTES = 512

    swift_path = SHARED_DIR / "DatasetSignature.swift"
    if not swift_path.exists():
        errors.append("Shared/DatasetSignature.swift 가 없습니다 (P2 서명 검증)")
        return
    swift_source = swift_path.read_text(encoding="utf-8")
    for label, needle in {
        "Ed25519 공개키": "Curve25519.Signing.PublicKey",
        "서명 검증": "isValidSignature",
        "내장 공개키": "static let publicKeyBase64",
        "서명 길이": "signatureByteCount",
        "서명 파일 상한": "maxSignatureFileBytes",
    }.items():
        if needle not in swift_source:
            errors.append(f"DatasetSignature.swift 누락 — {label}")

    match = re.search(r'publicKeyBase64\s*=\s*"([A-Za-z0-9+/=]+)"', swift_source)
    public_raw: bytes | None = None
    if not match:
        errors.append("DatasetSignature.swift 에 publicKeyBase64 값이 없습니다")
    else:
        try:
            public_raw = base64.b64decode(match.group(1), validate=True)
        except binascii.Error:
            errors.append("DatasetSignature.swift 의 publicKeyBase64 가 base64 가 아닙니다")
        else:
            if len(public_raw) != 32:
                errors.append(f"DatasetSignature.swift 공개키 길이 {len(public_raw)} bytes (32 기대)")
                public_raw = None

    data_path = ROOT.parent / "daily-art.json"
    sig_path = ROOT.parent / "daily-art.json.sig"
    if not sig_path.exists():
        errors.append("daily-art.json.sig 가 없습니다 (서명 없는 데이터셋은 앱이 받지 않습니다)")
    elif not data_path.exists():
        errors.append("루트 daily-art.json 이 없습니다")
    else:
        raw_sig_file = sig_path.read_bytes()
        if len(raw_sig_file) > MAX_SIG_FILE_BYTES:
            errors.append(f"daily-art.json.sig 가 상한({MAX_SIG_FILE_BYTES} bytes)을 넘습니다")
        try:
            signature = base64.b64decode(b"".join(raw_sig_file.split()).decode("ascii"), validate=True)
        except (binascii.Error, UnicodeDecodeError):
            errors.append("daily-art.json.sig 가 base64 한 줄이 아닙니다")
            signature = b""
        if signature and len(signature) != SIG_BYTES:
            errors.append(f"daily-art.json.sig 의 서명 길이 {len(signature)} bytes ({SIG_BYTES} 기대)")

        payload = data_path.read_bytes()
        if signature and len(signature) == SIG_BYTES and public_raw:
            try:
                from cryptography.exceptions import InvalidSignature
                from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PublicKey
            except ImportError:
                warnings.append("cryptography 가 없어 daily-art.json.sig 실제 검증을 건너뜁니다")
            else:
                try:
                    Ed25519PublicKey.from_public_bytes(public_raw).verify(signature, payload)
                except InvalidSignature:
                    errors.append(
                        "daily-art.json.sig 가 앱 공개키로 검증되지 않습니다 "
                        "(데이터를 고쳤다면 `python3 ios/tools/sign_dataset.py sign` 으로 다시 서명하세요)"
                    )

        bundle = SHARED_DIR / "daily-art.json"
        if bundle.exists() and bundle.read_bytes() != payload:
            errors.append("ios/Shared/daily-art.json 이 서명된 루트 daily-art.json 과 다릅니다")

    fetcher = SHARED_DIR / "RemoteFetcher.swift"
    if fetcher.exists():
        source = fetcher.read_text(encoding="utf-8")
        for label, needle in {
            "서명 확장자": "signatureExtension",
            "서명 상한": "maxSignatureBytes",
            "서명 함께 받기": "appendingPathExtension(RemoteFetchPolicy.signatureExtension)",
            "서명 검증": "DatasetSignature.verify(payload: payload, signatureFile: signatureFile)",
            "서명 필수(404 거부)": "signature_missing",
            "롤백 거부": "case .rollback:",
            "롤백 사유": '"rollback"',
        }.items():
            if needle not in source:
                errors.append(f"RemoteFetcher.swift: P2 서명/롤백 코드 누락 — {label}")

    store = SHARED_DIR / "ArtworkStore.swift"
    if store.exists():
        source = store.read_text(encoding="utf-8")
        for label, needle in {
            "기준선 형": "struct GeneratedAtBaseline",
            "기준선 함수": "static func generatedAtBaseline",
        }.items():
            if needle not in source:
                errors.append(f"ArtworkStore.swift: 롤백 기준선 누락 — {label}")

    # 로컬 검증(rollback 판정)이 RemoteFetcher 로 들어가는지
    if fetcher.exists() and "DatasetValidator.freshness(" not in fetcher.read_text(encoding="utf-8"):
        errors.append("RemoteFetcher.swift 가 DatasetValidator.freshness 를 쓰지 않습니다 (롤백 방지)")

    check_no_private_keys()


def repo_files() -> list[pathlib.Path]:
    """저장소 안 파일 목록 (.git·생성물 제외)."""
    repo = ROOT.parent
    skip_dirs = {".git", "DerivedData", "build", ".icon-preview", "node_modules"}
    out: list[pathlib.Path] = []
    for path in repo.rglob("*"):
        if not path.is_file():
            continue
        if any(part in skip_dirs for part in path.relative_to(repo).parts):
            continue
        out.append(path)
    return out


def check_no_private_keys() -> None:
    """공개 저장소 — 개인키·PEM·키 파일이 하나도 없어야 합니다 (P2 절대 규칙)."""
    private_suffixes = {".key", ".pem", ".p8", ".p12", ".pfx", ".jks", ".keystore"}
    pem_pattern = re.compile(r"-----BEGIN [A-Z0-9 ]*PRIVATE KEY-----")
    for path in repo_files():
        rel = path.relative_to(ROOT.parent)
        if path.suffix.lower() in private_suffixes:
            errors.append(f"{rel}: 개인키로 보이는 파일 확장자({path.suffix})")
            continue
        if path.name in {".env", ".env.local"}:
            errors.append(f"{rel}: 비밀값 파일이 저장소에 있습니다")
            continue
        try:
            text = path.read_text(encoding="utf-8")
        except (UnicodeDecodeError, OSError):
            continue
        if pem_pattern.search(text):
            errors.append(f"{rel}: PEM 개인키 블록이 있습니다")
        if re.search(r'"private_key"\s*:', text) or re.search(r"private_key\s*=", text):
            errors.append(f"{rel}: private_key 값이 있습니다")

    # 키 파일·키 디렉터리는 gitignore 로도 막아 둡니다.
    ignore_files = [ROOT.parent / ".gitignore", ROOT / ".gitignore"]
    ignore_text = "\n".join(path.read_text(encoding="utf-8") for path in ignore_files if path.exists())
    for pattern in ("*.key", "*.pem", ".keys/"):
        if pattern not in ignore_text:
            warnings.append(f".gitignore 에 {pattern} 가 없습니다 (개인키 사고 예방)")


def check_test_target() -> None:
    """단위 테스트 타깃 — 파일 문법·서명 픽스처 동기화 (2026-12-13 CI)

    테스트 파일은 앱/위젯/공용 타깃과 달리 `http://`·`file:` 같은 **보안 검사용 리터럴**을
    일부러 담습니다(`URLLinkPolicy`·`RemoteFetchPolicy` 가 거부하는지 확인하는 용도).
    그래서 `check_hardening` 의 `http://` 금지 대상에서는 뺐고, 대신 문법(괄호·import·
    tree-sitter)과 서명 픽스처 동기화를 검사합니다.
    """
    if not TESTS_DIR.exists():
        errors.append("DailyMasterpieceTests/ 가 없습니다 (xcodebuild test 타깃)")
        return

    swift_paths = sorted(TESTS_DIR.rglob("*.swift"))
    if not swift_paths:
        errors.append("DailyMasterpieceTests/ 에 Swift 테스트 파일이 없습니다")
    for path in swift_paths:
        check_balance(path)
        check_imports(path)

    # 테스트가 앱 공개키로 "커밋된 서명"을 검증하므로, 픽스처는 루트 서명 파일과 같은 바이트이어야 합니다.
    fixture = TESTS_DIR / "Fixtures" / "daily-art.json.sig"
    root_signature = ROOT.parent / "daily-art.json.sig"
    if not fixture.exists():
        errors.append("DailyMasterpieceTests/Fixtures/daily-art.json.sig 가 없습니다 (서명 검증 픽스처)")
    elif root_signature.exists() and fixture.read_bytes() != root_signature.read_bytes():
        errors.append(
            "테스트 픽스처 Fixtures/daily-art.json.sig 가 루트 daily-art.json.sig 와 다릅니다 "
            "(데이터를 다시 서명했으면 픽스처도 복사하세요:"
            " cp daily-art.json.sig ios/DailyMasterpieceTests/Fixtures/)"
        )

    # CI 파일은 데이터 무결성이 아니므로 '경고'로만 알립니다
    # (저장소 설정에 따라 워크플로우 파일은 관리자만 커밋할 수 있습니다).
    workflow = ROOT.parent / ".github" / "workflows" / "ios-ci.yml"
    if not workflow.exists():
        warnings.append(".github/workflows/ios-ci.yml 이 없습니다 (PR 마다 도는 CI)")
    destination = ROOT / "tools" / "ci_destination.py"
    if not destination.exists():
        warnings.append("tools/ci_destination.py 가 없습니다 (CI 의 가용 시뮬레이터 자동 선택)")

    # 테스트도 실제 Swift 문법으로 파싱되는지 (xcodebuild 를 돌리기 전에 걸러냅니다).
    try:
        import tree_sitter
        import tree_sitter_swift
    except ImportError:
        warnings.append("tree-sitter(swift) 가 없어 테스트 파일 문법 트리 검사를 건너뜁니다")
        return

    parser = tree_sitter.Parser(tree_sitter.Language(tree_sitter_swift.language()))
    for path in swift_paths:
        tree = parser.parse(path.read_bytes())
        found: list[str] = []
        stack = [tree.root_node]
        while stack:
            node = stack.pop()
            if node.type == "ERROR" or node.is_missing:
                row, column = node.start_point
                found.append(f"{row + 1}:{column + 1}")
            stack.extend(node.children)
        if found:
            errors.append(f"{path.relative_to(ROOT)}: Swift 문법 오류 {', '.join(sorted(found)[:5])}")


def main() -> int:
    files = swift_files()
    if not files["app"] or not files["widget"] or not files["shared"]:
        errors.append("Swift 소스가 한쪽 타깃에 없습니다")

    for paths in files.values():
        for path in paths:
            check_balance(path)
            check_imports(path)

    check_target_boundaries(files)
    check_main(files)
    check_dataset()
    check_season1_preserved()
    check_image_hosts()
    check_image_redirect_guard()
    check_image_recovery_and_literature_copy()
    check_hardening()
    check_signing()
    check_project_yml()
    check_constants()
    check_widget_design()
    check_opened_widget_preview()
    check_app_screens()
    check_info_sheet()
    check_accessibility()
    check_sharing_and_widget_voiceover()
    check_nonlit_share_and_past_room_paging()
    check_pages()
    check_screenshots_and_store_copy()
    check_season2_lineup_and_gongu_assets()
    check_season_tooling()
    check_age_rating_review_guard()
    check_app_icon()
    check_privacy_manifests()
    check_tree_sitter()
    check_test_target()

    total_swift = sum(len(paths) for paths in files.values())
    print(f"Swift 파일 {total_swift}개 검사")
    print(f"데이터 만료일(고정 기준일): {DATA_COVERAGE_END} — 다음 시즌 갱신 절차 docs/CURATION_GUIDE.md §3.4")
    for label, items in [("app", files["app"]), ("widget", files["widget"]), ("shared", files["shared"])]:
        print(f"  [{label}] " + ", ".join(path.name for path in items))
    if TESTS_DIR.exists():
        test_names = [path.name for path in sorted(TESTS_DIR.rglob("*.swift"))]
        print(f"  [tests] " + ", ".join(test_names))

    if warnings:
        print("\n경고")
        for warning in warnings:
            print(f"  - {warning}")

    if errors:
        print("\n실패")
        for error in errors:
            print(f"  - {error}")
        return 1

    print("\nOK — 정적 검증 통과")
    return 0


if __name__ == "__main__":
    sys.exit(main())
