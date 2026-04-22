# Platform Adapters — 在各 auth 平台設定 Apple

每個平台填的欄位略有不同。下面是對應表：

| 平台欄位名 | 對應 Apple 物件 |
|-----------|---------------|
| Client ID / Services ID | Services ID（`com.xxx.app.web`） |
| Client Secret / Secret Key | 6 個月 JWT |
| Team ID | Team ID（10 字元） |
| Key ID | Key ID（10 字元） |
| Private Key / .p8 | `AuthKey_XXXXXXXXXX.p8` 檔案內容 |
| Redirect URL / Callback URL | OAuth callback URL（平台提供） |

---

## Supabase

**Dashboard 路徑**: `https://supabase.com/dashboard/project/{project_ref}/auth/providers`

**設定步驟**:
1. Authentication → Providers → **Apple** → Enable
2. 填入：
   - **Services ID (Client ID)**: `com.xxx.app.web`
   - **Secret Key**: 生成的 JWT（整串貼入）
3. **Redirect URL**（頁面上方顯示，要複製到 Apple Services ID 的 Return URLs）:
   ```
   https://{project_ref}.supabase.co/auth/v1/callback
   ```
4. Save

**前端呼叫**:
```typescript
const { error } = await supabase.auth.signInWithOAuth({
  provider: 'apple',
  options: { redirectTo: `${location.origin}/auth/callback` }
})
```

**Callback route（App Router）**:
```typescript
// src/app/auth/callback/route.ts
import { createServerClient } from '@supabase/ssr'
import { cookies } from 'next/headers'
import { NextResponse } from 'next/server'

export async function GET(request: Request) {
  const { searchParams, origin } = new URL(request.url)
  const code = searchParams.get('code')
  const next = searchParams.get('next') ?? '/'
  if (code) {
    const supabase = createServerClient(
      process.env.NEXT_PUBLIC_SUPABASE_URL!,
      process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY!,
      { cookies: { getAll: () => (await cookies()).getAll(), setAll: () => {} } }
    )
    const { error } = await supabase.auth.exchangeCodeForSession(code)
    if (!error) return NextResponse.redirect(`${origin}${next}`)
  }
  return NextResponse.redirect(`${origin}/login?error=auth_error`)
}
```

---

## Auth.js (NextAuth v5)

**環境變數** (`.env.local`):
```bash
AUTH_APPLE_ID=com.xxx.app.web
AUTH_APPLE_SECRET=eyJhbGci...   # 生成的 JWT
```

**Provider 設定** (`auth.ts`):
```typescript
import NextAuth from 'next-auth'
import Apple from 'next-auth/providers/apple'

export const { auth, handlers, signIn, signOut } = NextAuth({
  providers: [Apple],
})
```

**Callback URL（要填進 Apple Services ID Return URLs）**:
```
https://yourapp.com/api/auth/callback/apple
```

**前端登入按鈕**:
```typescript
import { signIn } from '@/auth'

<form action={async () => { 'use server'; await signIn('apple') }}>
  <button>Sign in with Apple</button>
</form>
```

**⚠️ Auth.js 限制**: Auth Secret 要**自己定期更新環境變數**（沒有 dashboard UI），建議寫 CI job 每 5 個月自動 rotate。

---

## Firebase Auth

**Console 路徑**: `https://console.firebase.google.com/project/{project}/authentication/providers`

**設定步驟**:
1. Authentication → Sign-in method → Add provider → **Apple**
2. 填入：
   - **Services ID**: `com.xxx.app.web`
   - **Apple Team ID**: `94X38L6P37`
   - **Key ID**: `G6RQ8F3M67`
   - **Private Key**: 直接貼 `.p8` 檔案內容（包含 `-----BEGIN PRIVATE KEY-----` 那幾行）
3. Save

**Callback URL（填進 Apple）**:
```
https://{project}.firebaseapp.com/__/auth/handler
```

**⚠️ Firebase 優勢**: Firebase **自己管理 JWT 輪替**（你只給 `.p8`，Firebase 內部每 6 月自動重簽）。這是 Firebase 比 Supabase / Auth.js 好的地方。

**前端呼叫（JS SDK）**:
```typescript
import { getAuth, OAuthProvider, signInWithPopup } from 'firebase/auth'

const provider = new OAuthProvider('apple.com')
provider.addScope('email')
provider.addScope('name')
await signInWithPopup(getAuth(), provider)
```

---

## Clerk

**Dashboard 路徑**: `https://dashboard.clerk.com/apps/{app}/instances/{inst}/user-authentication/social-connections`

**設定步驟**:
1. User & Authentication → Social Connections → **Apple** → Enable
2. Clerk 會顯示 Callback URL（複製到 Apple Services ID）
3. 填入 Services ID、Team ID、Key ID、`.p8` 內容
4. Clerk 會自動處理 JWT 輪替

---

## Supertokens (自建 OAuth backend)

**核心邏輯**（任何自建後端都這樣）:

1. **前端**用 Apple JS API 或 `Sign in with Apple` button 發起登入
2. Apple 重定向回 `https://yourapp.com/auth/apple/callback?code=xxx&state=xxx`
3. 後端收到 `code` → 呼叫 Apple Token endpoint：
   ```http
   POST https://appleid.apple.com/auth/token
   Content-Type: application/x-www-form-urlencoded

   client_id=com.xxx.app.web
   &client_secret={JWT}
   &code={code}
   &grant_type=authorization_code
   &redirect_uri=https://yourapp.com/auth/apple/callback
   ```
4. Apple 回傳 `id_token`（JWT）—解碼取得 `sub`（Apple User ID）、`email`
5. 建立/查詢使用者 → 發 session

**範例 (Node.js)**:
```typescript
import jwt from 'jsonwebtoken'
import fs from 'node:fs'

function generateAppleClientSecret() {
  const privateKey = fs.readFileSync(process.env.APPLE_P8_PATH!, 'utf8')
  return jwt.sign(
    {
      iss: process.env.APPLE_TEAM_ID!,
      iat: Math.floor(Date.now() / 1000),
      exp: Math.floor(Date.now() / 1000) + 15777000,
      aud: 'https://appleid.apple.com',
      sub: process.env.APPLE_SERVICES_ID!,
    },
    privateKey,
    { algorithm: 'ES256', keyid: process.env.APPLE_KEY_ID! }
  )
}

export async function exchangeAppleCode(code: string, redirectUri: string) {
  const body = new URLSearchParams({
    client_id: process.env.APPLE_SERVICES_ID!,
    client_secret: generateAppleClientSecret(),
    code,
    grant_type: 'authorization_code',
    redirect_uri: redirectUri,
  })
  const res = await fetch('https://appleid.apple.com/auth/token', {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body,
  })
  if (!res.ok) throw new Error(`Apple token exchange failed: ${res.status}`)
  return res.json() as Promise<{ access_token: string; id_token: string; refresh_token?: string }>
}
```

---

## iOS / macOS Native

用 `ASAuthorizationAppleIDProvider`（不需要 Services ID / JWT！）。原生 app 直接用 Bundle ID 走 Apple 內建流程。此 skill **不涵蓋**原生 app。
