# AI Assistant Integration Guide (`epicauth` Lua SDK)

This document defines strict rules for AI coding assistants (Cursor, Antigravity, GitHub Copilot, Claude, ChatGPT, etc.) integrating the official `epicauth` Lua SDK (`epicauth` LuaRock or `epicauth.bundle.lua`) into a user's project.

---

## 1. Mandatory Rule: Ask the User for Real Credentials First

**NEVER silently hardcode fake or placeholder credentials and present the integration as ready-to-run.**

Before generating final working integration code, you **MUST ask the user** for their EpicAuth application snippet / credentials from **https://epicauth.cc/app**:

1. **`name`** — Application Name
2. **`ownerid`** — Account Owner ID (10-character ID; exact option key is `ownerid`, **not** `owner_id`)
3. **`version`** — Application Version (e.g., `"1.0"`)
4. **`hash_to_check`** *(optional)* — Release checksum if hash checking is enabled in the dashboard.

*(Note: EpicAuth API v1.3 used by this Lua SDK does **not** require a `secret` field.)*

Users copy their app initialization snippet directly from the EpicAuth Dashboard (**https://epicauth.cc/app**) in this exact format:

```lua
local app = EpicAuth.new({
    name = "YOUR_APP_NAME",
    ownerid = "YOUR_OWNER_ID",
    version = "1.0",
    exitOnError = false -- recommended for game servers/sandboxes
})
```

- Pass `name`, `ownerid`, and `version` directly in `EpicAuth.new({ ... })` — **do not force the user to wrap them in `os.getenv(...)`**, because these are static client application identifiers copied from the dashboard and `os.getenv` is unavailable in most game sandboxes (Roblox, FiveM client, GameGuardian, etc.).
- Ask the user to paste their real dashboard snippet or values from **https://epicauth.cc/app** before presenting code as ready-to-run.

---

## 2. Choose the Right Loader (Including In-Memory Remote Bundle)

- **Game engines / sandboxes without local file paths (but with HTTP download access)**: Download `epicauth.bundle.lua` directly from GitHub Releases and load it in memory — see [docs/remote-bundle-loading.md](docs/remote-bundle-loading.md):
  - Latest URL: `https://github.com/EpicAuth/EpicAuth-Lua-SDK/releases/latest/download/epicauth.bundle.lua`
  - Pinned URL: `https://github.com/EpicAuth/EpicAuth-Lua-SDK/releases/download/v1.1.0/epicauth.bundle.lua`
- **Local single-file bundle**: `local EpicAuth = dofile("epicauth.bundle.lua")`
- **LuaRocks / standard Lua**: `local EpicAuth = require("epicauth")`

---

## 3. Mandatory Rule: Single-Instance Session Lifecycle

`EpicAuth` encapsulates server-side session state (`session_id`, `initialized`, `user_data`, `app_data`) privately inside each client instance.

- **Construct once, `init()` once**: Create one `EpicAuth` instance per EpicAuth application at startup via `EpicAuth.new({ name = ..., ownerid = ..., version = ... })`, call `app:init()` once, and reuse that **same** instance for every subsequent call (`license`, `login`, `register`, `var`, `get_var`, `set_var`, `file`, `check`, `logout`, etc.).
- **Never recreate `EpicAuth` per request or per function**: Constructing a new `EpicAuth` starts an uninitialized instance with no `session_id`. Re-running `init()` creates duplicate server sessions and risks rate-limiting or session invalidation.
- **Multi-app exception**: The single-instance rule means **one `EpicAuth` instance per EpicAuth application**. Only construct separate instances if the same process intentionally connects to *different* EpicAuth applications.
- **Never pass `session_id` manually**: `session_id` is private (`app.sessionid` and `app.session_id` return `nil`) and is automatically attached to every session-bound request.
- **Do not mutate client properties**: Direct assignment (e.g. `app.initialized = true` or `app.user_data = ...`) raises `EpicAuthError[IMMUTABLE_STATE]`.

---

## 4. Verified Lua API Quick-Check (Avoid Common Hallucinations)

Always verify your generated Lua code against these exact names and behaviors:

| Concept | Correct Lua API | Common Mistake to Avoid |
|---|---|---|
| Standard loader | `local EpicAuth = require("epicauth")` | `require("epic_auth")` |
| Local bundle loader | `local EpicAuth = dofile("epicauth.bundle.lua")` | Running `luarocks` inside Roblox/FiveM/GameGuardian |
| Remote in-memory bundle | Download `releases/latest/download/epicauth.bundle.lua` and run `(loadstring or load)(body)()` | Re-downloading inside callbacks/loops |
| Client construction | `EpicAuth.new({ name = "...", ownerid = "...", version = "1.0", exitOnError = false })` | Using `owner_id`, passing `secret`, or forcing `os.getenv` |
| Initialize session | `app:init()` | Calling `init()` before every request or twice without `logout()` |
| Reading user data | `local user = app:get_user_data()` or `app.user_data` (defensive snapshot) | Expecting mutations to `user` to mutate internal client state |
| Reading app stats | `local stats = app:get_app_data()` or `app.app_data` (defensive snapshot) | Treating `app.app_data` as mutable internal state |
| Checking init state | `app:is_initialized()` or `app:check_init()` | Reading `app.sessionid` (always `nil`) |
| Error matching | `EpicAuth.EpicAuthError.is(err, EpicAuth.Errors.NOT_INITIALIZED)` | String-matching `tostring(err)` |
| Blacklist check | `local blacklisted = app:check_blacklist()` (`false` if clean; raises `BLACKLISTED` if blacklisted) | Assuming `true` means clean |
| Default error mode | Raises structured `EpicAuthError` (`exitOnError = false` by default) | Assuming `os.exit(1)` happens automatically |

---

## 5. Reference Integration Template

```lua
local EpicAuth = require("epicauth") -- or dofile("epicauth.bundle.lua"), or load from GitHub Releases latest URL
local EpicAuthError = EpicAuth.EpicAuthError

-- Replace with the snippet copied from https://epicauth.cc/app
local app = EpicAuth.new({
    name = "YOUR_APP_NAME",
    ownerid = "YOUR_OWNER_ID",
    version = "1.0",
    exitOnError = false -- recommended for game servers/sandboxes
})

-- 1. Initialize once at startup
local ok, err = pcall(function()
    app:init()
end)
if not ok then
    if EpicAuthError.is(err, EpicAuth.Errors.OUTDATED_VERSION) then
        print("Update required:", err.download_url or err.message)
    else
        print("Init failed:", tostring(err))
    end
    return
end

-- 2. Authenticate on the same instance (never pass session_id manually)
app:license({ license = "USER_LICENSE_KEY" })

local user = app:get_user_data()
print(string.format("Logged in as %s (subscription: %s)", user.username, user.subscription))

-- 3. Reuse the same instance for all subsequent calls
local valid = app:check()
print("Session valid:", valid)
app:logout()
```

For full details, see [docs/getting-started.md](docs/getting-started.md), [docs/remote-bundle-loading.md](docs/remote-bundle-loading.md), [docs/session-lifecycle.md](docs/session-lifecycle.md), and [docs/api-reference.md](docs/api-reference.md).
