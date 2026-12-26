# AI Assistant Integration Guide (`epicauth` Lua SDK)

This document defines strict rules for AI coding assistants (Cursor, Antigravity, GitHub Copilot, Claude, ChatGPT, etc.) integrating the official `epicauth` Lua SDK (`epicauth` LuaRock or `epicauth.bundle.lua`) into a user's project.

---

## 1. Mandatory Rule: Ask the User for Real Credentials First

**NEVER silently hardcode fake or placeholder credentials and present the integration as ready-to-run.**

Before generating final working integration code, you **MUST ask the user** for their EpicAuth application credentials from **https://epicauth.cc/app**:

1. **`name`** — Application Name
2. **`ownerid`** — Account Owner ID (10-character ID; exact option key is `ownerid`, **not** `owner_id`)
3. **`version`** — Application Version (e.g., `"1.0"`)
4. **`hash_to_check`** *(optional)* — Release checksum if hash checking is enabled in the dashboard.

*(Note: EpicAuth API v1.3 used by this Lua SDK does **not** require a `secret` field.)*

If the user has not provided real credentials yet, you may show a structural skeleton reading from `EPICAUTH_*` environment variables accompanied by an explicit note asking them to supply their real values from **https://epicauth.cc/app**, but never present it as ready-to-run without asking first.

Direct the user to obtain these values from the EpicAuth Dashboard:

> **https://epicauth.cc/app**
> - **App Name (`name`)**: Manage Applications -> Application Name
> - **Owner ID (`ownerid`)**: Account Settings -> OwnerID
> - **Version (`version`)**: Your application's configured version (e.g., `"1.0"`)

### Credential Storage Best Practice

- **Prefer `EPICAUTH_*` environment variables** via `os.getenv(...)` (in standard Lua/LuaJIT/FiveM server runtimes) rather than committing credentials to source control:
  - App config: `EPICAUTH_APP_NAME`, `EPICAUTH_OWNER_ID`, `EPICAUTH_APP_VERSION`
  - Auth inputs: `EPICAUTH_LICENSE` (license flows), or `EPICAUTH_USERNAME` / `EPICAUTH_PASSWORD` / `EPICAUTH_2FA_CODE` (login flows)
- Ensure `.env` is listed in `.gitignore`.
- In sandboxed game runtimes without `os.getenv` (e.g. Roblox), load credentials from a server-only configuration module (never from client-replicated scripts).

---

## 2. Mandatory Rule: Single-Instance Session Lifecycle

`EpicAuth` encapsulates server-side session state (`session_id`, `initialized`, `user_data`, `app_data`) privately inside each client instance.

- **Construct once, `init()` once**: Create one `EpicAuth` instance per EpicAuth application at startup via `EpicAuth.new({ name = ..., ownerid = ..., version = ... })`, call `app:init()` once, and reuse that **same** instance for every subsequent call (`license`, `login`, `register`, `var`, `get_var`, `set_var`, `file`, `check`, `logout`, etc.).
- **Never recreate `EpicAuth` per request or per function**: Constructing a new `EpicAuth` starts an uninitialized instance with no `session_id`. Re-running `init()` creates duplicate server sessions and risks rate-limiting or session invalidation.
- **Multi-app exception**: The single-instance rule means **one `EpicAuth` instance per EpicAuth application**. Only construct separate instances if the same process intentionally connects to *different* EpicAuth applications.
- **Never pass `session_id` manually**: `session_id` is private (`app.sessionid` and `app.session_id` return `nil`) and is automatically attached to every session-bound request.
- **Do not mutate client properties**: Direct assignment (e.g. `app.initialized = true` or `app.user_data = ...`) raises `EpicAuthError[IMMUTABLE_STATE]`.

---

## 3. Verified Lua API Quick-Check (Avoid Common Hallucinations)

Always verify your generated Lua code against these exact names and behaviors:

| Concept | Correct Lua API | Common Mistake to Avoid |
|---|---|---|
| Standard loader | `local EpicAuth = require("epicauth")` | `require("epic_auth")` |
| Sandbox / bundle loader | `local EpicAuth = dofile("epicauth.bundle.lua")` | Running `luarocks` inside Roblox/FiveM/GameGuardian |
| Client construction | `EpicAuth.new({ name = ..., ownerid = ..., version = ... })` | Using `owner_id` or passing `secret` |
| Initialize session | `app:init()` | Calling `init()` before every request or twice without `logout()` |
| Reading user data | `local user = app:get_user_data()` or `app.user_data` (defensive snapshot) | Expecting mutations to `user` to mutate internal client state |
| Reading app stats | `local stats = app:get_app_data()` or `app.app_data` (defensive snapshot) | Treating `app.app_data` as mutable internal state |
| Checking init state | `app:is_initialized()` or `app:check_init()` | Reading `app.sessionid` (always `nil`) |
| Error matching | `EpicAuth.EpicAuthError.is(err, EpicAuth.Errors.NOT_INITIALIZED)` | String-matching `tostring(err)` |
| Blacklist check | `local blacklisted = app:check_blacklist()` (`false` if clean; raises `BLACKLISTED` if blacklisted) | Assuming `true` means clean |
| Default error mode | Raises structured `EpicAuthError` (`exitOnError = false` by default) | Assuming `os.exit(1)` happens automatically |

---

## 4. Reference Integration Template

```lua
local EpicAuth = require("epicauth") -- or dofile("epicauth.bundle.lua")
local EpicAuthError = EpicAuth.EpicAuthError

-- Ask the user for real credentials from https://epicauth.cc/app
-- and prefer EPICAUTH_* environment variables where available.
local app = EpicAuth.new({
    name = assert(os.getenv("EPICAUTH_APP_NAME"), "Set EPICAUTH_APP_NAME"),
    ownerid = assert(os.getenv("EPICAUTH_OWNER_ID"), "Set EPICAUTH_OWNER_ID"),
    version = assert(os.getenv("EPICAUTH_APP_VERSION"), "Set EPICAUTH_APP_VERSION"),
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
local license_key = assert(os.getenv("EPICAUTH_LICENSE"), "Set EPICAUTH_LICENSE")
app:license({ license = license_key })

local user = app:get_user_data()
print(string.format("Logged in as %s (subscription: %s)", user.username, user.subscription))

-- 3. Reuse the same instance for all subsequent calls
local valid = app:check()
print("Session valid:", valid)
app:logout()
```

For full details, see [docs/getting-started.md](docs/getting-started.md), [docs/session-lifecycle.md](docs/session-lifecycle.md), and [docs/api-reference.md](docs/api-reference.md).
