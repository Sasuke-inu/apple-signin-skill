# CLAUDE.md — Development guidelines for this repo

Loaded automatically by Claude Code when working inside `apple-signin-skill/`.

---

## What this repo is

A Claude Code **skill** that operationalises "Sign in with Apple" setup. The entry point is `skills/apple-signin/SKILL.md` — everything else supports it.

**The skill is the product.** README.md / this file / LICENSE are packaging.

---

## Core design invariants

### 1. The 7-phase workflow in SKILL.md

```
Phase 1 — Gather inputs
Phase 2 — Apple Developer Portal (5 objects)
Phase 3 — Generate Client Secret
Phase 4 — Configure auth platform
Phase 5 — Code integration
Phase 6 — Schedule renewal
Phase 7 — Verify
```

Users run phases top-to-bottom. Don't reorder or merge without updating every cross-reference.

### 2. The 5 Apple objects mental model

```
Team ID → App ID → Services ID → Key → Client Secret (JWT)
```

If Apple changes the Portal UI, update `references/apple-developer-portal.md` but keep the 5-object model.

### 3. Metadata file format (`~/.apple-signin/{services_id}.json`)

```json
{
  "team_id": "...",
  "services_id": "...",
  "key_id": "...",
  "key_path": "...",
  "last_rotated_at": "ISO-8601",
  "expires_at": "ISO-8601"
}
```

Rename a key → update `generate_client_secret.py` + `verify.sh` + `schedule_renewal_reminder.sh` together.

### 4. JWT parameters are Apple-mandated

- Algorithm: **ES256** (RS256 rejected)
- Max expiry: **15777000 seconds** (~6 months)
- Issuer: Team ID
- Subject: Services ID
- Audience: `https://appleid.apple.com`
- Key ID in JWT header (`kid`)

---

## Code conventions

### Bash scripts
- Always start with `set -euo pipefail`
- Quote variables: `"$VAR"`
- Use `mkdir -p` / `chmod 600` / `chmod 700`
- AppleScript via heredoc: `osascript <<APPLESCRIPT ... APPLESCRIPT`

### Python scripts
- Target Python 3.10+
- Use `pathlib.Path`
- Exit codes: 0 success / 1 dep missing / 2 file missing / 3 invalid args
- Save metadata with `chmod 600`

### Markdown
- Cross-reference with relative paths: `references/foo.md`
- Every step: action + completion condition + trap warning
- Code blocks under 30 lines — split longer examples into files

### Templates (`.template` suffix)
- TypeScript linters scan `.ts` / `.tsx` in skill dirs. `.template` suffix prevents spurious diagnostics.
- New template → document in `templates/README.md` AND `SKILL.md` Phase 5

---

## Testing before commit

```bash
# Bash syntax
bash -n skills/apple-signin/scripts/*.sh

# Python syntax + smoke test
python3 -c "import ast; ast.parse(open('skills/apple-signin/scripts/generate_client_secret.py').read())"
python3 skills/apple-signin/scripts/generate_client_secret.py --help

# Broken-link hunter
grep -rE 'references/|scripts/|templates/' skills/apple-signin/SKILL.md | \
  grep -oE '(references|scripts|templates)/[a-zA-Z0-9._/-]+' | sort -u | \
  while read p; do [ -e "skills/apple-signin/$p" ] || echo "BROKEN: $p"; done
```

---

## Security — never commit

- `.p8` files
- `~/.apple-signin/` contents
- generated JWTs
- anything matching `AuthKey_*`

`.gitignore` covers these. If you add a new credential input, document storage in `references/client-secret-jwt.md`.

---

## Versioning (`.claude-plugin/plugin.json`)

- Breaking changes (metadata schema, phase workflow, required CLI args) → major bump
- New platform adapter or template → minor bump
- Doc/bug fixes → patch bump

---

## When Apple changes things

1. Check `references/apple-developer-portal.md` against current Portal UI
2. Update step descriptions, preserve 5-object model
3. If Apple changes JWT requirements, update `references/client-secret-jwt.md` AND `generate_client_secret.py` together
4. Bump minor version

---

## Not in scope

- **iOS / macOS native apps** — use `ASAuthorizationAppleIDProvider`, different flow
- **Android** — Google handles Apple Sign In via WebView
- **Server-to-server revoke/delete webhooks** — separate skill territory

If a user asks for these, point them to Apple's docs.
