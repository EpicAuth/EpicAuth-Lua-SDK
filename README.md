# EpicAuth Lua SDK

Official Lua SDK for [EpicAuth](https://epicauth.cc) (API v1.3) — licensing, user authentication, HWID locking, remote variables, protected files, webhooks, chat, and pure-Lua RFC 8032 Ed25519-verified sessions.

Compatible with **Lua 5.1, 5.2, 5.3, 5.4**, and **LuaJIT**, as well as embedded game environments (**Roblox**, **FiveM**, **GameGuardian**).

---

## Highlights

- **Single-Instance Session Lifecycle**: Encapsulates `session_id`, `initialized`, `user_data`, and `app_data` privately inside each client instance — callers never pass `session_id` manually.
- **Defensive Snapshots & Redaction**: `app:get_user_data()` / `app.user_data` and `app:get_app_data()` / `app.app_data` return cloned snapshots; `tostring(app)` and `app:debug_info()` never leak `session_id` or tokens.
- **Zero-Dependency Ed25519 + Anti-Replay**: Pure-Lua RFC 8032 Ed25519 signature verification (with optional `monocypher` / `luasodium` / `tweetnacl` native acceleration) and a 25-second anti-replay clock window.
- **Structured `EpicAuthError`**: Machine-readable error codes (`EpicAuth.Errors.*`) and `EpicAuthError.is(err, code)` helper; `exitOnError` defaults safely to `false`.
- **100% API v1.3 Parity**: Canonical `snake_case` methods plus full backward-compatible `v1.0.x` `camelCase` aliases.

---

## Distribution & Installation

### 1. LuaRocks (Standard Lua / LuaJIT)
```bash
luarocks install epicauth
```

```lua
local EpicAuth = require("epicauth")
```

### 2. Single-File Standalone Bundle (`epicauth.bundle.lua`)
For embedded runtimes, game engines (**Roblox**, **FiveM**, **GameGuardian**), or sandboxes without LuaRocks. Download `epicauth.bundle.lua` from [GitHub Releases](https://github.com/EpicAuth/EpicAuth-Lua-SDK/releases) (or load it directly in memory from the `latest` release URL — see [Remote Bundle Loading](docs/remote-bundle-loading.md)):

```lua
-- Direct file execution (local bundle)
local EpicAuth = dofile("epicauth.bundle.lua")

-- In-memory remote load (game sandboxes without local file paths)
-- URL: https://github.com/EpicAuth/EpicAuth-Lua-SDK/releases/latest/download/epicauth.bundle.lua
local EpicAuth = assert((loadstring or load)(http_get(BUNDLE_URL), "epicauth.bundle.lua"))()

-- Standard require (when on package.path)
local EpicAuth = require("epicauth.bundle")
```

### 3. Multi-File Source Integration (Vendoring)
Copy `epicauth.lua` and `src/` into your project and add `./?.lua;./src/?.lua;./src/?/init.lua;` to `package.path`.

---

## Quick Start

Copy your application initialization snippet directly from **https://epicauth.cc/app**:

```lua
local EpicAuth = require("epicauth")
local EpicAuthError = EpicAuth.EpicAuthError

-- Construct ONCE per EpicAuth app (paste your snippet from https://epicauth.cc/app)
local app = EpicAuth.new({
    name = "YOUR_APP_NAME",
    ownerid = "YOUR_OWNER_ID",
    version = "1.0",
    exitOnError = false -- recommended for game servers/sandboxes
})

-- Initialize ONCE at startup
local ok, err = pcall(function()
    app:init()
end)
if not ok then
    if EpicAuthError.is(err, EpicAuth.Errors.OUTDATED_VERSION) then
        print("Update available:", err.download_url)
    else
        print("Init failed:", tostring(err))
    end
    return
end

-- Authenticate on the same instance (session_id is managed automatically)
app:license({ license = "USER_LICENSE_KEY" })

local user = app:get_user_data()
print(string.format("Logged in as %s (%s)", user.username, user.subscription))

-- Clean logout
app:logout()
```

---

## API Overview

| Method | Legacy Alias | Description |
| :--- | :--- | :--- |
| `init()` | — | Initialize session once and cache private `session_id` |
| `license(opts)` | — | Authenticate with a license key |
| `login(opts)` | — | Authenticate with username + password (+ optional 2FA code) |
| `register(opts)` | — | Register a new account with a license key |
| `upgrade(opts)` | — | Upgrade an existing user with an unused license key |
| `check()` | — | Verify active session validity |
| `check_blacklist(hwid?)` | `checkblacklist` | Returns `false` if clean; raises `BLACKLISTED` if blacklisted |
| `var(opts)` | — | Retrieve a global server variable |
| `get_var(opts)` | `getvar` | Retrieve a user-scoped variable |
| `set_var(opts, val?)` | `setvar` | Set a user-scoped variable |
| `ban()` | — | Ban the currently authenticated user |
| `file(opts)` | — | Download a protected file by ID |
| `webhook(opts)` | — | Execute a server-configured webhook |
| `log(opts)` | — | Send an audit log message |
| `fetch_online()` | `fetchOnline` | Fetch current online user count |
| `fetch_stats()` | `fetchStats` | Fetch and cache application statistics |
| `chat_get(opts)` | `chatGet` | Fetch messages from a chat channel |
| `chat_send(opts)` | `chatSend` | Send a message to a chat channel |
| `change_username(opts)` | `changeUsername` | Update the authenticated user's username |
| `logout()` | — | Terminate session and clear local state |
| `enable_2fa(opts?)` | `enable2fa` | Initiate or confirm 2FA setup |
| `disable_2fa(opts)` | `disable2fa` | Disable 2FA with a verification code |
| `get_hwid()` | `getHWID` | Resolve cross-platform hardware ID |

---

## Development, Testing & Bundling

```bash
# Run unit & integration test suite (Lua 5.1 - 5.4 / LuaJIT)
lua tests/run_tests.lua

# Rebuild and verify the single-file bundle
lua scripts/bundle.lua

# Check bundle parity with src/epicauth/*.lua
lua scripts/bundle.lua --check

# Optional static analysis & rockspec linting
luacheck src scripts tests epicauth.lua example.lua
luarocks lint epicauth-1.1.0-1.rockspec
```

---

## Documentation

- [Getting Started](docs/getting-started.md)
- [Remote Bundle Loading (In-Memory / Game Sandboxes)](docs/remote-bundle-loading.md)
- [Session Lifecycle & Encapsulation](docs/session-lifecycle.md)
- [API Reference](docs/api-reference.md)
- [Security & Integrity Model](docs/security.md)
- [Game Engine Guides (Roblox, FiveM, GameGuardian)](docs/game-environments.md)
- [AI Assistant Integration Guide (`AGENTS.md`)](AGENTS.md)
- [LLM Summary (`llms.txt`)](llms.txt)
- [Changelog & Migration Notes](CHANGELOG.md)

---

## Publishing to LuaRocks & GitHub Releases

Automated releases run on `v*.*.*` tags via `.github/workflows/release.yml`:

1. Update `EpicAuth.VERSION` in `src/epicauth/init.lua`, create/update `epicauth-<version>-1.rockspec`, regenerate `dist/epicauth.bundle.lua` (`lua scripts/bundle.lua`), and update `CHANGELOG.md`.
2. Add your LuaRocks API key as repository secret `LUAROCKS_API_KEY` (optional — if omitted, the GitHub Release still publishes with `dist/epicauth.bundle.lua` and source archives, and you can upload manually with `luarocks upload epicauth-<version>-1.rockspec --api-key="$LUAROCKS_API_KEY"`).
3. Tag and push:
   ```bash
   git tag v1.1.0
   git push origin v1.1.0
   ```

---

## License

Elastic License 2.0. See [LICENSE](LICENSE) for details.
