#!/usr/bin/env python3
"""하루 한 점 — App Store 아이콘(1024×1024) 생성기.

「뮤지엄 톤」 아이콘을 Pillow 로 그립니다.
 · 크림 종이 바탕 (#F6F0E7 계열)
 · 다크 월넛 + 버건디(#74313B) 액자, 골드(#C9A24A) 베벨
 · 액자 안은 따뜻한 캔버스 — 버건디 해/원과 골드 수평선
 · (선택) 액자 위 모서리에 버건디 마스킹 테이프 — 기본은 끔, --tape 로 켬
 · 글자 없음. 60×60 홈 화면에서도 실루엣이 남도록 큰 형태 위주.

알파 채널 없는 RGB PNG 로 저장합니다(App Store 필수 요건).

실행:
    python3 tools/make_appicon.py                 # 1024 아이콘 생성
    python3 tools/make_appicon.py --preview       # 미리보기(60/120/스쿼클)도 생성
    python3 tools/make_appicon.py --tape          # 테이프를 붙인 변형
"""

from __future__ import annotations

import argparse
import math
import pathlib

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = pathlib.Path(__file__).resolve().parent.parent
ICONSET = ROOT / "DailyMasterpieceApp" / "Assets.xcassets" / "AppIcon.appiconset"
OUTPUT = ICONSET / "AppIcon-1024.png"

SIZE = 1024
SS = 4  # 슈퍼샘플링 배율 (4096 로 그린 뒤 LANCZOS 로 줄입니다)

CREAM = (246, 240, 231)
CREAM_TOP = (247, 241, 231)
CREAM_BOTTOM = (237, 226, 207)
WALNUT = (58, 40, 28)
WALNUT_LIGHT = (86, 60, 42)
BURGUNDY = (116, 49, 59)
BURGUNDY_DEEP = (58, 18, 24)
GOLD = (201, 162, 74)
INK = (28, 27, 24)
MAT = (251, 248, 241)
SKY_TOP = (248, 238, 219)
SKY_BOTTOM = (238, 221, 191)
GROUND = (228, 210, 178)


def px(value: float) -> int:
    """1024 기준 좌표 → 슈퍼샘플 좌표."""
    return int(round(value * SS))


def vertical_gradient(size: tuple[int, int], top: tuple[int, int, int], bottom: tuple[int, int, int]) -> Image.Image:
    width, height = size
    rows = np.linspace(0.0, 1.0, height, dtype=np.float32)[:, None]
    top_arr = np.array(top, dtype=np.float32)[None, :]
    bottom_arr = np.array(bottom, dtype=np.float32)[None, :]
    data = top_arr + (bottom_arr - top_arr) * rows
    data = np.repeat(data[:, None, :], width, axis=1).astype(np.uint8)
    return Image.fromarray(data, "RGB")


def diagonal_gradient(
    size: tuple[int, int],
    start: tuple[int, int, int],
    end: tuple[int, int, int],
) -> Image.Image:
    width, height = size
    xs = np.linspace(0.0, 1.0, width, dtype=np.float32)[None, :]
    ys = np.linspace(0.0, 1.0, height, dtype=np.float32)[:, None]
    t = np.clip((xs + ys) / 2.0, 0.0, 1.0)
    start_arr = np.array(start, dtype=np.float32)[None, None, :]
    end_arr = np.array(end, dtype=np.float32)[None, None, :]
    data = start_arr + (end_arr - start_arr) * t[:, :, None]
    return Image.fromarray(data.astype(np.uint8), "RGB")


def radial_light(size: tuple[int, int], center: tuple[float, float], radius: float, amount: int) -> Image.Image:
    """가운데 위쪽에서 은은하게 번지는 종이 빛."""
    width, height = size
    ys, xs = np.mgrid[0:height, 0:width].astype(np.float32)
    cx, cy = center[0] * width, center[1] * height
    dist = np.sqrt((xs - cx) ** 2 + (ys - cy) ** 2) / (radius * width)
    falloff = np.clip(1.0 - dist, 0.0, 1.0) ** 2
    value = (falloff * amount).astype(np.uint8)
    alpha = Image.fromarray(value, "L")
    white = Image.new("RGB", size, (255, 252, 245))
    return white, alpha


