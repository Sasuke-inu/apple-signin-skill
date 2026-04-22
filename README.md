# Apple Sign In Skill for Claude Code

A plug-and-play skill that walks Claude Code through setting up **"Sign in with Apple"** on any new project — from Apple Developer Portal clicks to Client Secret JWT rotation.

> Turns the "Apple OAuth is documented across 10+ pages and breaks every 6 months" problem into a single `/apple-signin` invocation.

---

## What it does

Given any new webapp, this skill will:

1. **Walk you through the Apple Developer Portal** — Team ID, App ID, Services ID, Key, `.p8` download
2. **Generate the Client Secret JWT** (ES256, 6-month expiry) from your `.p8` file
3. **Configure your auth platform** — Supabase / Auth.js / Firebase / custom backend
4. **Drop in frontend templates** — Next.js button, PKCE callback, pure HTML Apple JS
5. **Schedule macOS Calendar reminders** for the mandatory 6-month rotation
6. **Verify the setup** end-to-end

Every new project becomes a 30-minute checklist instead of a day-long research expedition.

---

## Installation

### Option A — Symlink into `~/.claude/skills/` (fastest; tracks repo updates)

```bash
git clone https://github.com/YOUR_USERNAME/apple-signin-skill.git ~/Developer/apple-signin-skill
ln -sf ~/Developer/apple-signin-skill/skills/apple-signin ~/.claude/skills/apple-signin
```

After symlinking, open Claude Code and say "add Apple Sign In" — the skill loads automatically.

### Option B — Copy into `~/.claude/skills/` (static; no auto-sync)

```bash
git clone https://github.com/YOUR_USERNAME/apple-signin-skill.git
cp -R apple-signin-skill/skills/apple-signin ~/.claude/skills/apple-signin
```

### Option C — As a Claude Code plugin (when published to a marketplace)

```bash
/plugin marketplace add YOUR_USERNAME/apple-signin-skill
/plugin install apple-signin@apple-signin-skill
```

---

## Prerequisites

- macOS (Calendar reminder integration; scripts still work on Linux but skip reminders)
- Apple Developer Program account ($99/year)
- Python 3.10+ with `PyJWT[crypto]` and `cryptography`:
  ```bash
  pip install 'PyJWT[crypto]' cryptography
  ```

---

## Usage

### Full interactive setup (recommended for first project)

```bash
bash ~/.claude/skills/apple-signin/scripts/setup_wizard.sh
```

The wizard:
1. Asks for your Bundle ID, domain, auth platform
2. Walks you through the Apple Developer Portal
3. Collects Team ID / Key ID / `.p8` path
4. Generates the Client Secret JWT
5. Shows how to paste credentials into your auth platform
6. Schedules Calendar reminders
7. Runs end-to-end verification

### From inside Claude Code

Just say:

> "Add Apple Sign In to this project"

Claude invokes the skill and walks you through every step.

### Programmatic — generate Client Secret only

```bash
python3 ~/.claude/skills/apple-signin/scripts/generate_client_secret.py \
  --team-id 94X38L6P37 \
  --services-id com.yourname.app.web \
  --key-id G6RQ8F3M67 \
  --key-path ~/.apple-signin/AuthKey_G6RQ8F3M67.p8
```

After the first run, metadata is saved to `~/.apple-signin/{services_id}.json`. For rotation, only `--services-id` is required:

```bash
python3 ~/.claude/skills/apple-signin/scripts/generate_client_secret.py \
  --services-id com.yourname.app.web
```

---

## The 5 Apple objects you need

```
1. Team ID       ─── Your Apple Dev account ID (10 chars, top-right)
2. App ID        ─── Bundle ID + enable Sign In with Apple
3. Services ID   ─── OAuth Client ID for web
                     → must configure Primary App ID + Domains + Return URLs
4. Key           ─── Apple-signed Key, download .p8 (only once!) + Key ID
5. Client Secret ─── JWT signed with .p8, ES256, 6-month expiry
```

See `skills/apple-signin/references/apple-developer-portal.md` for every step with trap warnings.

---

## Directory layout

```
apple-signin-skill/
├── .claude-plugin/
│   └── plugin.json
├── skills/
│   └── apple-signin/
│       ├── SKILL.md
│       ├── references/
│       │   ├── apple-developer-portal.md
│       │   ├── client-secret-jwt.md
│       │   ├── platform-adapters.md
│       │   └── troubleshooting.md
│       ├── scripts/
│       │   ├── setup_wizard.sh
│       │   ├── generate_client_secret.py
│       │   ├── schedule_renewal_reminder.sh
│       │   └── verify.sh
│       └── templates/
│           ├── README.md
│           ├── nextjs-supabase-button.tsx.template
│           ├── nextjs-authjs-button.tsx.template
│           ├── auth-callback.ts.template
│           ├── custom-backend-exchange.ts.template
│           └── web-apple-js-api.html
├── CLAUDE.md
├── LICENSE
├── .gitignore
└── README.md
```

---

## Supported auth platforms

| Platform | Adapter | Auto-rotation |
|----------|---------|---------------|
| Supabase | ✅ | ❌ (manual re-paste) |
| Auth.js (NextAuth v5) | ✅ | ❌ (rotate env var) |
| Firebase Auth | ✅ | ✅ (Firebase handles) |
| Custom backend | ✅ | via your CI |

---

## The rotation problem

Apple requires the Client Secret JWT to expire within 6 months. Miss the rotation and every Apple login breaks with no warning.

This skill solves it by:
1. Generating the JWT with exactly 6 months expiry
2. Saving metadata so future rotations need only one flag
3. Scheduling two macOS Calendar events (7 days + 1 day before expiry) with the rotation command
4. Providing a verify script to check any time

---

## License

MIT — see [LICENSE](./LICENSE).

---

## Contributing

See [CLAUDE.md](./CLAUDE.md) for the invariants and testing checklist.

---

Generated with [Claude Code](https://claude.com/claude-code).
