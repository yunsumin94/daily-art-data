#!/usr/bin/env python3
"""하루 한 점 — App Store 스크린샷 6장 합성기 (2026-12-31 제안 2 ⓐ)

`ios/APP_STORE.md` §7.5 합성 규격대로, 시뮬레이터에서 캡처한 화면(6장)의 위쪽 헤드라인 밴드만
합성해 App Store Connect 업로드용 스크린샷을 만듭니다.

  · 6.9형 1320 × 2868 px — 배경 #EDE8DE 전면 · 헤드라인 밴드 위에서 430 px · 좌우 여백 60 px
    · 헤드라인 AppleMyungjo 88 px · 자간 +2 · 잉크색 #1C1B18 · 가운데 정렬
    · 기기 화면 폭 1188 px(90%) · x = 66 · y = 470 · 아래는 캔버스 밖으로 잘림
  · 6.5형 1242 × 2688 px — 밴드 400 · 여백 56 · 헤드라인 82 px · 화면 폭 1118 · x = 62 · y = 440
  · 글자는 위쪽 밴드에만 넣고 앱 화면 위에는 아무것도 덮지 않습니다(§7.5).
  · 알파 채널 없는 RGB PNG 로 저장합니다.

입력 — `--input` 폴더의 PNG 6장(이름순, 보통 `shot1.png` … `shot6.png`). 화면 캡처 원본은
6.9형 iPhone 시뮬레이터(1320 × 2868)에서 9:41 고정·라이트 모드로 찍은 것이어야 합니다(§7.1·§7.3).
출력 — `--out` 폴더에 `screenshot-6.9-1.png` … `screenshot-6.9-6.png` (6장).

실행 (저장소 루트에서):
    python3 ios/tools/compose_screenshots.py --input ~/Desktop/raw --out ~/Desktop/final --size 6.9
    python3 ios/tools/compose_screenshots.py --verify ~/Desktop/final --size 6.9   # §7.6 자동 점검
    python3 ios/tools/compose_screenshots.py --self-test                          # 더미 6장으로 전체 검증

헤드라인 기본값은 `APP_STORE.md` §7.2 표 그대로입니다 — 바꾸려면 `--headline 3="첫 줄⏎둘째 줄"`
(1부터 세는 번호, `⏎` 는 줄바꿈). 글꼴은 macOS 의 AppleMyungjo 를 먼저 찾고, 없으면(헬퍼·CI 의
Linux) 한글 세리프 대체 글꼴(Noto Serif CJK KR 등)을 씁니다 — `--font PATH` 로 직접 지정할 수도
있습니다. 글꼴을 하나도 찾지 못하면 기본 글꼴로 그리되 한글이 네모로 보일 수 있다고 알립니다.
`--self-test` 는 임시 폴더에서만 돌고 저장소에 파일을 남기지 않습니다.
"""

from __future__ import annotations

import argparse
import os
import sys
import tempfile
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

# ---------------------------------------------------------------- 규격 (APP_STORE.md §7.5)

BACKGROUND = (0xED, 0xE8, 0xDE)   # #EDE8DE — PaperBackground 중간 톤
INK = (0x1C, 0x1B, 0x18)          # #1C1B18 — 헤드라인 잉크색

THEMES: dict[str, dict[str, int | tuple[int, int]]] = {
    # 6.9형 (필수 슬롯 — iPhone 16 Pro Max)
    "6.9": {
        "canvas_w": 1320,
        "canvas_h": 2868,
        "band": 430,
        "margin": 60,
        "font_size": 88,
        "tracking": 2,
        "screen_w": 1188,   # 1320 의 90%
        "screen_x": 66,
        "screen_y": 470,
    },
    # 6.5형 (보조 슬롯)
    "6.5": {
        "canvas_w": 1242,
        "canvas_h": 2688,
        "band": 400,
        "margin": 56,
        "font_size": 82,
        "tracking": 2,
        "screen_w": 1118,
        "screen_x": 62,
        "screen_y": 440,
    },
}