def rounded_mask(size: tuple[int, int], radius: float) -> Image.Image:
    mask = Image.new("L", size, 0)
    draw = ImageDraw.Draw(mask)
    draw.rounded_rectangle([0, 0, size[0] - 1, size[1] - 1], radius=radius, fill=255)
    return mask


def paper_background() -> Image.Image:
    size = (SIZE * SS, SIZE * SS)
    base = vertical_gradient(size, CREAM_TOP, CREAM_BOTTOM)

    light_rgb, light_alpha = radial_light(size, (0.5, 0.24), 0.82, 26)
    light_alpha = light_alpha.filter(ImageFilter.GaussianBlur(px(40)))
    base = Image.composite(light_rgb, base, light_alpha)

    # 종이 결 — 아주 옅은 섬유 몇 백 가닥
    fibers = Image.new("RGBA", size, (0, 0, 0, 0))
    draw = ImageDraw.Draw(fibers)
    rng = np.random.default_rng(41)
    for _ in range(1500):
        x = float(rng.uniform(0, SIZE))
        y = float(rng.uniform(0, SIZE))
        length = float(rng.uniform(3, 16))
        angle = float(rng.uniform(-0.28, 0.28))
        x2 = x + length * math.cos(angle)
        y2 = y + length * math.sin(angle)
        draw.line(
            [px(x), px(y), px(x2), px(y2)],
            fill=(150, 130, 100, int(rng.uniform(5, 12))),
            width=max(1, px(0.7)),
        )
    base = Image.alpha_composite(base.convert("RGBA"), fibers).convert("RGB")
    return base


def draw_tape(base: Image.Image, center: tuple[float, float], width: float, height: float, angle: float) -> Image.Image:
    """액자 위에 붙인 버건디 마스킹 테이프 — 양끝만 살짝 찢긴 직사각형."""
    w, h = px(width), px(height)
    pad = px(16)
    size = (w + pad * 2, h + pad * 2)
    ox, oy = pad, pad
    tooth = max(2, px(3.2))

    points = [(ox, oy), (ox + w, oy)]
    for index in range(1, 6):
        points.append((ox + w - (tooth if index % 2 == 1 else px(0.3)), oy + h * index / 6))
    points.append((ox + w * 0.5, oy + h))
    points.append((ox, oy + h))
    for index in range(5, 0, -1):
        points.append((ox + (tooth if index % 2 == 1 else px(0.3)), oy + h * index / 6))

    shadow = Image.new("RGBA", size, (0, 0, 0, 0))
    sdraw = ImageDraw.Draw(shadow)
    sdraw.polygon([(x + px(1.5), y + px(8)) for x, y in points], fill=(62, 32, 24, 95))
    shadow = shadow.filter(ImageFilter.GaussianBlur(px(5)))

    strip = Image.new("RGBA", size, (0, 0, 0, 0))
    draw = ImageDraw.Draw(strip)
    draw.polygon(points, fill=BURGUNDY + (252,))
    draw.line([(ox + px(3), oy + px(3)), (ox + w - px(3), oy + px(3.6))], fill=(255, 226, 216, 70), width=max(1, px(1.2)))
    draw.line([(ox + px(3), oy + h - px(3)), (ox + w - px(3), oy + h - px(4))], fill=BURGUNDY_DEEP + (110,), width=max(1, px(1.6)))
    fold_x = ox + w * 0.47
    fold = Image.new("RGBA", size, (0, 0, 0, 0))
    ImageDraw.Draw(fold).line([(fold_x, oy), (fold_x + h * 0.10, oy + h)], fill=BURGUNDY_DEEP + (34,), width=max(1, px(9)))
    strip = Image.alpha_composite(strip, fold)
    ImageDraw.Draw(strip).line([(fold_x, oy), (fold_x + h * 0.10, oy + h)], fill=(255, 214, 204, 45), width=max(1, px(1)))

    tape = Image.alpha_composite(shadow, strip)
    tape = tape.rotate(angle, resample=Image.BICUBIC, expand=True)

    cx = px(center[0]) - tape.width // 2
    cy = px(center[1]) - tape.height // 2
    layer = Image.new("RGBA", base.size, (0, 0, 0, 0))
    layer.alpha_composite(tape, (cx, cy))
    return Image.alpha_composite(base.convert("RGBA"), layer).convert("RGB")


