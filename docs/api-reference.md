# EpicAuth Lua SDK - API Reference

Complete reference for `EpicAuth` (`v1.1.0`, API v1.3). Canonical method names use `snake_case`; legacy `v1.0.x` `camelCase` aliases are preserved for backward compatibility.

---

## Constructor

### `EpicAuth.new(options)` / `EpicAuth(options)`

Creates a new uninitialized `EpicAuth` client instance. Create **one** instance per EpicAuth application and reuse it across your program.

| Option | Type | Required | Default | Description |
| :--- | :--- | :--- | :--- | :--- |
| `name` | `string` | **Yes** | — | Dashboard Application Name (from https://epicauth.cc/app). |
| `ownerid` | `string` | **Yes** | — | 10-character Account Owner ID. |
| `version` | `string` | **Yes** | — | Application version (e.g., `"1.0"`). |
| `hash_to_check` | `string` | No | `nil` | Optional release hash checked against dashboard integrity settings. |
| `url` / `base_url` | `string` | No | `"https://epicauth.cc/api/1.3/"` | API endpoint URL (`http://` or `https://`). |
| `path` / `token_path` | `string` | No | `nil` | File path to read a session token from (SHA-256 hashed automatically). |
| `public_key` | `string` | No | Official EpicAuth Ed25519 key | Hex-encoded 32-byte Ed25519 public key for response verification. |
| `exitOnError` / `exit_on_error` | `boolean` | No | `false` | When `true`, prints errors to `stderr` and calls `os.exit(1)`. When `false`, raises structured `EpicAuthError`. |
| `loggingEnabled` / `logging_enabled` | `boolean` | No | `false` | Writes redacted audit logs to `~/.epicauth/logs/`. |
| `hwid` / `custom_hwid` / `hwid_handler` | `string \| function` | No | `nil` | Custom HWID string or callback `fn() -> string`. |
| `http_handler` / `transport` | `function` | No | `nil` | Custom HTTP adapter `fn(url, headers, body)` or `fn(req_table)`. |
| `clock` / `now` | `function` | No | `os.time` | Custom UTC Unix timestamp provider (useful for deterministic tests). |

---

## Encapsulated Properties & State Accessors

Direct assignment to client properties raises `EpicAuthError[IMMUTABLE_STATE]`. `session_id` is strictly private (`app.sessionid` and `app.session_id` always return `nil`).

| Accessor | Returns | Description |
| :--- | :--- | :--- |
| `app.name`, `app.ownerid`, `app.version`, `app.url` | `string` | Read-only client configuration values. |
| `app:is_initialized()` / `app.initialized` | `boolean` | `true` once `init()` succeeds and before `logout()`. |
| `app:is_authenticated()` | `boolean` | `true` once a user is authenticated via `license`, `login`, or `register`. |
| `app:check_init()` *(alias: `checkinit`)* | `true` | Returns `true` if initialized; otherwise raises `EpicAuthError[NOT_INITIALIZED]`. |
| `app:get_user_data()` / `app.user_data` | `table \| nil` | Defensive deep-cloned snapshot of the authenticated user's profile. |
| `app:get_app_data()` / `app.app_data` | `table \| nil` | Defensive cloned snapshot of cached app statistics (supports both `numUsers`/`num_users`, `numKeys`/`num_keys`, `onlineUsers`/`online_users`). |
| `app:debug_info()` | `table` | Safe redacted diagnostics table (`session_id = "[REDACTED]"`). |
| `tostring(app)` | `string` | Safe redacted summary string without `session_id` or tokens. |

---

## Session Lifecycle & Authentication

### `app:init()`
Initializes the session with EpicAuth and stores the private `session_id`. Calling `init()` twice without `logout()` raises `EpicAuthError[ALREADY_INITIALIZED]`.
- **Returns**: `true, response_table`

### `app:license(options_or_key, code?, hwid?)`
Authenticates using a license key (`{ license = ..., code = ..., hwid = ... }` or positional args).
- **Returns**: `true, response_table`

### `app:login(options_or_username, password?, code?, hwid?)`
Authenticates with username and password (`{ username = ..., password = ..., code = ..., hwid = ... }` or positional args).
- **Returns**: `true, response_table`

### `app:register(options_or_username, password?, license?, hwid?)`
Registers a new user account with a license key.
- **Returns**: `true, response_table`

### `app:upgrade(options_or_username, license?)`
Applies an unused license key to extend an existing user's subscription.
- **Returns**: `true, response_table`

### `app:check()`
Verifies that the active session is still valid on the server.
- **Returns**: `true` (raises `API_ERROR` if invalid)

### `app:check_blacklist(options_or_hwid?)` *(alias: `checkblacklist`)*
Checks whether the machine's HWID/IP is blacklisted.
- **Returns**: `false` when clean; raises `EpicAuthError[BLACKLISTED]` when blacklisted.

### `app:logout()`
Terminates the active session on the server and **always** clears local `session_id`, `initialized`, and `user_data`.
- **Returns**: `true`

---

## Variables, Files, Webhooks, Logs, Stats, Chat & 2FA

| Method | Legacy Alias | Parameters | Returns | Description |
| :--- | :--- | :--- | :--- | :--- |
| `var(opts)` | — | `{ name }` or `name` | `string` | Fetch global server variable. |
| `get_var(opts)` | `getvar` | `{ name }` or `name` | `string` | Fetch user-scoped variable. |
| `set_var(opts, val?)` | `setvar` | `{ name, value }` or `(name, val)` | `true` | Set user-scoped variable. |
| `ban()` | — | — | `true` | Ban currently authenticated user. |
| `file(opts)` | — | `{ id }` or `id` | `string` | Download protected file contents (signature-exempt). |
| `webhook(opts, ...)` | — | `{ id, param?, body?, conttype? }` | `string` | Trigger configured server webhook. |
| `log(opts)` | — | `{ message }` or `message` | `true, table` | Send audit log entry (signature-exempt). |
| `fetch_online()` | `fetchOnline` | — | `number \| nil` | Current online user count. |
| `fetch_stats()` | `fetchStats` | — | `table` | Fetch & cache app statistics snapshot. |
| `chat_get(opts)` | `chatGet` | `{ channel }` or `channel` | `table` | List of `{ author, message, timestamp }`. |
| `chat_send(opts, ch?)` | `chatSend` | `{ channel, message }` or `(msg, ch)` | `boolean` | Send message to a chat channel. |
| `change_username(opts)` | `changeUsername` | `{ username }` or `username` | `boolean` | Change authenticated user's username. |
| `enable_2fa(opts?)` | `enable2fa` | `{ code? }` or `code?` | `{ secret_code, qr_code } \| nil, table` | Initiate or confirm 2FA (signature-exempt). |
| `disable_2fa(opts)` | `disable2fa` | `{ code }` or `code` | `true, table` | Disable 2FA using verification code (signature-exempt). |
| `get_hwid()` | `getHWID` | — | `string` | Resolve cross-platform HWID. |

---

## Structured Errors (`EpicAuth.EpicAuthError` & `EpicAuth.Errors`)

All failures raise an `EpicAuthError` table with `err.name == "EpicAuthError"`, `err.code`, `err.message`, and optional `err.status`, `err.download_url`, `err.clock_diff`, and `err.cause`.

Use `EpicAuth.EpicAuthError.is(err, code)` to match error codes reliably:

- `INVALID_CONFIG`
- `INVALID_APPLICATION`
- `OUTDATED_VERSION` (`err.download_url`)
- `NOT_INITIALIZED`
- `ALREADY_INITIALIZED`
- `MISSING_SIGNATURE_HEADERS`
- `CLOCK_DESYNC` (`err.clock_diff`)
- `SIGNATURE_VERIFICATION_FAILED`
- `MISSING_SUBSCRIPTIONS`
- `BLACKLISTED`
- `NETWORK_ERROR`
- `JSON_DECODE_ERROR`
- `API_ERROR` (`err.status`)
- `IMMUTABLE_STATE`
