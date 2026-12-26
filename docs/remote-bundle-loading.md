# Remote Bundle Loading (In-Memory / Game Sandboxes)

Many Lua game environments and embedded sandboxes (Roblox, FiveM, GameGuardian, custom game engines) do **not** allow placing files on disk or modifying `package.path`, but **do** allow outbound HTTP requests.

In these environments, you can download the official standalone single-file bundle directly from GitHub Releases and load it **in memory** inside your script — with zero local files or package managers.

---

## 1. Official Bundle URLs

### Always Latest Release
```text
https://github.com/EpicAuth/EpicAuth-Lua-SDK/releases/latest/download/epicauth.bundle.lua
```

### Pinned Version (Recommended for Production Stability)
```text
https://github.com/EpicAuth/EpicAuth-Lua-SDK/releases/download/v1.1.0/epicauth.bundle.lua
```

> [!TIP]
> Use `releases/latest/download/epicauth.bundle.lua` to automatically track the latest release, or pin a specific tag (`releases/download/v1.1.0/epicauth.bundle.lua`) when you want reproducible builds in production.

---

## 2. How In-Memory Loading Works

`epicauth.bundle.lua` is a self-contained Lua chunk that returns the `EpicAuth` module table when executed:

```lua
local loader = loadstring or load
local chunk, err = loader(bundle_source, "epicauth.bundle.lua")
assert(chunk, "Failed to compile EpicAuth bundle: " .. tostring(err))
local EpicAuth = chunk()
```

Once loaded, construct **one** `EpicAuth` client instance using the snippet copied from **https://epicauth.cc/app**, call `app:init()` **once**, and reuse that same `app` instance for all subsequent calls (`license`, `login`, `var`, `check`, `logout`, etc.).

---

## 3. Environment-Specific Patterns

### A. Roblox (`ServerScriptService` or Executor / Luau)

**Option 1: Standard Roblox Server Script (`HttpService` + `LoadStringEnabled`)**
Enable **Allow HTTP Requests** in Game Settings and `ServerScriptService.LoadStringEnabled = true`:

```lua
local HttpService = game:GetService("HttpService")
local BUNDLE_URL = "https://github.com/EpicAuth/EpicAuth-Lua-SDK/releases/latest/download/epicauth.bundle.lua"

local source = HttpService:GetAsync(BUNDLE_URL)
local EpicAuth = assert(loadstring(source))()

-- Paste your snippet from https://epicauth.cc/app
local app = EpicAuth.new({
    name = "YOUR_APP_NAME",
    ownerid = "YOUR_OWNER_ID",
    version = "1.0",
    exitOnError = false, -- recommended for game servers/sandboxes
})

app:init()
```

**Option 2: Luau / Script Environments with `game:HttpGet`**
```lua
local BUNDLE_URL = "https://github.com/EpicAuth/EpicAuth-Lua-SDK/releases/latest/download/epicauth.bundle.lua"
local EpicAuth = assert(loadstring(game:HttpGet(BUNDLE_URL)))()

-- Paste your snippet from https://epicauth.cc/app
local app = EpicAuth.new({
    name = "YOUR_APP_NAME",
    ownerid = "YOUR_OWNER_ID",
    version = "1.0",
    exitOnError = false,
})

app:init()
app:license({ license = "USER_LICENSE_KEY" })

local user = app:get_user_data()
print("Authenticated:", user.username, user.subscription)
```

*(If `loadstring` is disabled in your Roblox experience, paste `epicauth.bundle.lua` once into a `ServerScriptService` `ModuleScript` instead — see [Game Engine Guides](game-environments.md).)*

---

### B. FiveM Server Script (`server.lua`)

Download the bundle once on resource start using `PerformHttpRequest` and load it in memory with `load(...)()`:

```lua
local BUNDLE_URL = "https://github.com/EpicAuth/EpicAuth-Lua-SDK/releases/latest/download/epicauth.bundle.lua"
local app = nil

local function initEpicAuth()
    PerformHttpRequest(BUNDLE_URL, function(status, body)
        if status ~= 200 or not body or #body == 0 then
            print("^1[EpicAuth] Failed to download bundle (HTTP " .. tostring(status) .. ")^0")
            return
        end

        local chunk, compileErr = load(body, "epicauth.bundle.lua")
        if not chunk then
            print("^1[EpicAuth] Failed to compile bundle: " .. tostring(compileErr) .. "^0")
            return
        end

        local EpicAuth = chunk()

        -- Paste your snippet from https://epicauth.cc/app
        app = EpicAuth.new({
            name = "YOUR_APP_NAME",
            ownerid = "YOUR_OWNER_ID",
            version = "1.0",
            exitOnError = false, -- recommended for game servers/sandboxes
            hwid = function()
                return GetConvar("sv_licenseKeyToken", "fivem_server_default")
            end,
        })

        local ok, err = pcall(function()
            app:init()
        end)
        if not ok then
            print("^1[EpicAuth] Init failed: " .. tostring(err) .. "^0")
            return
        end

        print("^2[EpicAuth] Ready: " .. tostring(app) .. "^0")
    end, "GET")
end

CreateThread(initEpicAuth)
```

---

### C. GameGuardian (Android)

GameGuardian provides `gg.makeRequest` out of the box, which can fetch the bundle directly without saving anything to storage:

```lua
local BUNDLE_URL = "https://github.com/EpicAuth/EpicAuth-Lua-SDK/releases/latest/download/epicauth.bundle.lua"
local res = gg.makeRequest(BUNDLE_URL)
if not res or tonumber(res.code) ~= 200 or not res.content then
    gg.alert("Failed to download EpicAuth SDK.")
    os.exit()
end

local loader = loadstring or load
local EpicAuth = assert(loader(res.content, "epicauth.bundle.lua"))()

-- Paste your snippet from https://epicauth.cc/app
local app = EpicAuth.new({
    name = "YOUR_APP_NAME",
    ownerid = "YOUR_OWNER_ID",
    version = "1.0",
    exitOnError = false,
})

app:init()
```

---

### D. Generic Custom Engine / Sandbox

Any Lua runtime with an HTTP GET function can load the bundle in three lines:

```lua
local BUNDLE_URL = "https://github.com/EpicAuth/EpicAuth-Lua-SDK/releases/latest/download/epicauth.bundle.lua"
local source = MyEngineHttpGet(BUNDLE_URL)
local EpicAuth = assert((loadstring or load)(source, "epicauth.bundle.lua"))()

-- Paste your snippet from https://epicauth.cc/app
local app = EpicAuth.new({
    name = "YOUR_APP_NAME",
    ownerid = "YOUR_OWNER_ID",
    version = "1.0",
    exitOnError = false,
    -- Optional: bridge SDK POST requests if your engine uses a custom HTTP API
    http_handler = function(url, headers, body)
        return MyEngineHttpPost(url, headers, body)
    end,
})

app:init()
```

---

## 4. Best Practices (For Developers & AI Assistants)

1. **Download and initialize ONCE at startup**: Never re-download `epicauth.bundle.lua` or call `EpicAuth.new(...)` / `app:init()` inside loops, callbacks, or per-player handlers.
2. **Always set `exitOnError = false`** in game servers and sandboxes so authentication errors raise a catchable `EpicAuthError` instead of terminating the host process.
3. **Never pass `session_id` manually**: `app` encapsulates `session_id` privately and attaches it automatically to every session-bound call.
4. **Use the exact dashboard snippet**: Pass `name`, `ownerid`, and `version` directly in `EpicAuth.new({ ... })` as copied from **https://epicauth.cc/app** — `os.getenv` is not required (and is unavailable in most game sandboxes).