def draw_frame(base: Image.Image, with_tape: bool = True) -> Image.Image:
    width = 640.0
    height = 640.0
    cx, cy = SIZE / 2, 516.0
    x0, y0 = cx - width / 2, cy - height / 2
    x1, y1 = cx + width / 2, cy + height / 2
    radius = 14.0

    # 액자 그림자
    shadow = Image.new("RGBA", base.size, (0, 0, 0, 0))
    sdraw = ImageDraw.Draw(shadow)
    sdraw.rounded_rectangle(
        [px(x0 - 4), px(y0 + 10), px(x1 + 4), px(y1 + 26)],
        radius=px(radius + 6),
        fill=(48, 32, 20, 70),
    )
    shadow = shadow.filter(ImageFilter.GaussianBlur(px(22)))
    base = Image.alpha_composite(base.convert("RGBA"), shadow).convert("RGB")

    # 액자 몸체 (다크 월넛 → 버건디 기운)
    body_mask = rounded_mask((px(width), px(height)), px(radius))
    body = diagonal_gradient((px(width), px(height)), (96, 66, 46), (36, 24, 16))
    tint = Image.new("RGB", body.size, BURGUNDY)
    body = Image.blend(body, tint, 0.30)
    layer = Image.new("RGBA", base.size, (0, 0, 0, 0))
    layer.paste(body, (px(x0), px(y0)), body_mask)
    base = Image.alpha_composite(base.convert("RGBA"), layer).convert("RGB")

    draw = ImageDraw.Draw(base)

    # 골드 외곽 헤어라인 · 안쪽 베벨
    draw.rounded_rectangle(
        [px(x0 + 5), px(y0 + 5), px(x1 - 5), px(y1 - 5)],
        radius=px(radius - 2),
        outline=(214, 186, 132),
        width=max(1, px(2.2)),
    )
    draw.rounded_rectangle(
        [px(x0 + 40), px(y0 + 40), px(x1 - 40), px(y1 - 40)],
        radius=px(6),
        outline=GOLD,
        width=max(1, px(4.2)),
    )
    draw.rounded_rectangle(
        [px(x0 + 45.5), px(y0 + 45.5), px(x1 - 45.5), px(y1 - 45.5)],
        radius=px(4),
        outline=(60, 36, 22),
        width=max(1, px(1.6)),
    )
    draw.rounded_rectangle(
        [px(x0 + 36), px(y0 + 36), px(x1 - 36), px(y1 - 36)],
        radius=px(5),
        outline=BURGUNDY + (170,),
        width=max(1, px(2.4)),
    )

    # 매트보드
    mx0, my0, mx1, my1 = x0 + 46, y0 + 46, x1 - 46, y1 - 46
    draw.rounded_rectangle(
        [px(mx0), px(my0), px(mx1), px(my1)],
        radius=px(3),
        fill=MAT,
    )

    # 캔버스
    pad = 34.0
    kx0, ky0, kx1, ky1 = mx0 + pad, my0 + pad, mx1 - pad, my1 - pad
    kw, kh = kx1 - kx0, ky1 - ky0
    sky = vertical_gradient((px(kw), px(kh)), SKY_TOP, SKY_BOTTOM)

    canvas = Image.new("RGB", (px(kw), px(kh)), SKY_BOTTOM)
    canvas.paste(sky, (0, 0))
    cdraw = ImageDraw.Draw(canvas, "RGBA")

    horizon = int(px(kh) * 0.72)

    # 버건디 해 — 수평선에 반쯤 걸친 원 (아래쪽은 지면이 덮습니다)
    sun_r = kw * 0.255
    sun_cx, sun_cy = px(kw) / 2, horizon
    cdraw.ellipse(
        [sun_cx - px(sun_r), sun_cy - px(sun_r), sun_cx + px(sun_r), sun_cy + px(sun_r)],
        fill=BURGUNDY + (255,),
    )
    ring = sun_r + 15
    cdraw.arc(
        [sun_cx - px(ring), sun_cy - px(ring), sun_cx + px(ring), sun_cy + px(ring)],
        start=180,
        end=360,
        fill=GOLD + (235,),
        width=max(1, px(3.2)),
    )

    cdraw.rectangle([0, horizon, px(kw), px(kh)], fill=GROUND + (255,))
    cdraw.line([(0, horizon), (px(kw), horizon)], fill=(150, 122, 78, 170), width=max(1, px(2.4)))
    cdraw.line([(0, horizon + px(3.4)), (px(kw), horizon + px(3.4))], fill=(150, 122, 78, 55), width=max(1, px(1.2)))

    # 캔버스 안쪽 그림자 (매트에 파인 느낌)
    inset = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    idraw = ImageDraw.Draw(inset)
    idraw.rectangle([0, 0, px(kw) - 1, px(kh) - 1], outline=(70, 52, 34, 70), width=max(1, px(3)))
    inset = inset.filter(ImageFilter.GaussianBlur(px(3)))
    canvas = Image.alpha_composite(canvas.convert("RGBA"), inset).convert("RGB")

    base.paste(canvas, (px(kx0), px(ky0)))

    # 액자 위 테이프 — 카드 뒷면의 찢긴 테이프와 같은 소품 (기본은 끔: 60px 실루엣을 깔끔하게)
    if with_tape:
        base = draw_tape(base, center=(cx, y0 + 9), width=268, height=62, angle=-4)

    return base


