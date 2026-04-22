#!/usr/bin/env python3
"""
Apple Sign In — Client Secret JWT generator.

Usage:
    # First-time generation (provide all credentials):
    python3 generate_client_secret.py \
        --team-id 94X38L6P37 \
        --services-id com.emailarchive.app.web \
        --key-id G6RQ8F3M67 \
        --key-path ~/Downloads/AuthKey_G6RQ8F3M67.p8

    # Rotation (reads saved metadata from ~/.apple-signin/{services_id}.json):
    python3 generate_client_secret.py --services-id com.emailarchive.app.web

    # For CI (output as env var):
    python3 generate_client_secret.py --services-id ... --output env

Outputs:
    - Prints JWT to stdout (default) or writes to file / env format
    - Saves metadata to ~/.apple-signin/{services_id}.json
    - Appends rotation to ~/.apple-signin/rotations.log

Exit codes:
    0 — success
    1 — missing dependencies (PyJWT, cryptography)
    2 — missing .p8 file
    3 — invalid args
"""
from __future__ import annotations

import argparse
import json
import sys
import time
from datetime import datetime, timezone
from pathlib import Path

try:
    import jwt  # PyJWT
except ImportError:
    print("ERROR: PyJWT not installed. Run: pip install 'PyJWT[crypto]' cryptography", file=sys.stderr)
    sys.exit(1)

APPLE_AUDIENCE = "https://appleid.apple.com"
MAX_EXPIRY_SECONDS = 15777000  # ~6 months (Apple's hard limit)
METADATA_DIR = Path.home() / ".apple-signin"


def parse_args() -> argparse.Namespace:
    p = argparse.ArgumentParser(description="Generate Apple Sign In Client Secret JWT")
    p.add_argument("--team-id", help="Apple Team ID (10 chars). Read from metadata if omitted.")
    p.add_argument("--services-id", required=True, help="Apple Services ID (e.g., com.foo.app.web)")
    p.add_argument("--key-id", help="Apple Key ID (10 chars). Read from metadata if omitted.")
    p.add_argument("--key-path", help="Path to AuthKey_XXXXXXXXXX.p8. Read from metadata if omitted.")
    p.add_argument(
        "--expiry-seconds",
        type=int,
        default=MAX_EXPIRY_SECONDS,
        help=f"JWT expiry seconds (default={MAX_EXPIRY_SECONDS}, Apple max).",
    )
    p.add_argument(
        "--output",
        choices=["stdout", "env", "json"],
        default="stdout",
        help="Output format. env prints APPLE_CLIENT_SECRET=... for CI.",
    )
    p.add_argument(
        "--skip-save",
        action="store_true",
        help="Don't save metadata / rotation log (for one-off generation).",
    )
    return p.parse_args()


def load_metadata(services_id: str) -> dict:
    path = METADATA_DIR / f"{services_id}.json"
    if path.exists():
        return json.loads(path.read_text())
    return {}


def save_metadata(services_id: str, data: dict) -> Path:
    METADATA_DIR.mkdir(parents=True, exist_ok=True)
    path = METADATA_DIR / f"{services_id}.json"
    path.write_text(json.dumps(data, indent=2))
    path.chmod(0o600)
    return path


def append_rotation_log(services_id: str, expires_at: datetime) -> None:
    log = METADATA_DIR / "rotations.log"
    METADATA_DIR.mkdir(parents=True, exist_ok=True)
    with log.open("a") as f:
        f.write(
            f"{datetime.now(timezone.utc).isoformat()}  "
            f"services_id={services_id}  "
            f"expires_at={expires_at.isoformat()}\n"
        )


def main() -> int:
    args = parse_args()

    # Merge CLI args with saved metadata
    meta = load_metadata(args.services_id)
    team_id = args.team_id or meta.get("team_id")
    key_id = args.key_id or meta.get("key_id")
    key_path_str = args.key_path or meta.get("key_path")

    if not team_id or not key_id or not key_path_str:
        missing = [n for n, v in [("team_id", team_id), ("key_id", key_id), ("key_path", key_path_str)] if not v]
        print(f"ERROR: Missing required args: {missing}", file=sys.stderr)
        print("       Either pass via CLI or ensure ~/.apple-signin/{services_id}.json exists.", file=sys.stderr)
        return 3

    if args.expiry_seconds > MAX_EXPIRY_SECONDS:
        print(f"ERROR: --expiry-seconds exceeds Apple max ({MAX_EXPIRY_SECONDS})", file=sys.stderr)
        return 3

    key_path = Path(key_path_str).expanduser()
    if not key_path.exists():
        print(f"ERROR: .p8 file not found at {key_path}", file=sys.stderr)
        return 2

    private_key = key_path.read_text()
    now = int(time.time())
    exp = now + args.expiry_seconds

    client_secret = jwt.encode(
        payload={
            "iss": team_id,
            "iat": now,
            "exp": exp,
            "aud": APPLE_AUDIENCE,
            "sub": args.services_id,
        },
        key=private_key,
        algorithm="ES256",
        headers={"kid": key_id},
    )

    expires_at = datetime.fromtimestamp(exp, tz=timezone.utc)

    # Save metadata (unless --skip-save)
    if not args.skip_save:
        save_metadata(
            args.services_id,
            {
                "team_id": team_id,
                "services_id": args.services_id,
                "key_id": key_id,
                "key_path": str(key_path),
                "last_rotated_at": datetime.now(timezone.utc).isoformat(),
                "expires_at": expires_at.isoformat(),
            },
        )
        append_rotation_log(args.services_id, expires_at)

    # Output
    if args.output == "stdout":
        print(client_secret)
        print(f"\n# Expires: {expires_at.isoformat()} ({args.expiry_seconds // 86400} days)", file=sys.stderr)
    elif args.output == "env":
        print(f"APPLE_CLIENT_SECRET={client_secret}")
        print(f"APPLE_CLIENT_SECRET_EXPIRES_AT={expires_at.isoformat()}")
    elif args.output == "json":
        print(
            json.dumps(
                {
                    "client_secret": client_secret,
                    "expires_at": expires_at.isoformat(),
                    "services_id": args.services_id,
                    "team_id": team_id,
                    "key_id": key_id,
                },
                indent=2,
            )
        )

    return 0


if __name__ == "__main__":
    sys.exit(main())
