#!/usr/bin/env python3
"""daily-art.json 오프라인 detached 서명 도구 (Ed25519)

앱(iOS, CryptoKit `Curve25519.Signing`)이 검증하는 것과 같은 서명을 만듭니다.
서명 대상은 **daily-art.json 파일의 원문 바이트 그대로**이고, 결과는
base64 한 줄짜리 `daily-art.json.sig` 입니다.

    ┌ 개인키 ──────────────────────────────────────────────┐
    │ 저장소 **바깥**에만 둡니다 (기본 경로 예:            │
    │ `~/.dailyart/keys/dailyart-ed25519.key`, mode 0600)   │
    │ 저장소·앱·PR 에는 절대 넣지 않습니다.                │
    └──────────────────────────────────────────────────────┘
    ┌ 공개키 ──────────────────────────────────────────────┐
    │ 32바이트 raw → base64 → `$signature` 명령이           │
    │ `ios/Shared/DatasetSignature.swift` 의 publicKeyBase64 │
    │ 에 넣을 값을 출력합니다. (공개 저장소에 넣어도 안전)  │
    └──────────────────────────────────────────────────────┘

명령
    keygen  --key <개인키 경로> [--force]      새 키페어 (개인키 파일 0600)
    public-key --key <경로>                    개인키에서 공개키(base64) 출력
    sign    [--json PATH] [--sig PATH] [--key PATH]
                                               서명 파일 생성
    verify  [--json PATH] [--sig PATH] [--public-key BASE64]
                                               서명 검증 (실패 시 종료 코드 1)
    selftest [--json PATH] [--sig PATH]        음성 테스트(변조·절단·다른 키)

기본값
    --json `ios/Shared/daily-art.json`  (없으면 저장소 루트 `daily-art.json`)
    --sig  같은 이름 + `.sig` (저장소 루트 `daily-art.json.sig`)
    --key  환경변수 `DAILYART_SIGNING_KEY` (없으면 오류 — 키는 추측하지 않습니다)

필요 패키지: `cryptography` (Ed25519). 없으면 `python3 -m pip install cryptography`.
"""

from __future__ import annotations

import argparse
import base64
import binascii
import os
import pathlib
import re
import stat
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent          # ios/
REPO = ROOT.parent                                             # 저장소 루트

DEFAULT_JSON = ROOT / "Shared" / "daily-art.json"
DEFAULT_SIG = REPO / "daily-art.json.sig"
SWIFT_SIGNATURE = ROOT / "Shared" / "DatasetSignature.swift"

PUBLIC_KEY_BYTES = 32
SIGNATURE_BYTES = 64
MAX_SIG_FILE_BYTES = 512          # 앱 정책(RemoteFetchPolicy.maxSignatureBytes)과 같은 상한


def _load_crypto():
    try:
        from cryptography.exceptions import InvalidSignature
        from cryptography.hazmat.primitives.asymmetric.ed25519 import (
            Ed25519PrivateKey,
            Ed25519PublicKey,
        )
        from cryptography.hazmat.primitives import serialization
    except ImportError:
        sys.exit("cryptography 가 없습니다: python3 -m pip install cryptography")
    return Ed25519PrivateKey, Ed25519PublicKey, InvalidSignature, serialization


# ------------------------------------------------------------------ 공개키 출처
def swift_public_key(path: pathlib.Path = SWIFT_SIGNATURE) -> bytes | None:
    """`DatasetSignature.swift` 에 박힌 공개키(앱이 신뢰하는 값)를 읽습니다."""
    if not path.exists():
        return None
    match = re.search(r'publicKeyBase64\s*=\s*"([A-Za-z0-9+/=]+)"', path.read_text(encoding="utf-8"))
    if not match:
        return None
    try:
        raw = base64.b64decode(match.group(1), validate=True)
    except binascii.Error:
        return None
    return raw if len(raw) == PUBLIC_KEY_BYTES else None


def normalize_signature_text(text: str) -> str:
    """서명 파일은 base64 한 줄이지만, 개행·공백이 섞여도 받아 줍니다 (앱과 같은 규칙)."""
    return "".join(text.split())


def read_signature(path: pathlib.Path) -> bytes:
    data = path.read_bytes()
    if len(data) > MAX_SIG_FILE_BYTES:
        raise ValueError(f"서명 파일이 너무 큽니다 ({len(data)} bytes > {MAX_SIG_FILE_BYTES})")
    return base64.b64decode(normalize_signature_text(data.decode("utf-8")), validate=True)


def _outside_repo(path: pathlib.Path) -> bool:
    try:
        path.resolve().relative_to(REPO.resolve())
    except ValueError:
        return True
    return False


