# Getting Started with EpicAuth Lua SDK

This guide walks you through installing, configuring, and authenticating with the EpicAuth Lua SDK (`v1.1.0`, API v1.3) across **Lua 5.1, 5.2, 5.3, 5.4, and LuaJIT**.

---

## 1. Distribution & Installation Targets

### Target A: LuaRocks Package Manager
Recommended for standard Lua CLI tools, daemons, and desktop applications:

```bash
luarocks install epicauth
```

```lua
local EpicAuth = require("epicauth")
```

### Target B: Single-File Standalone Bundle (`epicauth.bundle.lua`)
Recommended for embedded runtimes, game engines (**Roblox**, **FiveM**, **GameGuardian**), and strict sandboxes without LuaRocks:

1. **Local file**: Download `epicauth.bundle.lua` from [GitHub Releases](https://github.com/EpicAuth/EpicAuth-Lua-SDK/releases) (or build from source with `lua scripts/bundle.lua`) and load it with `dofile("epicauth.bundle.lua")`.
2. **In-memory remote download (no file paths needed)**: Download directly from `https://github.com/EpicAuth/EpicAuth-Lua-SDK/releases/latest/download/epicauth.bundle.lua` and execute `(loadstring or load)(body)()` — see [Remote Bundle Loading](remote-bundle-loading.md) for Roblox, FiveM, and GameGuardian examples.

### Target C: Multi-File Source Integration (Vendoring)
Copy `epicauth.lua` and `src/epicauth/` into your project and ensure `package.path` includes `./?.lua;./src/?.lua;./src/?/init.lua;`.

---

## 2. Copy Your Dashboard Snippet

Retrieve your application initialization snippet directly from the EpicAuth Dashboard at **https://epicauth.cc/app**:

- **App Name (`name`)**: Manage Applications -> Application Name
- **Owner ID (`ownerid`)**: Account Settings -> OwnerID (10 characters)
- **Version (`version`)**: Configured application version (e.g., `"1.0"`)

```lua
local app = EpicAuth.new({
    name = "YOUR_APP_NAME",
    ownerid = "YOUR_OWNER_ID",
    version = "1.0",
    exitOnError = false -- recommended for game servers/sandboxes
})
```

---

## 3. Single-Instance Initialization

Construct **one** `EpicAuth` instance per EpicAuth application at startup, call `app:init()` **once**, and reuse that same instance for all subsequent calls:

```lua
local EpicAuth = require("epicauth")
local EpicAuthError = EpicAuth.EpicAuthError

-- Paste your snippet from https://epicauth.cc/app
local app = EpicAuth.new({
    name = "YOUR_APP_NAME",
    ownerid = "YOUR_OWNER_ID",
    version = "1.0",
    exitOnError = false -- recommended for game servers/sandboxes
})

local ok, err = pcall(function()
    app:init()
end)

if not ok then
    if EpicAuthError.is(err, EpicAuth.Errors.OUTDATED_VERSION) then
        print("Update required:", err.download_url or err.message)
    else
        print("Initialization failed:", tostring(err))
    end
    return
end
```

By default, `exitOnError = false`, so failures raise structured `EpicAuthError` objects instead of terminating the host process. Pass `exitOnError = true` if you want CLI scripts to exit on error automatically.

---

## 4. Basic Authentication Flows

### License Key Authentication
```lua
app:license({ license = "USER_LICENSE_KEY" })

local user = app:get_user_data()
print("Logged in as:", user.username)
print("Subscription:", user.subscription)
print("Expires (Unix):", user.expires)
```

### Username & Password Login
```lua
app:login({
    username = "john_doe",
    password = "secret_password",
    code = nil, -- optional 2FA code
})

local user = app:get_user_data()
print("Welcome back:", user.username)
```

### Clean Shutdown
```lua
app:logout()
```

See [Remote Bundle Loading](remote-bundle-loading.md), [Session Lifecycle](session-lifecycle.md), and [API Reference](api-reference.md) for full details.