def build(with_tape: bool = False) -> Image.Image:
    base = paper_background()
    base = draw_frame(base, with_tape=with_tape)
    icon = base.resize((SIZE, SIZE), Image.LANCZOS)
    return icon.convert("RGB")


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--preview", action="store_true", help="60/120/스쿼클 미리보기도 만듭니다")
    parser.add_argument("--out", default=str(OUTPUT))
    parser.add_argument("--tape", action="store_true", help="액자 위 마스킹 테이프를 붙입니다")
    args = parser.parse_args()

    ICONSET.mkdir(parents=True, exist_ok=True)
    icon = build(with_tape=args.tape)
    out = pathlib.Path(args.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    icon.save(out, "PNG", optimize=True)
    print(f"saved {out} — {icon.size[0]}×{icon.size[1]} {icon.mode}")

    if args.preview:
        preview_dir = ROOT / ".icon-preview"
        preview_dir.mkdir(exist_ok=True)
        squircle = rounded_mask((SIZE, SIZE), SIZE * 0.2237)
        masked = icon.copy()
        masked.putalpha(squircle)
        masked.save(preview_dir / "preview-squircle-1024.png")

        for size in (60, 120, 180):
            masked.resize((size, size), Image.LANCZOS).save(preview_dir / f"preview-{size}.png")

        # 홈 화면 느낌 — 밝은/어두운 배경 위 60px
        for name, color in (("light", (233, 227, 216)), ("dark", (23, 22, 20))):
            board = Image.new("RGB", (360, 220), color)
            small = masked.resize((60, 60), Image.LANCZOS)
            board.paste(small, (40, 60), small)
            board.save(preview_dir / f"home-{name}.png")
        print(f"previews in {preview_dir}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
