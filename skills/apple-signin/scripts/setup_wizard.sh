#!/usr/bin/env bash
# Apple Sign In interactive setup wizard.
#
# Walks user through Phase 1-7 from SKILL.md, prompting for each input
# and executing the generation + reminder scripts.
#
# Usage:
#   bash ~/.claude/skills/apple-signin/scripts/setup_wizard.sh

set -euo pipefail

SKILL_DIR="${HOME}/.claude/skills/apple-signin"
APPLE_DIR="${HOME}/.apple-signin"
mkdir -p "$APPLE_DIR"
chmod 700 "$APPLE_DIR"

say() { printf "\n\033[1;34m==> %s\033[0m\n" "$*"; }
ask() { local var="$1"; local prompt="$2"; local default="${3:-}"
  if [[ -n "$default" ]]; then
    read -r -p "$(printf "    %s [%s]: " "$prompt" "$default")" value
    eval "$var=\"\${value:-$default}\""
  else
    read -r -p "$(printf "    %s: " "$prompt")" value
    eval "$var=\"\$value\""
  fi
}

say "Apple Sign In Setup Wizard"
echo "This walks you through Phase 1–7 from SKILL.md."
echo "Reference: cat $SKILL_DIR/SKILL.md"

# Phase 1 — Gather inputs
say "Phase 1 / Gather inputs"
ask PROJECT_NAME "Project name (short)" "myapp"
ask BUNDLE_ID "Bundle ID (reverse domain, e.g. com.yourname.myapp)"
DEFAULT_SERVICES_ID="${BUNDLE_ID}.web"
ask SERVICES_ID "Services ID (web OAuth client ID)" "$DEFAULT_SERVICES_ID"
ask DOMAIN "Primary webapp domain (no https://)" "localhost"

echo "    Platform options: supabase, authjs, firebase, custom"
ask PLATFORM "Auth platform" "supabase"

DEFAULT_CALLBACK=""
case "$PLATFORM" in
  supabase)
    ask SUPABASE_REF "Supabase project ref (from dashboard URL)"
    DEFAULT_CALLBACK="https://${SUPABASE_REF}.supabase.co/auth/v1/callback"
    ;;
  authjs)
    DEFAULT_CALLBACK="https://${DOMAIN}/api/auth/callback/apple"
    ;;
  firebase)
    ask FIREBASE_PROJECT "Firebase project ID"
    DEFAULT_CALLBACK="https://${FIREBASE_PROJECT}.firebaseapp.com/__/auth/handler"
    ;;
  custom)
    DEFAULT_CALLBACK="https://${DOMAIN}/auth/apple/callback"
    ;;
  *)
    echo "Unknown platform: $PLATFORM" >&2; exit 1 ;;
esac

ask CALLBACK_URL "OAuth callback URL (put this in Apple Return URLs)" "$DEFAULT_CALLBACK"

# Phase 2 — Apple Developer Portal
say "Phase 2 / Apple Developer Portal"
cat <<INSTRUCTIONS
    Open browser and complete these steps (full details: $SKILL_DIR/references/apple-developer-portal.md):

    1. https://developer.apple.com/account  → note Team ID (top right, 10 chars)
    2. https://developer.apple.com/account/resources/identifiers/add/bundleId
       → Create App ID with Bundle ID = $BUNDLE_ID, enable "Sign In with Apple"
    3. https://developer.apple.com/account/resources/identifiers/add/serviceId
       → Create Services ID = $SERVICES_ID
       → Configure → Primary App ID = $BUNDLE_ID
       → Domains = $DOMAIN
       → Return URLs = $CALLBACK_URL
    4. https://developer.apple.com/account/resources/authkeys/add
       → Create Key, enable Sign In with Apple, download .p8 to ~/Downloads/
       → Note Key ID (10 chars)

    Press ENTER when done.
INSTRUCTIONS
read -r

ask TEAM_ID "Team ID (10 chars)"
ask KEY_ID "Key ID (10 chars)"

DEFAULT_P8="${HOME}/Downloads/AuthKey_${KEY_ID}.p8"
ask P8_SOURCE ".p8 file source path" "$DEFAULT_P8"

# Move & chmod .p8
if [[ ! -f "$P8_SOURCE" ]]; then
  echo "ERROR: .p8 not found: $P8_SOURCE" >&2
  exit 2
