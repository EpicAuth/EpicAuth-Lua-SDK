local EpicAuth = require("epicauth")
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
        print("Application is outdated. Download:", err.download_url or "contact the owner")
    else
        print("Initialization failed:", tostring(err))
    end
    return
end

print("Connected:", tostring(app))

-- 2. Fetch application stats (reusing the same initialized instance)
local stats = app:fetch_stats()
if stats then
    print(string.format([[
App Data:
  Number of users: %s
  Online users: %s
  Number of keys: %s
  Application Version: %s
  Customer panel link: %s
]], stats.numUsers, stats.onlineUsers, stats.numKeys, stats.app_ver, stats.customer_panel))
end

-- Example 1: Authenticate with License Key
-- app:license({ license = "YOUR-LICENSE-KEY" })
-- local user = app:get_user_data()
-- print("Logged in user:", user.username)
-- print("Subscription:", user.subscription)
-- print("Expires at:", user.expires)

-- Example 2: Authenticate with Username and Password
-- app:login({
--     username = "username",
--     password = "password",
-- })
-- print("Logged in user:", app:get_user_data().username)
