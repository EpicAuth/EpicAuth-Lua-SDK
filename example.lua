local EpicAuth = require("epicauth")
local EpicAuthError = EpicAuth.EpicAuthError

-- Obtain your credentials from https://epicauth.cc/app
-- Prefer setting EPICAUTH_APP_NAME, EPICAUTH_OWNER_ID, and EPICAUTH_APP_VERSION in your environment.
local app = EpicAuth.new({
    name = assert(os.getenv("EPICAUTH_APP_NAME"), "Set EPICAUTH_APP_NAME from https://epicauth.cc/app"),
    ownerid = assert(os.getenv("EPICAUTH_OWNER_ID"), "Set EPICAUTH_OWNER_ID from https://epicauth.cc/app"),
    version = assert(os.getenv("EPICAUTH_APP_VERSION"), "Set EPICAUTH_APP_VERSION from https://epicauth.cc/app"),
    loggingEnabled = false,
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
    os.exit(1)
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
-- local license_key = assert(os.getenv("EPICAUTH_LICENSE"), "Set EPICAUTH_LICENSE")
-- app:license({ license = license_key })
-- local user = app:get_user_data()
-- print("Logged in user:", user.username)
-- print("Subscription:", user.subscription)
-- print("Expires at:", user.expires)

-- Example 2: Authenticate with Username and Password
-- app:login({
--     username = assert(os.getenv("EPICAUTH_USERNAME")),
--     password = assert(os.getenv("EPICAUTH_PASSWORD")),
-- })
-- print("Logged in user:", app:get_user_data().username)
