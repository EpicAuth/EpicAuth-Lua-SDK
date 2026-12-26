local function load_internal(name)
    local ok, mod = pcall(require, "epicauth." .. name)
    if ok then return mod end
    ok, mod = pcall(require, "src.epicauth." .. name)
    if ok then return mod end
    return require(name)
end

local client = load_internal("client")
local EpicAuthError = load_internal("errors")
local crypto = load_internal("crypto")

local EpicAuth = client.EpicAuth
EpicAuth.VERSION = "1.1.0"
EpicAuth.EpicAuth = EpicAuth
EpicAuth.Client = EpicAuth
EpicAuth.EpicAuthError = EpicAuthError
EpicAuth.Errors = EpicAuthError.codes
EpicAuth.DEFAULT_BASE_URL = crypto.DEFAULT_BASE_URL
EpicAuth.DEFAULT_PUBLIC_KEY = crypto.DEFAULT_PUBLIC_KEY

setmetatable(EpicAuth, {
    __call = function(_, options)
        return EpicAuth.new(options)
    end,
})

return EpicAuth
