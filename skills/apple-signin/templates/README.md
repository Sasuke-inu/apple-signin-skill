# Apple Sign In — Code Templates

These are **templates to copy into target projects**, not executable code in this skill directory. Files are named `*.template` to prevent TypeScript / linter scanning (rename to `.tsx` / `.ts` when copied into a project with proper deps installed).

| File | Purpose | Target path in project |
|------|---------|----------------------|
| `nextjs-supabase-button.tsx.template` | Apple button for Next.js + Supabase | `src/components/apple-signin-button.tsx` |
| `nextjs-authjs-button.tsx.template` | Apple button for Next.js + Auth.js (NextAuth v5) | `src/components/apple-signin-button.tsx` |
| `auth-callback.ts.template` | PKCE OAuth callback (Supabase SSR) | `src/app/auth/callback/route.ts` |
| `web-apple-js-api.html` | Pure HTML + Apple JS API (no auth platform) | `public/sign-in.html` or page template |
| `custom-backend-exchange.ts.template` | Node.js backend exchanging code → id_token | `server/auth/apple.ts` |

## How to apply a template

```bash
# Supabase + Next.js example
cp ~/.claude/skills/apple-signin/templates/nextjs-supabase-button.tsx.template \
   ./src/components/apple-signin-button.tsx
cp ~/.claude/skills/apple-signin/templates/auth-callback.ts.template \
   ./src/app/auth/callback/route.ts
```

## Required deps per template

| Template | Dependencies |
|----------|--------------|
| `nextjs-supabase-button` | `@supabase/ssr`, `@supabase/supabase-js` |
| `nextjs-authjs-button` | `next-auth@beta` (v5) |
| `auth-callback` | `@supabase/ssr`, Next.js 15 App Router |
| `web-apple-js-api` | None (loads Apple CDN script) |
| `custom-backend-exchange` | `jsonwebtoken`, `jwks-rsa` |
