#!/usr/bin/env python3
"""CI 용 iOS 시뮬레이터 목적지 선택기

GitHub Actions 의 macOS 러너에는 Xcode 버전마다 다른 시뮬레이터가 깔려 있습니다.
`iPhone 16` 처럼 이름으로 목적지를 고정하면 Xcode 가 올라갈 때(`iPhone 17` 등)
CI 가 바로 깨지므로, **설치되어 실제로 사용 가능한** 기기를 조회해 고릅니다.

- `xcrun simctl list devices available --json` 결과에서 iOS 런타임만 봅니다.
- 가장 최신 iOS 런타임부터 내려가며, 그 런타임에 '사용 가능'한 iPhone 기기가
  있으면 그 기기의 **UDID** 로 `xcodebuild -destination` 문자열을 만듭니다.
  (같은 이름의 기기가 런타임별로 여러 개 있어도 UDID 는 유일합니다)
- stdout 에는 목적지 문자열 한 줄만 씁니다(`$(...)` 로 받아 쓰기 위함).
  고른 기기·런타임은 stderr 로 남겨 로그에서 보이게 합니다.

사용
    python3 ios/tools/ci_destination.py
    # → platform=iOS Simulator,id=6A1B...-...

실패(사용 가능한 iPhone 시뮬레이터 없음)하면 설치된 목록을 stderr 에 남기고 1 로 끝납니다.
"""

from __future__ import annotations

import json
import re
import subprocess
import sys

RUNTIME_PREFIX = "com.apple.CoreSimulator.SimRuntime.iOS-"
DEVICE_NAME_PREFIX = "iPhone"
_VERSION_RE = re.compile(r"^\d+$")


def list_devices() -> dict[str, list[dict]]:
    """`simctl` 의 devices 사전(runtime id → 기기 목록)."""
    completed = subprocess.run(
        ["xcrun", "simctl", "list", "devices", "available", "--json"],
        check=True,
        capture_output=True,
        text=True,
    )
    payload = json.loads(completed.stdout or "{}")
    devices = payload.get("devices")
    return devices if isinstance(devices, dict) else {}


def runtime_version(runtime: str) -> tuple[int, ...]:
    """`...SimRuntime.iOS-18-2` → (18, 2). iOS 런타임이 아니면 빈 튜플."""
    if not runtime.startswith(RUNTIME_PREFIX):
        return ()
    tail = runtime[len(RUNTIME_PREFIX):]
    return tuple(int(part) for part in tail.split("-") if _VERSION_RE.match(part))


def pick(devices: dict[str, list[dict]]) -> tuple[str | None, dict | None]:
    for runtime in sorted(devices, key=runtime_version, reverse=True):
        if not runtime_version(runtime):
            continue
        candidates = [
            device
            for device in devices[runtime]
            if device.get("isAvailable", True)
            and str(device.get("name", "")).startswith(DEVICE_NAME_PREFIX)
            and device.get("udid")
        ]
        if candidates:
            return runtime, candidates[0]
    return None, None


def describe(devices: dict[str, list[dict]]) -> str:
    lines = []
    for runtime in sorted(devices, key=runtime_version, reverse=True):
        names = ", ".join(str(device.get("name", "?")) for device in devices[runtime]) or "(없음)"
        lines.append(f"  {runtime}: {names}")
    return "\n".join(lines)


def main() -> int:
    try:
        devices = list_devices()
    except FileNotFoundError:
        print("xcrun 이 없습니다 — macOS 러너에서만 실행할 수 있습니다.", file=sys.stderr)
        return 1
    except subprocess.CalledProcessError as error:
        detail = (error.stderr or "").strip()
        print(f"simctl 을 실행하지 못했습니다 (exit {error.returncode}): {detail}", file=sys.stderr)
        return 1
    except json.JSONDecodeError as error:
        print(f"simctl 출력을 읽지 못했습니다: {error}", file=sys.stderr)
        return 1

    runtime, device = pick(devices)
    if runtime is None or device is None:
        print("사용 가능한 iPhone 시뮬레이터가 없습니다. 설치된 목록:", file=sys.stderr)
        print(describe(devices), file=sys.stderr)
        return 1

    print(f"platform=iOS Simulator,id={device['udid']}")
    print(f"선택한 시뮬레이터: {device.get('name')} · {runtime} · {device['udid']}", file=sys.stderr)
    return 0


if __name__ == "__main__":
    sys.exit(main())
