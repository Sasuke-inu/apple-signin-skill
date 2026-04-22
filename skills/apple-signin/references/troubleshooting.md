# Troubleshooting — Apple Sign In failure modes

## OAuth initiate stage（點按鈕沒跳轉）

### 症狀：按按鈕沒反應 / 跳出錯誤頁面

| 可能原因 | 檢查方式 | 修復 |
|---------|---------|-----|
| Services ID 打錯 | `console.log(servicesId)` 對照 Apple Portal | 改正 env var |
| Services ID 未啟用 Sign In with Apple | Identifiers → Services ID → 確認 checkbox | 勾選 + Configure |
| Primary App ID 未關聯 | Services ID Configure → 檢查 Primary App ID | 選 App ID，Save |
| Domain 未加入 | Services ID Configure → Domains | 加入當前 domain |

### 症狀：跳轉到 Apple 但顯示 `invalid_client`

- Services ID 字串錯誤 → 對照 env var 與 Apple Portal
- Services ID 被 disable → Portal 檢查狀態

---

## OAuth callback stage（從 Apple 跳回來失敗）

### 症狀：`invalid_grant`

| 原因 | 修復 |
|------|-----|
| Client Secret JWT 過期 | 重跑 `generate_client_secret.py`，更新 auth platform |
| Client Secret `iss` 錯誤（不是 Team ID） | 檢查 payload，重新生成 |
| `redirect_uri` 不匹配 | Apple 接收的 redirect URL 必須**完全相等**於 Services ID 配置的 Return URL（含大小寫） |
| `code` 過期 | Apple `code` 只能用一次、且約 5 分鐘內過期。不要在開發時 console.log 後手動 curl |

### 症狀：`invalid_client`（exchange 階段）

- Client Secret 簽章錯誤：`.p8` 跟 Key ID 不匹配 → 重下 `.p8` 或確認 Key ID
- `kid` header 沒帶 → JWT 要有 `{"kid": "G6RQ8F3M67"}`

---

## User data stage

### 症狀：第一次登入拿到 `name` / `email`，第二次 null

**這是 Apple 的設計，不是 bug**。Apple 只在**首次授權**時回傳完整 user 資料，之後永遠 null。

**修復方案**:
1. **首次登入立刻存到資料庫**：callback 收到 user 資料後立刻 upsert 到 `profiles` table
2. **測試用**：如果要重新拿到資料，進 iPhone 設定 → Apple ID → Sign in with Apple → 找到你的 app → 停止使用 Apple ID。下次登入會被視為首次授權

### 症狀：`email` 是 `xxxxxxxxxx@privaterelay.appleid.com`

使用者選了 **Hide My Email**。這是 Apple 的 relay email，所有寄到這地址的信會自動轉發到使用者真實 email。

- 你的系統要接受這種 email 作為 primary email
- **不可當作** user identifier 去 merge 帳號—應該用 `sub`（Apple User ID）

### 症狀：寄信到 `privaterelay.appleid.com` 被退回

必須在 Apple Developer Portal 註冊你的寄件網域作為 **Communication Email** trusted sender：
- Services → Sign in with Apple for Email Communication → Add email domain

---

## Client Secret 生成失敗

### 症狀：`InvalidKey: Could not deserialize key`

- `.p8` 檔內容損毀 → 重下載（要先 Revoke key → 建新 key）
- 讀取 `.p8` 時 binary mode：Python 要 `open(path).read()` 不是 `.read_bytes()`

### 症狀：`Algorithm not allowed` (ES256)

- PyJWT 沒裝 crypto extras → `pip install 'PyJWT[crypto]' cryptography`
- jsonwebtoken (node) 版本太舊 → 升到 v9+

---

## Safari / ITP 問題

### 症狀：Safari 登入完成但沒 session

Safari 的 Intelligent Tracking Prevention 會阻擋 3rd-party cookies。解法：

1. 前端改用 **full-page redirect**（不要 popup）：
   ```typescript
   AppleID.auth.init({ ...config, usePopup: false })
   ```
2. Callback domain 必須跟主 app 同一個 **eTLD+1**

---

## macOS Calendar reminder 沒出現

- 檢查 `osascript` 是否被授權：System Settings → Privacy → Automation → Terminal → Calendar ✓
- 重跑 `schedule_renewal_reminder.sh`

---

## 何時需要 Revoke Key

| 情況 | 要 Revoke？ |
|------|-----------|
| `.p8` 檔遺失 | ✅ 必須（否則別人撿到永久可用） |
| `.p8` 上傳到 public git | ✅ 立刻 |
| Client Secret 過期 | ❌ 不用！重生 JWT 即可 |
| 換 domain | ❌ 不用，只要更新 Services ID Return URLs |
| 專案 decommission | ✅ 清理乾淨 |

Revoke 完記得：
1. 建新 Key
2. 重生 Client Secret
3. 更新所有 auth platform 的 Secret 欄位
4. 通知團隊成員
