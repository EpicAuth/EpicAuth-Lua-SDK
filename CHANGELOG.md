# Changelog

All notable changes to the EpicAuth Lua SDK are documented in this file.

## [1.1.0] - 2026-12-26

### Added
- **Encapsulated Single-Instance Session Lifecycle**: `session_id`, `initialized`, `user_data`, and `app_data` are now stored in a private weak-keyed state table per instance. Direct property mutation is blocked (`EpicAuthError[IMMUTABLE_STATE]`), and `app.sessionid` / `app.session_id` are never exposed.
- **Redacted `__tostring` & `debug_info()`**: `tostring(app)` and `app:debug_info()` safely summarize client state without leaking `session_id` or tokens.
- **Defensive Snapshots**: `app:get_user_data()` / `app.user_data` and `app:get_app_data()` / `app.app_data` return defensively cloned snapshot tables so caller mutations cannot corrupt internal SDK state.
- **Pure-Lua RFC 8032 Ed25519 Signature Verification**: Added zero-dependency pure-Lua SHA-512 and Ed25519 verification (Lua 5.1–5.4 and LuaJIT compatible) alongside native C fast paths (`monocypher`, `luasodium`, `tweetnacl`), plus strict hex/length validation and 25-second anti-replay clock-desync checks (`options.clock` injectable for tests).
- **Structured `EpicAuthError` Codes**: Added `EpicAuth.Errors` (`INVALID_CONFIG`, `INVALID_APPLICATION`, `OUTDATED_VERSION`, `NOT_INITIALIZED`, `ALREADY_INITIALIZED`, `MISSING_SIGNATURE_HEADERS`, `CLOCK_DESYNC`, `SIGNATURE_VERIFICATION_FAILED`, `MISSING_SUBSCRIPTIONS`, `BLACKLISTED`, `NETWORK_ERROR`, `JSON_DECODE_ERROR`, `API_ERROR`, `IMMUTABLE_STATE`) and `EpicAuthError.is(err, code)` helper.
- **Full API v1.3 Canonical snake_case Methods**: Added `check_init`, `check_blacklist`, `get_var`, `set_var`, `fetch_online`, `fetch_stats`, `chat_get`, `chat_send`, `change_username`, `enable_2fa`, `disable_2fa`, `get_hwid`, `is_initialized`, `is_authenticated`, `get_user_data`, and `get_app_data` while preserving all v1.0.x camelCase aliases.
- **Resilient Payload Parsing**: Handles `"N/A"`, `"null"`, `"none"`, numeric strings, legacy `"sucess"` typo, and camelCase aliases (`sessionId`, `appInfo`, `twoFactor`).
- **Tests, AI Docs & Release Automation**: Added `tests/run_tests.lua`, `AGENTS.md`, `llms.txt`, `docs/session-lifecycle.md`, `.luacheckrc`, `--check` bundle parity verification, and `.github/workflows/release.yml`.

### Changed / Migration Notes (v1.0.x -> v1.1.0)
- **`exitOnError` now defaults to `false`**: Failures raise structured `EpicAuthError` objects instead of calling `os.exit(1)`. Pass `exitOnError = true` explicitly if you want the old CLI exit-on-error behavior.
- **`app.sessionid` is no longer readable**: `session_id` is strictly private inside the client instance and automatically attached to session-bound requests. Use `app:is_initialized()` to check session readiness.
- **`check_blacklist()` / `checkblacklist()` semantics fixed**: Matches EpicAuth API v1.3 and Rust/Go/Python SDKs — returns `false` when the client is clean, and raises `EpicAuthError[BLACKLISTED]` when blacklisted.
- **`upgrade()` and `logout()` return `true` on success**: Previously both called `fail(...)` on success. `logout()` now always clears local session state (`session_id`, `initialized`, `user_data`) and returns `true` on server confirmation.
- **`enable_2fa()` / `disable_2fa()` are non-interactive**: They no longer block on `io.read()` or call `os.exit(0)` on failure; `enable_2fa()` returns `{ secret_code, qr_code }, response` (or `nil, response` when confirming with a code), and `disable_2fa(code)` requires `code` and returns `true, response`.

## [1.0.4] - 2026-03-19

### Added
- Standalone single-file bundle distribution (`dist/epicauth.bundle.lua`) and `scripts/bundle.lua`.
- Initial LuaRocks rockspec and CI workflow.