# ------------------------------------------------------------------ 명령
def cmd_keygen(args: argparse.Namespace) -> int:
    Ed25519PrivateKey, _, _, serialization = _load_crypto()
    key_path = pathlib.Path(args.key).expanduser()
    if not _outside_repo(key_path):
        print(f"거부: 개인키를 저장소 안({key_path.resolve()})에 만들 수 없습니다. 저장소 바깥 경로를 쓰세요.", file=sys.stderr)
        return 2
    if key_path.exists() and not args.force:
        print(f"이미 있습니다: {key_path} (덮어쓰려면 --force — 기존 서명이 모두 무효가 됩니다)", file=sys.stderr)
        return 1

    key_path.parent.mkdir(parents=True, exist_ok=True)
    private = Ed25519PrivateKey.generate()
    raw_private = private.private_bytes(
        encoding=serialization.Encoding.Raw,
        format=serialization.PrivateFormat.Raw,
        encryption_algorithm=serialization.NoEncryption(),
    )
    raw_public = private.public_key().public_bytes(
        encoding=serialization.Encoding.Raw,
        format=serialization.PublicFormat.Raw,
    )

    # 파일을 0600 으로 새로 만듭니다 (기존 파일의 넓은 권한을 물려받지 않도록).
    if key_path.exists():
        key_path.unlink()
    fd = os.open(key_path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    with os.fdopen(fd, "wb") as handle:
        handle.write(raw_private)
    os.chmod(key_path, 0o600)

    print(f"개인키: {key_path} (mode {stat.S_IMODE(key_path.stat().st_mode):04o})")
    print("  · 저장소·앱·PR 어디에도 넣지 마세요. 백업은 암호화된 곳(1Password 등)에 따로 보관하세요.")
    print("  · 이 파일을 잃으면 새 키로 바꾸고 앱 공개키를 교체해야 합니다(서명 도구 README 절차).")
    print(f"공개키(base64): {base64.b64encode(raw_public).decode()}")
    print("  → ios/Shared/DatasetSignature.swift 의 publicKeyBase64 값입니다.")
    return 0


def _resolve_key_path(args: argparse.Namespace) -> pathlib.Path | None:
    raw = args.key or os.environ.get("DAILYART_SIGNING_KEY")
    return pathlib.Path(raw).expanduser() if raw else None


def cmd_public_key(args: argparse.Namespace) -> int:
    _, _, _, serialization = _load_crypto()
    key_path = _resolve_key_path(args)
    if not key_path or not key_path.exists():
        print("개인키 경로가 필요합니다: --key <경로> 또는 DAILYART_SIGNING_KEY", file=sys.stderr)
        return 2
    from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey

    private = Ed25519PrivateKey.from_private_bytes(key_path.read_bytes())
    raw_public = private.public_key().public_bytes(
        encoding=serialization.Encoding.Raw,
        format=serialization.PublicFormat.Raw,
    )
    print(base64.b64encode(raw_public).decode())
    return 0


def cmd_sign(args: argparse.Namespace) -> int:
    Ed25519PrivateKey, _, _, _ = _load_crypto()
    key_path = _resolve_key_path(args)
    if not key_path or not key_path.exists():
        print("개인키 경로가 필요합니다: --key <경로> 또는 DAILYART_SIGNING_KEY", file=sys.stderr)
        return 2
    if not _outside_repo(key_path):
        print(f"경고: 개인키가 저장소 안({key_path.resolve()})에 있습니다. 서명은 계속하지만 이 파일은 커밋하지 마세요.", file=sys.stderr)
    mode = stat.S_IMODE(key_path.stat().st_mode)
    if mode & 0o077:
        print(f"경고: 개인키 권한이 {mode:04o} 입니다. `chmod 600 {key_path}` 를 권장합니다.", file=sys.stderr)
    json_path = pathlib.Path(args.json) if args.json else DEFAULT_JSON
    sig_path = pathlib.Path(args.sig) if args.sig else DEFAULT_SIG
    payload = json_path.read_bytes()

    private = Ed25519PrivateKey.from_private_bytes(key_path.read_bytes())
    signature = private.sign(payload)
    sig_path.write_text(base64.b64encode(signature).decode() + "\n", encoding="utf-8")

    print(f"서명 완료: {json_path} ({len(payload):,} bytes)")
    print(f"  → {sig_path} ({sig_path.stat().st_size} bytes, base64)")
    return 0


def _verify(payload: bytes, signature: bytes, public_raw: bytes) -> bool:
    _, Ed25519PublicKey, InvalidSignature, _ = _load_crypto()
    if len(public_raw) != PUBLIC_KEY_BYTES or len(signature) != SIGNATURE_BYTES:
        return False
    try:
        Ed25519PublicKey.from_public_bytes(public_raw).verify(signature, payload)
    except InvalidSignature:
        return False
    return True


def cmd_verify(args: argparse.Namespace) -> int:
    json_path = pathlib.Path(args.json) if args.json else DEFAULT_JSON
    sig_path = pathlib.Path(args.sig) if args.sig else DEFAULT_SIG
    if args.public_key:
        try:
            public_raw = base64.b64decode(args.public_key, validate=True)
        except binascii.Error:
            print("--public-key 가 base64 가 아닙니다", file=sys.stderr)
            return 2
    else:
        public_raw = swift_public_key()
        if public_raw is None:
            print("공개키를 찾지 못했습니다: --public-key 또는 ios/Shared/DatasetSignature.swift", file=sys.stderr)
            return 2
    try:
        signature = read_signature(sig_path)
    except (OSError, ValueError, binascii.Error) as exc:
        print(f"서명 파일을 읽지 못했습니다: {sig_path} ({exc})", file=sys.stderr)
        return 1

    payload = json_path.read_bytes()
    if _verify(payload, signature, public_raw):
        print(f"OK — 서명 일치: {json_path} ({len(payload):,} bytes)")
        return 0
    print(f"실패 — 서명 불일치: {json_path}", file=sys.stderr)
    return 1


def cmd_selftest(args: argparse.Namespace) -> int:
    """음성 테스트: 변조된 JSON·서명, 잘린 서명, 다른 키가 모두 거부되는지."""
    Ed25519PrivateKey, _, _, serialization = _load_crypto()
    json_path = pathlib.Path(args.json) if args.json else DEFAULT_JSON
    sig_path = pathlib.Path(args.sig) if args.sig else DEFAULT_SIG
    payload = json_path.read_bytes()
    signature = read_signature(sig_path)
    public_raw = swift_public_key()
    if public_raw is None:
        print("공개키를 찾지 못했습니다: ios/Shared/DatasetSignature.swift", file=sys.stderr)
        return 2

    failures: list[str] = []

    def expect(label: str, condition: bool) -> None:
        print(f"  [{'OK' if condition else '실패'}] {label}")
        if not condition:
            failures.append(label)

    print("서명 자체")
    expect("원문 그대로는 통과", _verify(payload, signature, public_raw))

    tampered = bytearray(payload)
    position = payload.find(b'"generated_at"')
    tampered[position + 4] ^= 0x20          # 한 바이트만 뒤집기
    expect("JSON 1바이트 변조는 거부", not _verify(bytes(tampered), signature, public_raw))
    expect("빈 JSON 은 거부", not _verify(b"", signature, public_raw))

    print("서명 값")
    flipped = bytearray(signature)
    flipped[0] ^= 0x01
    expect("서명 1바이트 변조는 거부", not _verify(payload, bytes(flipped), public_raw))
    expect("잘린 서명(63바이트)은 거부", not _verify(payload, signature[:63], public_raw))
    expect("서명 길이 0 은 거부", not _verify(payload, b"", public_raw))

    print("키")
    other = Ed25519PrivateKey.generate()
    other_public = other.public_key().public_bytes(
        encoding=serialization.Encoding.Raw,
        format=serialization.PublicFormat.Raw,
    )
    expect("다른 키로 만든 서명은 거부", not _verify(payload, other.sign(payload), public_raw))
    expect("공개키가 32바이트가 아니면 거부", not _verify(payload, signature, public_raw[:31]))

    print("서명 파일 형식")
    normalized = normalize_signature_text(base64.b64encode(signature).decode() + "\n")
    expect("개행·공백이 섞인 서명 파일도 같은 값으로 해석", base64.b64decode(normalized) == signature)
    oversized = b"A" * (MAX_SIG_FILE_BYTES + 1)
    tmp = pathlib.Path(args.tmp) if args.tmp else json_path.parent / ".selftest.sig"
    tmp.write_bytes(oversized)
    try:
        read_signature(tmp)
        expect("상한을 넘는 서명 파일은 거부", False)
    except ValueError:
        expect("상한을 넘는 서명 파일은 거부", True)
    finally:
        tmp.unlink(missing_ok=True)

    if failures:
        print(f"\n실패 {len(failures)}건")
        return 1
    print("\nOK — 음성 테스트 통과")
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="daily-art.json Ed25519 detached 서명 (오프라인)")
    sub = parser.add_subparsers(dest="command", required=True)

    keygen = sub.add_parser("keygen", help="새 Ed25519 키페어 (개인키는 저장소 바깥)")
    keygen.add_argument("--key", required=True, help="개인키 파일 경로 (저장소 바깥)")
    keygen.add_argument("--force", action="store_true", help="기존 파일을 덮어씁니다")
    keygen.set_defaults(func=cmd_keygen)

    public = sub.add_parser("public-key", help="개인키에서 공개키(base64) 출력")
    public.add_argument("--key", default=None)
    public.set_defaults(func=cmd_public_key)

    sign = sub.add_parser("sign", help="daily-art.json.sig 생성")
    sign.add_argument("--json", default=None)
    sign.add_argument("--sig", default=None)
    sign.add_argument("--key", default=None)
    sign.set_defaults(func=cmd_sign)

    verify = sub.add_parser("verify", help="서명 검증")
    verify.add_argument("--json", default=None)
    verify.add_argument("--sig", default=None)
    verify.add_argument("--public-key", default=None, help="base64 공개키 (기본: Swift 파일에 박힌 값)")
    verify.set_defaults(func=cmd_verify)

    selftest = sub.add_parser("selftest", help="음성 테스트(변조·절단·다른 키)")
    selftest.add_argument("--json", default=None)
    selftest.add_argument("--sig", default=None)
    selftest.add_argument("--tmp", default=None, help="임시 서명 파일 경로")
    selftest.set_defaults(func=cmd_selftest)

    args = parser.parse_args(argv)
    return args.func(args)


if __name__ == "__main__":
    sys.exit(main())
