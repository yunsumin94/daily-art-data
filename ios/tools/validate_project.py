#!/usr/bin/env python3
"""ios 정적 검증 (Linux 에서 Swift 컴파일러 없이 할 수 있는 범위)

1. 모든 Swift 파일의 괄호 균형 (문자열·주석은 건너뛰는 간이 렉서)
2. import 위치·중복, 타깃 경계(공용 코드가 앱 전용 타입을 쓰지 않는지)
3. daily-art.json 파싱 + 스키마 1.0 필드·타입 확인
4. project.yml YAML 유효성 + 타깃·App Group·딥링크 확인
5. 확정 카피·팔레트·딥링크·알림 상수가 코드에 실제로 있는지
6. @main 이 타깃당 하나인지

실행: 저장소 루트에서 python3 ios/tools/validate_project.py (또는 ios/ 안에서 python3 tools/validate_project.py)
"""

from __future__ import annotations

import json
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent

APP_DIR = ROOT / "DailyMasterpieceApp"
WIDGET_DIR = ROOT / "DailyMasterpieceWidget"
SHARED_DIR = ROOT / "Shared"

errors: list[str] = []
warnings: list[str] = []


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
        "PaperReveal",
        "ArtworkLightbox",
        "ArtworkImageView",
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
SWIFT_ART_KEYS = {
    "schedule", "artwork_id", "genre", "title", "creator", "date_start", "date_end",
    "date_display", "media", "source", "image", "story", "extras",
}
SWIFT_EXTRA_KEYS = {
    "schema_version", "original_title", "medium_ko", "technique", "dimensions",
    "credit_line", "museum", "gallery", "location", "style", "accent_color",
    "background_color", "dominant_color", "focal_point", "genre_label", "translator",
    "text_excerpt", "text_note", "translation_excerpt", "source_edition", "verification",
}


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

    artworks = dataset.get("artworks") or []
    if len(artworks) != 30:
        warnings.append(f"작품 수 {len(artworks)} (시즌 1 은 30점)")

    days = set()
    for index, item in enumerate(artworks):
        missing = SWIFT_ART_KEYS - set(item)
        if missing:
            errors.append(f"artworks[{index}] 키 누락: {sorted(missing)}")
        day = (item.get("schedule") or {}).get("day", "")
        if not re.fullmatch(r"\d{4}-\d{2}-\d{2}", day):
            errors.append(f"artworks[{index}] schedule.day 형식 오류: {day!r}")
        if day in days:
            errors.append(f"schedule.day 중복: {day}")
        days.add(day)
        if item.get("genre") not in {"painting", "photo", "sculpture", "literature"}:
            errors.append(f"artworks[{index}] genre 값 오류: {item.get('genre')!r}")
        if not isinstance(item.get("date_start"), int) or not isinstance(item.get("date_end"), int):
            errors.append(f"artworks[{index}] date_start/date_end 가 정수가 아닙니다")
        story = item.get("story") or {}
        if len(story.get("body", "")) < 20:
            errors.append(f"artworks[{index}] story.body 가 너무 짧습니다")
        image = item.get("image")
        if image is not None and not (image.get("full") or image.get("thumbnail")):
            errors.append(f"artworks[{index}] image 에 full/thumbnail 이 없습니다")
        extras = item.get("extras") or {}
        unknown = set(extras) - SWIFT_EXTRA_KEYS
        if unknown:
            warnings.append(f"artworks[{index}] extras 미지원 키(무시됨): {sorted(unknown)}")
        if extras.get("focal_point") is not None and not isinstance(extras["focal_point"], list):
            errors.append(f"artworks[{index}] extras.focal_point 타입 오류")

    if not dataset.get("range", {}).get("start") or not dataset.get("range", {}).get("end"):
        errors.append("daily-art.json range.start/end 가 비었습니다")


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
        "시즌 종료 문구": "시즌 1의 마지막 작품이에요 · 지난 전시실에서 다시 만나요",
    }
    for label, needle in required.items():
        if needle not in code:
            errors.append(f"필수 문구/상수 누락 — {label}: {needle!r}")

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
    # 위젯은 작품 이미지를 그리지 않습니다(봉투 톤).
    if "ArtworkImageView" in source or "entry.title" in source:
        errors.append("위젯에 작품 이미지/제목이 들어갔습니다 (봉투 톤 위반)")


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
    }.items():
        if needle not in source:
            errors.append(f"ContentView 누락 — {label}")

    reveal = APP_DIR / "PaperRevealView.swift"
    if not reveal.exists():
        errors.append("PaperRevealView.swift 가 없습니다")
        return
    reveal_source = reveal.read_text(encoding="utf-8")
    for label, needle in {
        "rotation3DEffect": "rotation3DEffect",
        "spring": ".spring(",
        "4면 플랩": "FlapTriangle",
        "다시 접기": "다시 접기",
        "탭 안내": "탭해서 열어 보세요",
    }.items():
        if needle not in reveal_source:
            errors.append(f"PaperReveal 누락 — {label}")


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
    check_project_yml()
    check_constants()
    check_widget_design()
    check_app_screens()

    total_swift = sum(len(paths) for paths in files.values())
    print(f"Swift 파일 {total_swift}개 검사")
    for label, items in [("app", files["app"]), ("widget", files["widget"]), ("shared", files["shared"])]:
        print(f"  [{label}] " + ", ".join(path.name for path in items))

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