EXPECTED_SHOTS = 6
LINE_BREAK = "⏎"
LINE_SPACING = 1.30   # 줄 높이 = 글자 크기 × 1.30

# APP_STORE.md §7.2 6장 구성 · 헤드라인 카피 (⏎ = 이미지 안 줄바꿈)
HEADLINES = [
    "매일 한 점,⏎작품과 이야기를 만나요",
    "카드 한 장을 넘기면,⏎오늘의 작품이 도착해요",
    "액자 속 명작과,⏎1분의 이야기",
    "지나간 날의 작품도,⏎다시 꺼내 봐요",
    "마음에 든 작품은⏎내 서랍에",
    "뽑은 뒤에도,⏎위젯에서 다시 만나요",
]

# 글꼴 후보 — 앞에서부터 처음 있는 것을 씁니다.
FONT_CANDIDATES = [
    # macOS — AppleMyungjo (Apple 기본 명조체)
    "/System/Library/Fonts/Supplemental/AppleMyungjo.ttc",
    "/System/Library/Fonts/AppleMyungjo.ttc",
    "/Library/Fonts/AppleMyungjo.ttc",
    # Linux 대체 — 한글 명조 계열
    "/usr/share/fonts/opentype/noto/NotoSerifCJK-Regular.ttc",
    "/usr/share/fonts/truetype/noto/NotoSerifCJK-Regular.ttc",
    "/usr/share/fonts/noto-cjk/NotoSerifCJK-Regular.ttc",
    "/usr/share/fonts/pickle-hwp/NotoSerifCJKkr-Regular.otf",
    "/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc",
    "/usr/share/fonts/truetype/nanum/NanumMyeongjo.ttf",
    "/usr/share/fonts/truetype/nanum/NanumMyeongjoBold.ttf",
]
# 홈·작업 폴더의 `.fonts` 에 둔 글꼴(헬퍼 Linux 환경 등)을 찾을 때 쓰는 이름 우선순위
FALLBACK_NAME_HINTS = (
    "myungjo", "myeongjo", "serifcjkkr", "serifcjk", "notoserif", "nanum", "notosanskr", "sanskr",
)


def _fallback_font_files() -> list[Path]:
    roots = [Path.home() / ".fonts", Path(__file__).resolve().parents[2] / ".fonts", Path.cwd() / ".fonts"]
    found: list[Path] = []
    for root in roots:
        if not root.is_dir():
            continue
        for path in sorted(root.glob("*.tt[fc]")) + sorted(root.glob("*.otf")):
            if path.is_file():
                found.append(path)
    def rank(path: Path) -> int:
        name = path.name.lower()
        for index, hint in enumerate(FALLBACK_NAME_HINTS):
            if hint in name:
                return index
        return len(FALLBACK_NAME_HINTS)
    return sorted(found, key=lambda p: (rank(p), p.name))


# ---------------------------------------------------------------- 글꼴

def find_font(explicit: str | None = None) -> tuple[str | None, str]:
    """(글꼴 경로 또는 None, 설명). AppleMyungjo → 한글 세리프 대체 → 없음(기본 글꼴)."""
    if explicit:
        path = Path(explicit).expanduser()
        if path.is_file():
            return str(path), f"지정 글꼴 {path}"
        raise FileNotFoundError(f"--font 로 준 글꼴이 없습니다: {path}")
    env_font = os.environ.get("DAILYART_SCREENSHOT_FONT")
    if env_font and Path(env_font).expanduser().is_file():
        return str(Path(env_font).expanduser()), f"환경 변수 글꼴 {env_font}"
    for candidate in FONT_CANDIDATES:
        try:
            if Path(candidate).is_file():
                return candidate, _font_label(Path(candidate))
        except OSError:
            continue
    for path in _fallback_font_files():
        return str(path), _font_label(path)
    return None, "글꼴 없음 — 기본 글꼴(한글이 네모로 보일 수 있음) — --font PATH 로 한글 글꼴을 지정하세요"


