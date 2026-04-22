---
name: apple-signin
description: End-to-end workflow for setting up "Sign in with Apple" on any new project. Covers Apple Developer Portal (App ID / Services ID / Key / .p8), Client Secret JWT generation (ES256, 6-month rotation), platform integration (Supabase / Auth.js / Firebase / custom), Next.js code templates, and automatic calendar reminder for renewal.
---

# Apple Sign In — Plug-and-Play Setup Skill

> 底層邏輯：Apple Sign In 的所有麻煩都在「Apple Developer Portal 的 5 個物件」＋「一支 6 個月就過期的 JWT」。這個 skill 把整個流程固化成可重複執行的 SOP，避免每次新專案都踩相同的坑。

## When to invoke

- 使用者說「加 Apple 登入」「apple sign in」「sign in with apple」
- 使用者剛建立新的 webapp 並開始設定 auth providers
- 使用者的 Apple Client Secret 快到期（6 個月輪替）
- 使用者看到 Apple OAuth 失敗錯誤（`invalid_client`, `invalid_grant`）

## The 5 Apple Developer Portal Objects (critical model)

整個 Apple Sign In 最容易卡關的地方是「搞不清楚有哪幾個物件要建」。記住：**5 個物件，順序不能錯**。

```
1. Team ID        ─── 已存在（右上角10字元）     ─── Apple Developer Account 自帶
2. App ID         ─── 要建                      ─── Bundle ID (com.foo.app)        + Sign In with Apple capability
3. Services ID    ─── 要建                      ─── Client ID for web (com.foo.app.web)
                                                + Primary App ID = 上面的 App ID
                                                + Domains + Return URLs
4. Key            ─── 要建                      ─── 關聯 App ID, 下載 .p8 檔       + Key ID (10字元)
5. Client Secret  ─── 從 .p8 產生的 JWT          ─── ES256 簽署, 6個月過期
```

**常見踩坑**:
- 跑去 `Certificates` 建東西 → 錯！要去 `Keys`
- 先建 Key 再建 App ID → 錯！必須 App ID 先行（Key 要選 App ID）
- `.p8` 檔關掉頁面沒下載 → 只能下載一次，要重建 Key
- Client Secret 不能超過 6 個月（Apple 強制）
- Services ID 忘記 Configure Return URLs → OAuth callback 會失敗

## Workflow (execute top-to-bottom)

### Phase 1 — Gather inputs (2 min)

問使用者這幾個問題，全部取得再動手：

1. **專案反向域名**（例：`com.yourname.appname`）→ 決定 Bundle ID
2. **網站最終 domain**（例：`myapp.vercel.app` 或 `localhost` for dev）
3. **OAuth callback URL**（看 auth platform）:
   - Supabase: `https://{project_ref}.supabase.co/auth/v1/callback`
   - Auth.js (NextAuth): `https://{domain}/api/auth/callback/apple`
   - Firebase: `https://{project}.firebaseapp.com/__/auth/handler`
   - 自建: `https://{domain}/auth/apple/callback`
4. **Auth platform**（Supabase / Auth.js / Firebase / Custom Backend）
5. **已有 Apple Developer 帳號？**（$99/year，未有需要先申請）

### Phase 2 — Apple Developer Portal (15 min)

跟著 **`references/apple-developer-portal.md`** 逐步操作。核心 4 步：

1. 記下 Team ID（developer.apple.com/account 右上角）
2. 建 App ID → 填 Bundle ID，勾 Sign In with Apple capability
3. 建 Services ID → 填 Identifier（加 `.web` 後綴）→ Configure → 填 Domains + Return URLs
4. 建 Key → 勾 Sign In with Apple → Configure 選 App ID → Register → **立刻下載 .p8**

產出：
- `TEAM_ID` (10 字元)
- `BUNDLE_ID` (例：`com.emailarchive.app`)
- `SERVICES_ID` (例：`com.emailarchive.app.web`) ← 這是 OAuth Client ID
- `KEY_ID` (10 字元)
- `AuthKey_XXXXXXXXXX.p8` 檔案（存放到 `~/.apple-signin/` 或 1Password）

### Phase 3 — Generate Client Secret (30 sec)

執行 skill 內附的腳本：

```bash
python3 ~/.claude/skills/apple-signin/scripts/generate_client_secret.py \
  --team-id 94X38L6P37 \
  --services-id com.emailarchive.app.web \
  --key-id G6RQ8F3M67 \
  --key-path ~/Downloads/AuthKey_G6RQ8F3M67.p8
```

輸出：
- `CLIENT_SECRET` (JWT 字串)
- `EXPIRES_AT` (ISO 日期，6 個月後)
- 自動儲存到 `~/.apple-signin/{services_id}.json`

### Phase 4 — Configure auth platform (5 min)

根據使用者的 platform 跟著 **`references/platform-adapters.md`** 做：

