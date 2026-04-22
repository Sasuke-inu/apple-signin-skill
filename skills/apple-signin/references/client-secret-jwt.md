# Apple Client Secret — JWT 原理與 rotation

## 為什麼 Apple Client Secret 不是「字串」？

其他 OAuth provider（Google/GitHub）給你一個固定字串當 client_secret。**Apple 不給**—它要求你用 **.p8 私鑰簽署一支短期 JWT**，這支 JWT 就是 Client Secret。

### 好處（從 Apple 的角度）
- 洩漏的 Secret 最多撐 6 個月
- 你可以不用把 `.p8` 上傳到 3rd-party service（JWT 可在本機生成）

### 代價（對開發者）
- 必須每 **6 個月輪替**一次（否則 OAuth 全爆）
- 要自己寫 JWT 生成邏輯（PyJWT / jsonwebtoken / golang-jwt）

---

## JWT 結構

**Header**:
```json
{
  "alg": "ES256",
  "kid": "G6RQ8F3M67",   // Key ID
  "typ": "JWT"
}
```

**Payload**:
```json
{
  "iss": "94X38L6P37",                 // Team ID
  "sub": "com.emailarchive.app.web",   // Services ID (Client ID)
  "aud": "https://appleid.apple.com",  // 固定值
  "iat": 1776847714,                   // 簽發時間 (epoch)
  "exp": 1792624714                    // 過期時間 (iat + 15777000 = ~6 個月)
}
```

**Signature**: 用 `.p8` 私鑰以 **ES256**（ECDSA with P-256 and SHA-256）簽署。

---

## Apple 限制

| 項目 | 規則 |
|------|------|
| Algorithm | 必須 `ES256`（RS256 不接受） |
| Max expiry | 6 個月（15777000 秒）。超過 Apple 直接 reject |
| `iss` | 必須是 Team ID（10 字元） |
| `sub` | 必須是 Services ID（web）或 Bundle ID（native app） |
| `aud` | 必須是 `https://appleid.apple.com` |
| `kid` header | 必須是 Key ID（10 字元） |

---

## Python 生成邏輯（最核心那段）

```python
import jwt, time
from pathlib import Path

TEAM_ID     = '94X38L6P37'
SERVICES_ID = 'com.emailarchive.app.web'
KEY_ID      = 'G6RQ8F3M67'
KEY_PATH    = '~/.apple-signin/AuthKey_G6RQ8F3M67.p8'

private_key = Path(KEY_PATH).expanduser().read_text()
now = int(time.time())

client_secret = jwt.encode(
    payload={
        'iss': TEAM_ID,
        'iat': now,
        'exp': now + 15777000,          # 6 months
        'aud': 'https://appleid.apple.com',
        'sub': SERVICES_ID,
    },
    key=private_key,
    algorithm='ES256',
    headers={'kid': KEY_ID},
)
print(client_secret)
```

**依賴**:
```bash
pip install 'PyJWT[crypto]' cryptography
# 或 uv pip / poetry add
```

---

## Rotation 策略

### 什麼時候輪替
- **到期前 7 天**：收到 calendar reminder 就動手（預留緩衝時間測試）
- **到期當天**：最後機會，再不做所有 Apple 登入會立刻失效
- **`.p8` 遺失/洩漏**：立刻 Revoke + 建新 Key + 產新 JWT

### 輪替流程（不用重建 Key！）
```bash
# 只要 .p8 還在，重跑生成腳本就好
python3 ~/.claude/skills/apple-signin/scripts/generate_client_secret.py \
  --services-id com.emailarchive.app.web
# → 讀取 ~/.apple-signin/{services_id}.json 的 metadata
# → 產新 JWT，寫回 metadata 更新 expires_at
# → 自動排程下次 reminder
```

然後把新 JWT 貼進 auth platform（Supabase Dashboard / Firebase Console / 環境變數）。

### 零 downtime 輪替
Apple 允許**舊 JWT 未過期時**使用新 JWT。所以：
1. 生成新 JWT
2. 更新 auth platform（部分 platform 支援 blue-green，例如 Auth.js 可先在 staging 測）
3. 確認新 JWT 可用 → 完成

**不用 revoke key、不用 revoke 舊 secret**—舊的自己會在 iat+6mo 過期。

---

## 安全存放 `.p8`

| 場景 | 做法 |
|------|------|
| 本機開發 | `~/.apple-signin/AuthKey_*.p8` + `chmod 600` |
| CI/CD | 存到 GitHub Secrets / Vault；Pipeline 寫入 `$RUNNER_TEMP` + `chmod 600` |
| Team 共享 | 1Password / Bitwarden secure note（不是 Slack！） |
| 絕對不可 | commit 到 git、傳 email、Slack DM |

### CI/CD 範例（GitHub Actions）
```yaml
- name: Generate Apple Client Secret
  run: |
    mkdir -p ~/.apple-signin
    echo "$APPLE_P8_CONTENT" > ~/.apple-signin/AuthKey_${{ vars.APPLE_KEY_ID }}.p8
    chmod 600 ~/.apple-signin/AuthKey_*.p8
    python3 ~/.claude/skills/apple-signin/scripts/generate_client_secret.py \
      --team-id ${{ vars.APPLE_TEAM_ID }} \
      --services-id ${{ vars.APPLE_SERVICES_ID }} \
      --key-id ${{ vars.APPLE_KEY_ID }} \
      --key-path ~/.apple-signin/AuthKey_${{ vars.APPLE_KEY_ID }}.p8 \
      --output env >> $GITHUB_ENV
  env:
    APPLE_P8_CONTENT: ${{ secrets.APPLE_P8_CONTENT }}
```