fi
P8_DEST="${APPLE_DIR}/AuthKey_${KEY_ID}.p8"
if [[ "$P8_SOURCE" != "$P8_DEST" ]]; then
  cp "$P8_SOURCE" "$P8_DEST"
  echo "    Copied to $P8_DEST"
fi
chmod 600 "$P8_DEST"

# Phase 3 — Generate Client Secret
say "Phase 3 / Generate Client Secret JWT"
OUTPUT_JSON=$(python3 "$SKILL_DIR/scripts/generate_client_secret.py" \
  --team-id "$TEAM_ID" \
  --services-id "$SERVICES_ID" \
  --key-id "$KEY_ID" \
  --key-path "$P8_DEST" \
  --output json)

CLIENT_SECRET=$(echo "$OUTPUT_JSON" | python3 -c "import json,sys;print(json.load(sys.stdin)['client_secret'])")
EXPIRES_AT=$(echo "$OUTPUT_JSON" | python3 -c "import json,sys;print(json.load(sys.stdin)['expires_at'][:10])")

echo "    ✓ Client Secret generated. Expires: $EXPIRES_AT"

# Phase 4 — Platform adapter instructions
say "Phase 4 / Configure auth platform"
cat <<PLATFORM_INSTRUCTIONS
    Platform = $PLATFORM

    Client Secret (copy this):
    ---CUT---
$CLIENT_SECRET
    ---CUT---

    Fields to fill:
      - Client ID / Services ID: $SERVICES_ID
      - Client Secret / Secret Key: (above)
      - Redirect URL: $CALLBACK_URL

PLATFORM_INSTRUCTIONS

case "$PLATFORM" in
  supabase)
    echo "    Open: https://supabase.com/dashboard/project/${SUPABASE_REF}/auth/providers"
    echo "    → Enable Apple → paste Services ID + Secret Key → Save"
    ;;
  authjs)
    echo "    Add to .env.local:"
    echo "      AUTH_APPLE_ID=$SERVICES_ID"
    echo "      AUTH_APPLE_SECRET=$CLIENT_SECRET"
    ;;
  firebase)
    echo "    Open: https://console.firebase.google.com/project/${FIREBASE_PROJECT}/authentication/providers"
    echo "    → Apple → Services ID + Team ID + Key ID + paste .p8 contents ($P8_DEST)"
    ;;
  custom)
    echo "    See: $SKILL_DIR/references/platform-adapters.md (Supertokens section)"
    ;;
esac

read -r -p "    Press ENTER when auth platform is configured..."

# Phase 5 — Code templates
say "Phase 5 / Code templates"
echo "    Copy the appropriate template into your project:"
ls "$SKILL_DIR/templates/"
echo ""
echo "    Most common: templates/nextjs-${PLATFORM}-button.tsx (if exists)"

# Phase 6 — Schedule reminders
say "Phase 6 / Schedule rotation reminders"
bash "$SKILL_DIR/scripts/schedule_renewal_reminder.sh" \
  --services-id "$SERVICES_ID" \
  --expires-at "$EXPIRES_AT"

# Phase 7 — Verify
say "Phase 7 / Verify"
bash "$SKILL_DIR/scripts/verify.sh" \
  --services-id "$SERVICES_ID" \
  --callback-url "$CALLBACK_URL"

# Generate project-specific README
cat > "${APPLE_DIR}/${SERVICES_ID}-README.md" <<EOF
# Apple Sign In — $PROJECT_NAME

Set up on $(date -u +%Y-%m-%d).

## Credentials (stored in ~/.apple-signin/${SERVICES_ID}.json)

- Team ID: $TEAM_ID
- Bundle ID: $BUNDLE_ID
- Services ID (Client ID): $SERVICES_ID
- Key ID: $KEY_ID
- .p8 path: $P8_DEST
- Platform: $PLATFORM
- Callback URL: $CALLBACK_URL

## Next rotation

- **Expires**: $EXPIRES_AT
- Calendar reminders set for 7 days before + 1 day before
- To rotate:
  \`\`\`bash
  python3 ~/.claude/skills/apple-signin/scripts/generate_client_secret.py --services-id $SERVICES_ID
  \`\`\`
  Then paste the new JWT into the auth platform.

## Verify anytime

\`\`\`bash
bash ~/.claude/skills/apple-signin/scripts/verify.sh --services-id $SERVICES_ID
\`\`\`
EOF

say "✓ Setup complete!"
echo "    Project README: ${APPLE_DIR}/${SERVICES_ID}-README.md"