| Platform | 填入欄位 |
|----------|---------|
| Supabase | Dashboard → Auth → Providers → Apple → Services ID + Secret Key |
| Auth.js | `AUTH_APPLE_ID` + `AUTH_APPLE_SECRET` 環境變數 |
| Firebase | Auth → Sign-in method → Apple → Services ID + Key ID + Team ID + .p8 內容 |
| Custom | 自建 OAuth client，實作 `/auth/apple/callback` |

### Phase 5 — Code integration (10 min)

根據使用者的前端 stack 使用 **`templates/`** 目錄下的模板：

- `templates/nextjs-supabase-button.tsx.template` — Next.js + Supabase + Apple button
- `templates/nextjs-authjs-button.tsx.template` — Next.js + Auth.js
- `templates/web-apple-js-api.html` — 純 HTML + Apple JS API
- `templates/auth-callback.ts.template` — PKCE callback handler
- `templates/custom-backend-exchange.ts.template` — 自建後端 OAuth 交換

> 📝 Templates 檔名有 `.template` 後綴以避免 skill 目錄被 TS linter 掃描。`cp` 到目標專案時把 `.template` 去掉即可。

### Phase 6 — Schedule renewal (10 sec)

```bash
bash ~/.claude/skills/apple-signin/scripts/schedule_renewal_reminder.sh \
  --services-id com.emailarchive.app.web \
  --expires-at 2026-10-18
```

這會：
- 在 macOS Calendar 建立事件（到期前 7 天 + 1 天提醒）
- 在 `~/.apple-signin/rotations.log` 記錄到期日

### Phase 7 — Verify (2 min)

```bash
bash ~/.claude/skills/apple-signin/scripts/verify.sh \
  --services-id com.emailarchive.app.web \
  --callback-url https://your-app.com/auth/callback
```

這會：
1. 檢查 JWT 簽章是否有效
2. 檢查 JWT 是否未過期
3. 模擬 Apple 的 OAuth initiate request，確認 redirect 到 Apple
4. 列出待使用者手動完成的互動步驟

## Output format expected

當 skill 執行完，使用者應該拿到：

```
~/.apple-signin/
  ├── com.emailarchive.app.web.json      # Service metadata (team_id, key_id, services_id, expires_at)
  ├── AuthKey_G6RQ8F3M67.p8               # Apple private key (chmod 600)
  ├── rotations.log                        # All past/future rotations
  └── README.md                            # Generated SOP specific to this project
```

## Failure-mode playbook

| 症狀 | 根因 | 對齊動作 |
|------|------|---------|
| `invalid_client` | Services ID 打錯 / 未啟用 Sign In with Apple | 回 Identifiers 確認 Services ID 有勾選 capability |
| `invalid_grant` | Client Secret 過期 / Redirect URL 不符 | 重跑 Phase 3，或回 Services ID Configure 確認 Return URLs |
| `No identifiers available` 建 Key 時 | 沒建 App ID | 先跑 Phase 2 Step 2 建 App ID |
| `.p8 not found` | 檔案丟了 | 回 Keys → Revoke 舊 key → 建新 key → 重下載 |
| Callback 回來但 user 是 `null` | Scope 沒勾 email/name | 第一次登入才會回傳，需 Apple 後台 revoke 後重試 |
| Safari 無法登入 | Apple JS API 的 ITP 限制 | 改用 `usePopup: false` 走 full-page redirect |

## References (read on-demand)

- `references/apple-developer-portal.md` — 逐步 Portal 操作（含截圖說明）
- `references/client-secret-jwt.md` — JWT payload 結構、ES256 原理、rotation 策略
- `references/platform-adapters.md` — 各 auth platform 的設定介面與欄位對應
- `references/troubleshooting.md` — 擴充 failure mode playbook
- `scripts/generate_client_secret.py` — Client Secret JWT 生成器
- `scripts/schedule_renewal_reminder.sh` — 日曆提醒建立
- `scripts/verify.sh` — 設定健檢
- `templates/*.template | *.html` — 前後端程式碼模板（見 `templates/README.md`）

## Closed-loop checklist (before claiming done)

- [ ] Team ID / Bundle ID / Services ID / Key ID 全部記錄到 `~/.apple-signin/{services_id}.json`
- [ ] `.p8` 檔案存在且 `chmod 600`
- [ ] Client Secret JWT 已生成且寫入 auth platform
- [ ] Return URL 已加入 Services ID Configure
- [ ] 前端 Apple button 已實作並在 dev 環境點擊可跳轉到 `appleid.apple.com`
- [ ] Callback URL 可交換 code → session（測試過一次登入成功）
- [ ] Calendar 已建立到期前 7 天提醒
- [ ] `~/.apple-signin/rotations.log` 已寫入此次到期日

> 因為信任所以簡單：這個 skill 把「Apple 官方文件散落 10+ 頁」凝練成一條可重複執行的閉環，每個新專案只要跑一遍 Phase 1–7 就收工。
