# Session Lifecycle & State Encapsulation

The EpicAuth API v1.3 binds every authenticated request (`license`, `login`, `register`, `var`, `get_var`, `set_var`, `file`, `check`, `logout`, etc.) to a server-issued `session_id` created during `init()`.

The Lua SDK encapsulates this state privately inside each `EpicAuth` instance so callers never extract, store, or pass `session_id` manually.

---

## 1. How State Lives Inside `EpicAuth`

Internally, `src/epicauth/client.lua` stores each instance's state inside a module-local weak-keyed table (`_state[instance]`) containing:

- Immutable configuration (`name`, `ownerid`, `version`, `url`, `public_key`, `hash_to_check`, `path`, `http_handler`, `custom_hwid`, `clock`).
- Encapsulated session state:
  - `session_id` (strictly private — never returned by property access, `pairs(app)`, `tostring(app)`, or `app:debug_info()`)
  - `initialized` (`boolean`)
  - `user_data` (private table, exposed only as a defensive clone via `app:get_user_data()` / `app.user_data`)
  - `app_data` (private table, exposed only as a defensive clone via `app:get_app_data()` / `app.app_data`)

Because `session_id` is private and injected automatically by every session-bound method:

- Calling any session-bound method before `app:init()` immediately raises `EpicAuthError[NOT_INITIALIZED]` without making a network request.
- Calling `app:init()` a second time on an already-initialized instance raises `EpicAuthError[ALREADY_INITIALIZED]` without creating a duplicate server session.
- Calling `app:logout()` terminates the server session and **always** clears `session_id`, `initialized`, and `user_data` locally (even if the network call fails), returning the client to an uninitialized state until `app:init()` is called again.
- Direct mutation such as `app.initialized = true` or `app.session_id = "..."` is rejected by `__newindex` with `EpicAuthError[IMMUTABLE_STATE]`.

---

## 2. Single-Instance Lifecycle Flow

```text
EpicAuth.new({ name, ownerid, version }) ──► Uninitialized instance
              │
              ▼
         app:init()                      ──► Acquires & stores private session_id
              │
              ▼
  app:license(...) / app:login(...)      ──► Binds HWID & populates user_data
              │
              ▼
  app:var() / app:file() / app:check()   ──► Reuses encapsulated session_id
              │
              ▼
         app:logout()                    ──► Invalidates session & resets state
```

**Do NOT construct a new `EpicAuth` instance inside helper functions, request handlers, or callbacks:**

- Two separately constructed `EpicAuth` instances do **not** share state.
- A fresh instance has no `session_id` and will fail with `NOT_INITIALIZED` unless re-initialized, which creates a separate server session and can trigger rate-limiting or invalidate prior credentials.
- **Multi-app exception**: Construct one `EpicAuth` instance per EpicAuth application. Only create multiple instances if your process intentionally connects to *different* EpicAuth applications.

---

## 3. Defensive Snapshot Isolation & Safe Redaction

Both `app:get_user_data()` (and `app.user_data`) and `app:get_app_data()` (and `app.app_data`) return freshly cloned snapshot tables:

```lua
local user = app:get_user_data()
user.username = "mutated_locally"
user.subscriptions[1].subscription = "fake"

-- Internal SDK state remains completely intact:
assert(app:get_user_data().username ~= "mutated_locally")
```

Sensitive values are never leaked in string representations or debug output:

```lua
print(tostring(app))
-- EpicAuth(name="MyApp", ownerid="OWNER12345", version="1.0", url="https://epicauth.cc/api/1.3/", initialized=true, authenticated=true)

local info = app:debug_info()
assert(info.session_id == "[REDACTED]")
```
