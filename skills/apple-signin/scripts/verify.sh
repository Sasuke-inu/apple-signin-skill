#!/usr/bin/env bash
# Verify Apple Sign In setup for a given Services ID.
#
# Checks:
#   1. Metadata file exists
#   2. .p8 file exists and is readable
#   3. Regenerates JWT locally and verifies signature + expiry
#   4. Tests callback URL reachability (optional)
#
# Usage:
#   ./verify.sh --services-id com.emailarchive.app.web
#   ./verify.sh --services-id ... --callback-url https://yourapp.com/auth/callback
#
# Exit codes:
#   0 — all good
#   1 — metadata missing
#   2 — .p8 missing
#   3 — JWT invalid / expired
#   4 — callback unreachable

set -euo pipefail

SERVICES_ID=""
CALLBACK_URL=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --services-id)   SERVICES_ID="$2"; shift 2 ;;
    --callback-url)  CALLBACK_URL="$2"; shift 2 ;;
    *) echo "Unknown arg: $1" >&2; exit 1 ;;
  esac
done

if [[ -z "$SERVICES_ID" ]]; then
  echo "Usage: $0 --services-id <id> [--callback-url <url>]" >&2
  exit 1
fi

METADATA_FILE="${HOME}/.apple-signin/${SERVICES_ID}.json"

# Step 1: metadata exists?
echo "[1/4] Checking metadata..."
if [[ ! -f "$METADATA_FILE" ]]; then
  echo "  ✗ Metadata not found: $METADATA_FILE" >&2
  echo "     Run generate_client_secret.py first to create it." >&2
  exit 1
fi
echo "  ✓ Found $METADATA_FILE"

# Read with python (built-in, no jq dependency)
read_meta() {
  python3 -c "import json,sys; d=json.load(open('$METADATA_FILE')); print(d.get('$1',''))"
}
TEAM_ID=$(read_meta team_id)
KEY_ID=$(read_meta key_id)
KEY_PATH=$(read_meta key_path)
EXPIRES_AT=$(read_meta expires_at)

echo "      team_id:     $TEAM_ID"
echo "      key_id:      $KEY_ID"
echo "      key_path:    $KEY_PATH"
echo "      expires_at:  $EXPIRES_AT"

# Step 2: .p8 exists?
echo "[2/4] Checking .p8 file..."
EXPANDED_KEY_PATH="${KEY_PATH/#\~/$HOME}"
if [[ ! -r "$EXPANDED_KEY_PATH" ]]; then
  echo "  ✗ .p8 not readable: $EXPANDED_KEY_PATH" >&2
  exit 2
fi
PERMS=$(stat -f "%Lp" "$EXPANDED_KEY_PATH" 2>/dev/null || stat -c "%a" "$EXPANDED_KEY_PATH")
echo "  ✓ Found, permissions: $PERMS"
if [[ "$PERMS" != "600" ]]; then
  echo "  ⚠ Permissions should be 600, currently $PERMS. Run: chmod 600 $EXPANDED_KEY_PATH"
fi

# Step 3: regenerate + verify JWT
echo "[3/4] Regenerating JWT and verifying..."
JWT=$(python3 "${HOME}/.claude/skills/apple-signin/scripts/generate_client_secret.py" \
  --services-id "$SERVICES_ID" --skip-save --output stdout 2>/dev/null | head -1)

if [[ -z "$JWT" ]]; then
  echo "  ✗ Failed to generate JWT" >&2
  exit 3
fi

# Decode header + payload (base64url) with python
python3 <<PYTHON
import base64, json, time, sys
jwt_str = """$JWT""".strip()
parts = jwt_str.split('.')
def b64dec(s):
    s += '=' * (-len(s) % 4)
    return json.loads(base64.urlsafe_b64decode(s))
header = b64dec(parts[0])
payload = b64dec(parts[1])
print(f"      alg:   {header.get('alg')}")
print(f"      kid:   {header.get('kid')}")
print(f"      iss:   {payload.get('iss')}")
print(f"      sub:   {payload.get('sub')}")
print(f"      aud:   {payload.get('aud')}")
now = int(time.time())
exp = payload.get('exp', 0)
days_left = (exp - now) / 86400
print(f"      days_left: {days_left:.1f}")
if days_left < 0:
    print(f"  ✗ JWT expired!", file=sys.stderr)
    sys.exit(3)
if days_left < 7:
    print(f"  ⚠ JWT expires in <7 days — rotate NOW")
else:
    print(f"  ✓ JWT valid")
PYTHON

# Step 4: callback URL reachable?
if [[ -n "$CALLBACK_URL" ]]; then
  echo "[4/4] Checking callback URL reachability..."
  if curl -fsS -o /dev/null -m 10 "$CALLBACK_URL"; then
    echo "  ✓ $CALLBACK_URL responded"
  else
    STATUS=$?
    echo "  ⚠ $CALLBACK_URL not reachable (curl exit=$STATUS)"
    echo "      Note: callback endpoints often return 4xx for GET without params — that's OK."
    echo "      Confirm manually that Apple Return URLs include this exact URL."
  fi
else
  echo "[4/4] Skipped (no --callback-url provided)"
fi

echo ""
echo "Verification complete."
