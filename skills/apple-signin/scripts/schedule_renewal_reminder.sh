#!/usr/bin/env bash
# Create macOS Calendar reminders for Apple Client Secret rotation.
#
# Creates two reminders:
#   1. 7 days before expiry (pre-warning)
#   2. 1 day before expiry (final warning)
#
# Usage:
#   ./schedule_renewal_reminder.sh \
#       --services-id com.emailarchive.app.web \
#       --expires-at 2026-10-18
#
# Requires: osascript (built into macOS), Calendar.app authorized for automation.

set -euo pipefail

SERVICES_ID=""
EXPIRES_AT=""
CALENDAR_NAME="${APPLE_SIGNIN_CALENDAR:-Home}"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --services-id) SERVICES_ID="$2"; shift 2 ;;
    --expires-at)  EXPIRES_AT="$2";  shift 2 ;;
    --calendar)    CALENDAR_NAME="$2"; shift 2 ;;
    *) echo "Unknown arg: $1" >&2; exit 1 ;;
  esac
done

if [[ -z "$SERVICES_ID" || -z "$EXPIRES_AT" ]]; then
  echo "Usage: $0 --services-id <id> --expires-at YYYY-MM-DD [--calendar <name>]" >&2
  exit 1
fi

# Validate date format
if ! date -j -f "%Y-%m-%d" "$EXPIRES_AT" "+%s" >/dev/null 2>&1; then
  echo "ERROR: --expires-at must be YYYY-MM-DD format" >&2
  exit 1
fi

EXPIRES_EPOCH=$(date -j -f "%Y-%m-%d" "$EXPIRES_AT" "+%s")
PRE_WARN_EPOCH=$((EXPIRES_EPOCH - 7 * 86400))
FINAL_WARN_EPOCH=$((EXPIRES_EPOCH - 1 * 86400))

PRE_WARN_DATE=$(date -r "$PRE_WARN_EPOCH" "+%Y-%m-%d")
FINAL_WARN_DATE=$(date -r "$FINAL_WARN_EPOCH" "+%Y-%m-%d")

# Compose AppleScript to create calendar events
create_event() {
  local date_str="$1"
  local title="$2"
  local notes="$3"
  local year=$(echo "$date_str" | cut -d- -f1)
  local month=$(echo "$date_str" | cut -d- -f2 | sed 's/^0//')
  local day=$(echo "$date_str" | cut -d- -f3 | sed 's/^0//')

  osascript <<APPLESCRIPT
tell application "Calendar"
  tell calendar "$CALENDAR_NAME"
    set startDate to current date
    set year of startDate to $year
    set month of startDate to $month
    set day of startDate to $day
    set hours of startDate to 10
    set minutes of startDate to 0
    set seconds of startDate to 0
    set endDate to startDate + 1800 -- 30 minutes
    make new event with properties {summary:"$title", start date:startDate, end date:endDate, description:"$notes"}
  end tell
end tell
APPLESCRIPT
}

PRE_NOTES="Apple Sign In Client Secret rotation — PRE-WARNING\\n\\nServices ID: $SERVICES_ID\\nExpires: $EXPIRES_AT (7 days from today)\\n\\nAction:\\n  python3 ~/.claude/skills/apple-signin/scripts/generate_client_secret.py --services-id $SERVICES_ID\\n\\nThen update auth platform with new JWT."

FINAL_NOTES="Apple Sign In Client Secret rotation — FINAL WARNING\\n\\nServices ID: $SERVICES_ID\\nExpires TOMORROW: $EXPIRES_AT\\n\\nAction NOW:\\n  python3 ~/.claude/skills/apple-signin/scripts/generate_client_secret.py --services-id $SERVICES_ID\\n\\nPASTE new JWT into auth platform (Supabase/Firebase/Auth.js)."

echo "Creating pre-warning reminder for $PRE_WARN_DATE..."
if create_event "$PRE_WARN_DATE" "🟠 Apple Secret rotation — 7 days left ($SERVICES_ID)" "$PRE_NOTES"; then
  echo "  ✓ Created"
else
  echo "  ✗ Failed. Check: System Settings → Privacy → Automation → Terminal → Calendar" >&2
fi

echo "Creating final-warning reminder for $FINAL_WARN_DATE..."
if create_event "$FINAL_WARN_DATE" "🔴 Apple Secret EXPIRES TOMORROW ($SERVICES_ID)" "$FINAL_NOTES"; then
  echo "  ✓ Created"
else
  echo "  ✗ Failed. Check: System Settings → Privacy → Automation → Terminal → Calendar" >&2
fi

# Also append to rotations.log
METADATA_DIR="${HOME}/.apple-signin"
mkdir -p "$METADATA_DIR"
{
  echo "$(date -u +%Y-%m-%dT%H:%M:%SZ)  scheduled_reminder  services_id=$SERVICES_ID  expires_at=$EXPIRES_AT"
} >> "$METADATA_DIR/rotations.log"

echo ""
echo "Done. Two reminders scheduled in Calendar ($CALENDAR_NAME):"
echo "  - $PRE_WARN_DATE  (7 days before)"
echo "  - $FINAL_WARN_DATE  (1 day before)"
echo ""
echo "To rotate: python3 ~/.claude/skills/apple-signin/scripts/generate_client_secret.py --services-id $SERVICES_ID"