def _font_label(path: Path) -> str:
    if "Myungjo" in path.name:
        return f"AppleMyungjo ({path.name})"
    serif = any(hint in path.name.lower() for hint in ("myungjo", "myeongjo", "serif", "nanum"))
    return f"대체 글꼴 {path.name}" + ("" if serif else " (명조 아님 — AppleMyungjo 는 macOS 실행 시 사용)")


def load_font(path: str | None, size: int) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    if path:
        try:
            return ImageFont.truetype(path, size)
        except OSError:
            pass
    # Pillow ≥ 10.1 — 크기를 주는 기본 글꼴. 모르는 버전이면 크기 없는 기본 글꼴.
    try:
        return ImageFont.load_default(size=size)
    except TypeError:
        return ImageFont.load_default()


# ---------------------------------------------------------------- 합성

def compose(screen: Image.Image, headline: str, size_key: str, font_path: str | None) -> Image.Image:
    """캡처 화면 한 장 + 헤드라인 한 줄(밴드) → RGB 캔버스."""
    t = THEMES[size_key]
    canvas_w = int(t["canvas_w"])
    canvas_h = int(t["canvas_h"])
    band = int(t["band"])
    margin = int(t["margin"])
    font_size = int(t["font_size"])
    tracking = int(t["tracking"])
    screen_w = int(t["screen_w"])
    screen_x = int(t["screen_x"])
    screen_y = int(t["screen_y"])

    canvas = Image.new("RGB", (canvas_w, canvas_h), BACKGROUND)

    # 1) 기기 화면 — 폭 1188 px 로 비율을 지켜 줄이고 x=66, y=470 에 붙입니다(아래는 캔버스 밖으로 잘림).
    shot = screen.convert("RGB")
    if shot.width <= 0 or shot.height <= 0:
        raise ValueError("빈 캡처 이미지입니다")
    scaled_h = max(1, round(shot.height * screen_w / shot.width))
    resized = shot.resize((screen_w, scaled_h), Image.LANCZOS)
    canvas.paste(resized, (screen_x, screen_y))

    # 2) 헤드라인 — 위 밴드에만, 가운데 정렬, 자간 +2 (앱 화면 위에는 아무것도 덮지 않음).
    lines = [line.strip() for line in headline.split(LINE_BREAK) if line.strip()]
    if not lines:
        raise ValueError("헤드라인 문구가 비었습니다")
    if len(lines) > 2:
        raise ValueError(f"헤드라인은 두 줄을 넘을 수 없습니다(§7.6): {headline!r}")

    font = load_font(font_path, font_size)
    draw = ImageDraw.Draw(canvas)
    line_height = font_size * LINE_SPACING
    block_h = line_height * len(lines)
    top = (band - block_h) / 2.0
    if top < 0:
        raise ValueError(f"헤드라인 두 줄이 밴드({band} px)를 넘습니다 — 글자 크기/줄 수를 확인하세요")

    max_width = canvas_w - margin * 2
    for index, line in enumerate(lines):
        advances = [font.getlength(ch) for ch in line]
        width = sum(advances) + tracking * max(0, len(line) - 1)
        if width > max_width:
            raise ValueError(
                f"헤드라인 {index + 1}줄이 좌우 여백({margin} px) 안에 들어가지 않습니다: "
                f"폭 {width:.0f} > {max_width} — {line!r}"
            )
        x = (canvas_w - width) / 2.0
        y = top + index * line_height
        for ch, advance in zip(line, advances):
            draw.text((round(x), round(y)), ch, font=font, fill=INK, anchor="la")
            x += advance + tracking

    return canvas


# ---------------------------------------------------------------- §7.6 자동 점검

def _is_background(pixel: tuple[int, ...], tolerance: int = 6) -> bool:
    return all(abs(int(pixel[i]) - BACKGROUND[i]) <= tolerance for i in range(3))


