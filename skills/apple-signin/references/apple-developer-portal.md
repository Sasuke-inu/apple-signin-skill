# Apple Developer Portal — Step-by-Step

> 每個步驟都含「正確路徑」+「常見踩坑」+「完成條件」。照著做就不會迷路。

## Prerequisite

- Apple Developer Program 帳號（$99/年，已啟用）
- 瀏覽器：**Chrome 或 Firefox**（Safari 對 Developer Portal 有時會卡 session）

---

## Step 1 — 取得 Team ID

**路徑**: <https://developer.apple.com/account>

**動作**:
- 登入後頁面右上角會顯示 Team 名稱，下方有 10 字元英數字串（例：`94X38L6P37`）
- 這就是 **Team ID**（Apple 稱為 `iss` / issuer）

**完成條件**: 記下 `TEAM_ID = XXXXXXXXXX`

---

## Step 2 — 建立 App ID（Bundle ID）

**路徑**: <https://developer.apple.com/account/resources/identifiers/add/bundleId>

**動作**:
1. 左側選 `App IDs` → 右側選 `App` → `Continue`
2. 填入欄位：
   - **Platform**: 保持預設 `iOS, iPadOS, macOS, tvOS, watchOS, visionOS`
   - **Description**: 專案中文/英文名（例：`Email Archive`）
   - **Bundle ID**: 選 `Explicit`，填入反向域名（例：`com.emailarchive.app`）
3. **Capabilities** 往下找：
   - **Sign In with Apple** → 點左側 Enable toggle 打開
4. 右上角 `Continue` → `Register`

**踩坑警告**:
- ⚠️ Capabilities 是**很長的清單**，往下滑找 `Sign In with Apple`（字母 S 區段）
- ⚠️ Bundle ID **一旦註冊不可修改**，打錯要刪掉重建
- ⚠️ 下一頁會問 "Sign In with Apple: App ID Configuration"，選 **Enable as a primary App ID**

**完成條件**: Identifiers 列表看到新建的 App ID，Type = `App ID`

---

## Step 3 — 建立 Services ID（這是 OAuth Client ID）

**路徑**: <https://developer.apple.com/account/resources/identifiers/add/serviceId>

**動作 (Part A — 建立)**:
1. 左側選 `Services IDs` → `Continue`
2. 填入：
   - **Description**: `{專案名} Web`（例：`Email Archive Web`）
   - **Identifier**: App ID + `.web` 後綴（例：`com.emailarchive.app.web`）
3. `Continue` → `Register`

**動作 (Part B — Configure)**:
1. 回到 Identifiers 列表，點剛建立的 Services ID
2. 頁面會顯示 `Sign In with Apple` 的 checkbox → **勾起來**
3. 點 `Sign In with Apple` 右邊的 **Configure** 按鈕
4. 彈出 `Web Authentication Configuration` 對話框：
   - **Primary App ID**: 選 Step 2 建的 App ID（例：`com.emailarchive.app`）
   - **Domains and Subdomains**: 逗號分隔的網域（例：`myapp.com, app.myapp.com`）
     - 開發階段可填 Supabase 主機：`kitcvtudinsikrgstula.supabase.co`
     - ⚠️ 不需要加 `https://`
   - **Return URLs**: 完整 OAuth callback URL（例：`https://kitcvtudinsikrgstula.supabase.co/auth/v1/callback`）
     - ⚠️ 必須 `https://`（localhost 不被接受！）
5. `Next` → `Done` → 返回 Services ID 頁面點 `Continue` → `Save`

**踩坑警告**:
- ⚠️ Apple **不接受 `localhost`** 作為 Return URL。開發階段必須用 auth platform 的 hosted URL（Supabase/Firebase 的公開 callback），或用 ngrok 建立 https tunnel
- ⚠️ Services ID 的 Configure 是**兩段式**：先勾 checkbox → 再點 Configure → 填 domains
- ⚠️ Domains 要**精確**：寫 `myapp.com` 不會 cover `www.myapp.com`，需要分別加

**完成條件**: Services ID 頁面顯示 `Enabled` = ✓，Configure 欄位顯示 1 個 Primary App ID

---

## Step 4 — 建立 Key（下載 .p8）

**路徑**: <https://developer.apple.com/account/resources/authkeys/add>

**⚠️ 重要區分**:
```
Certificates, Identifiers & Profiles
├── Certificates   ← 不是這裡！（這是 APNs / code signing 用的）
├── Identifiers
├── Devices
├── Profiles
└── Keys           ← 要來這裡 ✓
```

**動作**:
1. 左側選 `Keys` → 右上角 `+`
2. 填入：
   - **Key Name**: `{專案名} Sign In`（例：`Email Archive Sign In`）
3. 勾選 **Sign In with Apple** → 點旁邊的 **Configure**
   - 選 Step 2 建的 App ID（作為 Primary App ID）
   - `Save`
4. 右上角 `Continue` → `Register`
5. **下載頁面**:
   - 點 **Download** → 下載 `AuthKey_XXXXXXXXXX.p8`
   - ⚠️ **只能下載一次！** 關掉頁面就再也拿不到了
   - 記下頁面顯示的 **Key ID**（10 字元，例：`G6RQ8F3M67`）
6. 確認下載後點 `Done`

**完成條件**:
- `.p8` 檔在 `~/Downloads/`（立刻搬到 `~/.apple-signin/` 並 `chmod 600`）
- 記下 `KEY_ID = XXXXXXXXXX`

**存放 `.p8` 的建議**:
```bash
mkdir -p ~/.apple-signin
mv ~/Downloads/AuthKey_*.p8 ~/.apple-signin/
chmod 600 ~/.apple-signin/AuthKey_*.p8
# 選用：另外上傳一份到 1Password / Bitwarden 作為備份
```

**踩坑警告**:
- ⚠️ 沒下載 `.p8` 就關頁面 → 必須回 Keys 列表 → Revoke 這把 key → 建新的
- ⚠️ Key 每個 Apple Developer 帳號上限 **2 把**（2022 起放寬）。超過要 Revoke 舊的
- ⚠️ Revoke key 後，舊的 Client Secret JWT 立刻失效，要重新產生並更新所有使用中的 service

---

## Quick check — 你現在手上應該有

```
TEAM_ID         = 10 字元（例：94X38L6P37）
BUNDLE_ID       = com.yourname.appname
SERVICES_ID     = com.yourname.appname.web
KEY_ID          = 10 字元（例：G6RQ8F3M67）
~/.apple-signin/AuthKey_{KEY_ID}.p8 = 檔案存在
```

全部有了 → 進 Phase 3 生 Client Secret。