def verify(image_path: Path, size_key: str = "6.9") -> list[str]:
    """합성 결과 한 장을 §7.5 배치·§7.6 체크리스트 중 기계로 볼 수 있는 항목으로 검사합니다."""
    t = THEMES[size_key]
    canvas_w = int(t["canvas_w"])
    canvas_h = int(t["canvas_h"])
    band = int(t["band"])
    margin = int(t["margin"])
    screen_x = int(t["screen_x"])
    screen_y = int(t["screen_y"])
    screen_w = int(t["screen_w"])

    problems: list[str] = []
    try:
        with Image.open(image_path) as opened:
            fmt = opened.format
            mode = opened.mode
            has_transparency = "transparency" in opened.info
            image = opened.convert("RGB")
            image.load()
    except OSError as exc:
        return [f"이미지를 열지 못했습니다: {exc}"]

    if fmt != "PNG":
        problems.append(f"PNG 가 아닙니다: {fmt}")
    if mode != "RGB" or has_transparency:
        problems.append(f"알파 없는 RGB 여야 합니다: mode={mode} transparency={has_transparency}")
    if image.size != (canvas_w, canvas_h):
        problems.append(f"크기가 {canvas_w}×{canvas_h} 가 아닙니다: {image.size[0]}×{image.size[1]}")
        return problems

    pixels = image.load()

    # 공통 배경 — 네 모서리가 #EDE8DE
    for corner in ((0, 0), (canvas_w - 1, 0), (0, canvas_h - 1), (canvas_w - 1, canvas_h - 1)):
        if not _is_background(pixels[corner]):
            problems.append(f"모서리 {corner} 가 배경색 #EDE8DE 가 아닙니다: {pixels[corner]}")

    # 헤드라인 잉크 — 밴드(위에서 430 px) 안, 좌우 여백 안, 두 줄 이하
    ink_rows: list[int] = []
    min_x, max_x = canvas_w, -1
    for y in range(band):
        row_has_ink = False
        for x in range(canvas_w):
            if not _is_background(pixels[x, y]):
                row_has_ink = True
                min_x = min(min_x, x)
                max_x = max(max_x, x)
        if row_has_ink:
            ink_rows.append(y)
    if not ink_rows:
        problems.append("헤드라인 밴드에 글자가 없습니다")
    else:
        if min_x < margin or max_x > canvas_w - margin - 1:
            problems.append(f"헤드라인이 좌우 여백({margin} px)을 넘습니다: x {min_x}..{max_x}")
        if ink_rows[-1] >= band:
            problems.append(f"헤드라인이 밴드({band} px)를 넘습니다: 마지막 줄 y={ink_rows[-1]}")
        # 줄 수 — 잉크가 있는 행 사이에 배경 행이 있으면 새 줄 (2줄 이하)
        line_count = 1
        for prev, cur in zip(ink_rows, ink_rows[1:]):
            if cur - prev > 1:
                line_count += 1
        if line_count > 2:
            problems.append(f"헤드라인이 두 줄을 넘습니다: {line_count}줄")

    # 밴드와 기기 화면 사이(430~470)는 배경만 — 화면 위를 덮지 않고 밴드에만 글자를 넣었는지
    for y in range(band, screen_y):
        for x in range(0, canvas_w, 4):
            if not _is_background(pixels[x, y]):
                problems.append(f"헤드라인 밴드와 화면 사이({x},{y})에 배경이 아닌 픽셀이 있습니다")
                break
        else:
            continue
        break

    # 기기 화면 — x=screen_x, y=screen_y 에서 폭 screen_w 를 채워 붙어 있는지
    screen_pixels = pixels[screen_x + 2, screen_y + 2]
    if _is_background(screen_pixels):
        problems.append(f"기기 화면이 ({screen_x},{screen_y}) 에 붙어 있지 않습니다")
    for probe_x in (screen_x, screen_x + screen_w // 2, screen_x + screen_w - 1):
        if _is_background(pixels[probe_x, screen_y + 1]):
            problems.append(f"기기 화면이 x={probe_x} 에서 비어 있습니다 (폭 {screen_w} 가 화면을 못 채움)")

    return problems


# ---------------------------------------------------------------- CLI

def _discover_pngs(folder: Path) -> list[Path]:
    pngs = sorted(p for p in folder.glob("*.png") if p.is_file())
    return pngs


def _parse_headlines(overrides: list[str] | None) -> list[str]:
    headlines = list(HEADLINES)
    for item in overrides or []:
        if "=" not in item:
            raise ValueError(f"--headline 은 '번호=문구' 형식입니다: {item!r}")
        number_text, text = item.split("=", 1)
        number = int(number_text)
        if not 1 <= number <= EXPECTED_SHOTS:
            raise ValueError(f"--headline 번호는 1~{EXPECTED_SHOTS}: {number}")
        headlines[number - 1] = text.strip()
    return headlines


def run_compose(input_dir: Path, out_dir: Path, size_key: str, font_override: str | None, headlines: list[str]) -> int:
    shots = _discover_pngs(input_dir)
    if len(shots) != EXPECTED_SHOTS:
        print(f"입력 PNG 가 {EXPECTED_SHOTS}장이어야 합니다 — {input_dir} 에서 {len(shots)}장을 찾았습니다", file=sys.stderr)
        return 1

    font_path, font_label = find_font(font_override)
    if font_path is None:
        print("주의: " + font_label, file=sys.stderr)
    else:
        print(f"글꼴: {font_label}")

    out_dir.mkdir(parents=True, exist_ok=True)
    for index, (shot_path, headline) in enumerate(zip(shots, headlines), start=1):
        with Image.open(shot_path) as shot:
            image = compose(shot, headline, size_key, font_path)
        out_path = out_dir / f"screenshot-{size_key}-{index}.png"
        image.save(out_path, "PNG", optimize=True)
        print(f"saved {out_path} — {image.size[0]}×{image.size[1]} {image.mode}")
    return 0


def run_verify(out_dir: Path, size_key: str) -> int:
    images = _discover_pngs(out_dir)
    if len(images) != EXPECTED_SHOTS:
        print(f"검증할 PNG 가 {EXPECTED_SHOTS}장이어야 합니다 — {out_dir} 에서 {len(images)}장", file=sys.stderr)
        return 1
    failed = 0
    for image_path in images:
        problems = verify(image_path, size_key)
        if problems:
            failed += 1
            print(f"FAIL {image_path.name}")
            for problem in problems:
                print("  - " + problem)
        else:
            print(f"OK   {image_path.name} — {size_key}형 규격·RGB(알파 없음)·배치")
    if failed:
        print(f"\n실패 {failed}장 — APP_STORE.md §7.5/§7.6 를 확인하세요", file=sys.stderr)
        return 1
    print(f"\n통과 — {len(images)}장 모두 §7.5 배치·RGB(알파 없음) 자동 점검 OK (개인정보·9:41 상태 바·내용은 §7.6 수동 확인)")
    return 0


def _dummy_screen(index: int, width: int, height: int) -> Image.Image:
    """자체 검사용 더미 화면 — 배경색과 확실히 다른 색의 세로 화면."""
    colors = [
        (246, 240, 231), (228, 219, 205), (162, 180, 195), (116, 49, 59),
        (32, 30, 26), (201, 162, 74),
    ]
    base = Image.new("RGB", (width, height), colors[index % len(colors)])
    draw = ImageDraw.Draw(base)
    # 화면이 실제로 붙었는지 보이는 가로 띠 두 개
    draw.rectangle([0, height // 4, width, height // 4 + height // 20], fill=(255, 255, 255))
    draw.rectangle([0, height // 2, width, height // 2 + height // 10], fill=(28, 27, 24))
    return base


def run_self_test() -> int:
    """더미 6장 → 합성 → 크기/RGB(알파 없음)/배치 검증 → 알파·크기 오류 검출까지 확인. 임시 폴더만 사용."""
    with tempfile.TemporaryDirectory(prefix="dailyart-screenshots-selftest-") as tmp:
        root = Path(tmp)
        passed = True
        for size_key in ("6.9", "6.5"):
            raw = root / f"raw-{size_key}"
            out = root / f"out-{size_key}"
            raw.mkdir(parents=True)
            t = THEMES[size_key]
            for index in range(EXPECTED_SHOTS):
                _dummy_screen(index, int(t["canvas_w"]), int(t["canvas_h"])).save(raw / f"shot{index + 1}.png")
            code = run_compose(raw, out, size_key, None, HEADLINES)
            if code != 0:
                print(f"SELF-TEST FAIL — {size_key} 합성 실패", file=sys.stderr)
                return 1
            code = run_verify(out, size_key)
            if code != 0:
                print(f"SELF-TEST FAIL — {size_key} 기본 검증 실패", file=sys.stderr)
                return 1

            # 변이 — 밴드 글자를 지우면 검증이 '헤드라인 없음'을 잡아야 합니다.
            broken = out / f"screenshot-{size_key}-1.png"
            with Image.open(broken) as img:
                erased = img.convert("RGB")
            erased.paste(Image.new("RGB", (erased.width, int(t["band"])), BACKGROUND), (0, 0))
            erased.save(broken)
            if not any("헤드라인" in p for p in verify(broken, size_key)):
                print(f"SELF-TEST FAIL — {size_key} 변이(밴드 글자 지움)를 검증이 놓쳤습니다", file=sys.stderr)
                passed = False

            # 알파 채널이 있는 PNG 는 거부해야 합니다.
            alpha_path = out / f"alpha-{size_key}.png"
            with Image.open(out / f"screenshot-{size_key}-2.png") as img2:
                img2.convert("RGBA").save(alpha_path)
            if not any("RGB" in p for p in verify(alpha_path, size_key)):
                print(f"SELF-TEST FAIL — {size_key} 알파 채널 이미지를 검증이 놓쳤습니다", file=sys.stderr)
                passed = False

        if not passed:
            return 1
        print("\nSELF-TEST PASS — 6.9형·6.5형 더미 6장 합성 → 크기·RGB(알파 없음)·배치·밴드 이탈/알파 변이 검출 모두 통과 (임시 파일 정리됨)")
        return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="하루 한 점 — App Store 스크린샷 6장 합성기 (APP_STORE.md §7.5)")
    parser.add_argument("--input", help="시뮬레이터 캡처 PNG 6장이 있는 폴더")
    parser.add_argument("--out", help="합성 결과를 저장할 폴더")
    parser.add_argument("--size", choices=sorted(THEMES), default="6.9", help="6.9형(기본) 또는 6.5형")
    parser.add_argument("--font", help="헤드라인 글꼴 경로(기본: AppleMyungjo → 한글 세리프 대체)")
    parser.add_argument("--headline", action="append", metavar="N=문구",
                        help="N번째 헤드라인 바꾸기(1~6, ⏎ 로 줄바꿈). 여러 번 쓸 수 있습니다")
    parser.add_argument("--verify", metavar="DIR", help="합성 결과 폴더를 §7.5/§7.6 자동 점검")
    parser.add_argument("--self-test", action="store_true", help="더미 6장으로 합성·검증 전체를 임시 폴더에서 확인")
    args = parser.parse_args(argv)

    if args.self_test:
        return run_self_test()
    if args.verify:
        return run_verify(Path(args.verify).expanduser(), args.size)
    if not args.input or not args.out:
        parser.print_help()
        print("\n--input 과 --out 을 주거나 --verify DIR 또는 --self-test 를 쓰세요.", file=sys.stderr)
        return 2
    try:
        headlines = _parse_headlines(args.headline)
        return run_compose(Path(args.input).expanduser(), Path(args.out).expanduser(), args.size, args.font, headlines)
    except (FileNotFoundError, ValueError) as exc:
        print(f"오류: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
