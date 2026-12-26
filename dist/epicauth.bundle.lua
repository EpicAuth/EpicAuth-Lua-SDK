--[==[
================================================================================
EpicAuth Lua SDK - Standalone Single-File Distribution Bundle
Version:  1.1.0
Homepage: https://epicauth.cc
License:  Elastic License 2.0

This standalone bundle contains all official EpicAuth SDK modules packaged into
a single zero-dependency file for use in embedded runtimes, game engines
(Roblox, FiveM, GameGuardian), plugin sandboxes, and environments without LuaRocks.

USAGE MODES:
  1. Direct file load (sandboxes):
     local EpicAuth = dofile("epicauth.bundle.lua")
  2. Evaluated load:
     local EpicAuth = loadfile("epicauth.bundle.lua")()
  3. Standard module require (when in package.path):
     local EpicAuth = require("epicauth.bundle")

INITIALIZATION:
  local app = EpicAuth.new({
      name = "YOUR_APP_NAME",
      ownerid = "YOUR_OWNER_ID",
      version = "1.0",
      exitOnError = false -- recommended for game servers/sandboxes
  })
  app:init()
================================================================================
--]==]

return (function(...)
    local _ENV = _ENV
    local _G = _G or (_ENV and _ENV._G) or {}
    local _modules = {}
    local _loaded = {}

    -- Custom isolated require wrapper for strict sandboxed runtimes
    local function _custom_require(modname)
        if type(modname) ~= "string" then
            error("module name must be a string", 2)
        end

        local canonical = modname
        if canonical:sub(1, 13) == "src.epicauth." then
            canonical = "epicauth." .. canonical:sub(14)
        elseif canonical == "src.epicauth" or canonical == "epicauth.bundle" then
            canonical = "epicauth"
        end

        if not _modules[canonical] and _modules["epicauth." .. canonical] then
            canonical = "epicauth." .. canonical
        end

        if canonical == "epicauth" then
            canonical = "epicauth.init"
        end

        if _loaded[canonical] ~= nil then
            return _loaded[canonical]
        end

        local loader = _modules[canonical]
        if loader then
            local res = loader(_custom_require, _loaded)
            if res == nil then res = true end
            _loaded[canonical] = res
            return res
        end

        local glob_req = rawget(_G, "require")
        if type(glob_req) == "function" and glob_req ~= _custom_require then
            return glob_req(modname)
        end

        error(string.format("module '%s' not found in EpicAuth bundle", tostring(modname)), 2)
    end

    -- Register module loaders in package.preload if available
    if type(package) == "table" and type(package.preload) == "table" then
        local preload = package.preload
        preload["epicauth"] = function() return _custom_require("epicauth.init") end
        preload["epicauth.bundle"] = function() return _custom_require("epicauth.init") end
        preload["epicauth.init"] = function() return _custom_require("epicauth.init") end
        preload["epicauth.client"] = function() return _custom_require("epicauth.client") end
        preload["epicauth.crypto"] = function() return _custom_require("epicauth.crypto") end
        preload["epicauth.errors"] = function() return _custom_require("epicauth.errors") end
        preload["epicauth.http"] = function() return _custom_require("epicauth.http") end
        preload["epicauth.hwid"] = function() return _custom_require("epicauth.hwid") end
        preload["epicauth.json"] = function() return _custom_require("epicauth.json") end
    end

    ----------------------------------------------------------------------------
    -- Module: epicauth.errors (src/epicauth/errors.lua)
    ----------------------------------------------------------------------------
    _modules["epicauth.errors"] = function(require, _LOADED)
local EpicAuthError = {}
EpicAuthError.__index = EpicAuthError

EpicAuthError.codes = {
    INVALID_CONFIG = "INVALID_CONFIG",
    INVALID_APPLICATION = "INVALID_APPLICATION",
    OUTDATED_VERSION = "OUTDATED_VERSION",
    NOT_INITIALIZED = "NOT_INITIALIZED",
    ALREADY_INITIALIZED = "ALREADY_INITIALIZED",
    MISSING_SIGNATURE_HEADERS = "MISSING_SIGNATURE_HEADERS",
    CLOCK_DESYNC = "CLOCK_DESYNC",
    SIGNATURE_VERIFICATION_FAILED = "SIGNATURE_VERIFICATION_FAILED",
    MISSING_SUBSCRIPTIONS = "MISSING_SUBSCRIPTIONS",
    BLACKLISTED = "BLACKLISTED",
    NETWORK_ERROR = "NETWORK_ERROR",
    JSON_DECODE_ERROR = "JSON_DECODE_ERROR",
    API_ERROR = "API_ERROR",
    IMMUTABLE_STATE = "IMMUTABLE_STATE",
}

function EpicAuthError.new(message, opts_or_status)
    local self = setmetatable({}, EpicAuthError)
    self.name = "EpicAuthError"
    self.message = tostring(message or "EpicAuth error")

    if type(opts_or_status) == "table" then
        self.code = opts_or_status.code or EpicAuthError.codes.API_ERROR
        self.status = opts_or_status.status or opts_or_status.status_code
        self.download_url = opts_or_status.download_url
        self.clock_diff = opts_or_status.clock_diff
        self.cause = opts_or_status.cause
    else
        self.code = EpicAuthError.codes.API_ERROR
        self.status = opts_or_status
        self.download_url = nil
        self.clock_diff = nil
        self.cause = nil
    end

    return self
end

function EpicAuthError.is(err, code)
    if type(err) ~= "table" then
        return false
    end
    local is_err = getmetatable(err) == EpicAuthError or err.name == "EpicAuthError"
    if not is_err then
        return false
    end
    if code ~= nil then
        return err.code == code
    end
    return true
end

function EpicAuthError.invalid_config(message)
    return EpicAuthError.new(message or "Invalid configuration", {
        code = EpicAuthError.codes.INVALID_CONFIG,
    })
end

function EpicAuthError.invalid_application(message)
    return EpicAuthError.new(message or "This application does not exist", {
        code = EpicAuthError.codes.INVALID_APPLICATION,
    })
end

function EpicAuthError.outdated_version(download_url, message)
    local msg = message
    if not msg then
        if download_url and #tostring(download_url) > 0 then
            msg = "Application is outdated; download update at: " .. tostring(download_url)
        else
            msg = "Application version is outdated and no download link was provided"
        end
    end
    return EpicAuthError.new(msg, {
        code = EpicAuthError.codes.OUTDATED_VERSION,
        download_url = (download_url and #tostring(download_url) > 0) and tostring(download_url) or nil,
    })
end

function EpicAuthError.not_initialized(message)
    return EpicAuthError.new(
        message or "Client is not initialized; call init() once before other EpicAuth methods",
        { code = EpicAuthError.codes.NOT_INITIALIZED }
    )
end

function EpicAuthError.already_initialized(message)
    return EpicAuthError.new(message or "Client is already initialized", {
        code = EpicAuthError.codes.ALREADY_INITIALIZED,
    })
end

function EpicAuthError.missing_signature_headers(message)
    return EpicAuthError.new(message or "Missing signature or timestamp in response headers", {
        code = EpicAuthError.codes.MISSING_SIGNATURE_HEADERS,
    })
end

function EpicAuthError.clock_desync(clock_diff, message)
    local diff = tonumber(clock_diff) or 0
    local msg = message or string.format(
        "Time difference is too large (%d seconds); sync your system clock",
        diff
    )
    return EpicAuthError.new(msg, {
        code = EpicAuthError.codes.CLOCK_DESYNC,
        clock_diff = diff,
    })
end

function EpicAuthError.signature_failed(message)
    return EpicAuthError.new(
        message or "Signature verification failed. Response may have been tampered with.",
        { code = EpicAuthError.codes.SIGNATURE_VERIFICATION_FAILED }
    )
end

function EpicAuthError.missing_subscriptions(message)
    return EpicAuthError.new(message or "Missing or invalid user subscriptions", {
        code = EpicAuthError.codes.MISSING_SUBSCRIPTIONS,
    })
end

function EpicAuthError.blacklisted(message)
    return EpicAuthError.new(message or "Client is blacklisted", {
        code = EpicAuthError.codes.BLACKLISTED,
    })
end

function EpicAuthError.network_error(message, cause)
    return EpicAuthError.new(message or "HTTP request failed", {
        code = EpicAuthError.codes.NETWORK_ERROR,
        cause = cause,
    })
end

function EpicAuthError.json_decode_error(message, cause)
    return EpicAuthError.new(message or "Failed to decode response JSON", {
        code = EpicAuthError.codes.JSON_DECODE_ERROR,
        cause = cause,
    })
end

function EpicAuthError.api_error(message, status)
    return EpicAuthError.new(message or "EpicAuth API error", {
        code = EpicAuthError.codes.API_ERROR,
        status = status,
    })
end

function EpicAuthError.immutable_state(message)
    return EpicAuthError.new(message or "EpicAuth client state is encapsulated and read-only", {
        code = EpicAuthError.codes.IMMUTABLE_STATE,
    })
end

function EpicAuthError:__tostring()
    local prefix = "EpicAuthError"
    if self.code and self.code ~= "" then
        prefix = prefix .. "[" .. tostring(self.code) .. "]"
    end
    if self.status then
        return string.format("%s (%s): %s", prefix, tostring(self.status), self.message)
    end
    return string.format("%s: %s", prefix, self.message)
end

return EpicAuthError
    end

    ----------------------------------------------------------------------------
    -- Module: epicauth.json (src/epicauth/json.lua)
    ----------------------------------------------------------------------------
    _modules["epicauth.json"] = function(require, _LOADED)
local JSON = {}

local function sanitize_nulls(val, null_sentinel)
    if null_sentinel ~= nil and val == null_sentinel then
        return nil
    end
    if type(val) == "table" then
        for k, v in pairs(val) do
            if null_sentinel ~= nil and v == null_sentinel then
                val[k] = nil
            elseif type(v) == "table" then
                sanitize_nulls(v, null_sentinel)
            end
        end
    end
    return val
end

local candidates = { "cjson.safe", "cjson", "dkjson", "lunajson", "json" }
for _, name in ipairs(candidates) do
    local ok, mod = pcall(require, name)
    if ok and type(mod) == "table" and (mod.decode or mod.parse) then
        local raw_decode = mod.decode or mod.parse
        local raw_encode = mod.encode or mod.stringify
        local null_sentinel = mod.null

        function JSON.decode(str)
            if type(str) ~= "string" or #str == 0 then
                return nil, "empty JSON input"
            end
            local ok_dec, val, err = pcall(raw_decode, str)
            if not ok_dec then
                return nil, tostring(val)
            end
            if val == nil and err ~= nil then
                return nil, tostring(err)
            end
            return sanitize_nulls(val, null_sentinel)
        end

        function JSON.encode(val)
            return raw_encode(val)
        end

        return JSON
    end
end

local function skip_whitespace(str, idx)
    local len = #str
    while idx <= len do
        local b = str:byte(idx)
        if b == 32 or b == 9 or b == 10 or b == 13 then
            idx = idx + 1
        else
            break
        end
    end
    return idx
end

local parse_value

local function parse_string(str, idx)
    idx = idx + 1
    local res = {}
    local len = #str
    while idx <= len do
        local c = str:sub(idx, idx)
        if c == '"' then
            return table.concat(res), idx + 1
        elseif c == "\\" then
            idx = idx + 1
            if idx > len then
                return nil, idx, "unterminated escape sequence"
            end
            local esc = str:sub(idx, idx)
            if esc == '"' or esc == "\\" or esc == "/" then
                table.insert(res, esc)
            elseif esc == "b" then
                table.insert(res, "\b")
            elseif esc == "f" then
                table.insert(res, "\f")
            elseif esc == "n" then
                table.insert(res, "\n")
            elseif esc == "r" then
                table.insert(res, "\r")
            elseif esc == "t" then
                table.insert(res, "\t")
            elseif esc == "u" then
                local hex = str:sub(idx + 1, idx + 4)
                local code = (#hex == 4) and tonumber(hex, 16) or nil
                if code then
                    if code < 128 then
                        table.insert(res, string.char(code))
                    elseif code < 2048 then
                        table.insert(res, string.char(
                            192 + math.floor(code / 64),
                            128 + (code % 64)
                        ))
                    else
                        table.insert(res, string.char(
                            224 + math.floor(code / 4096),
                            128 + (math.floor(code / 64) % 64),
                            128 + (code % 64)
                        ))
                    end
                    idx = idx + 4
                else
                    return nil, idx, "invalid unicode escape"
                end
            else
                return nil, idx, "invalid escape character: " .. esc
            end
            idx = idx + 1
        else
            table.insert(res, c)
            idx = idx + 1
        end
    end
    return nil, idx, "unterminated string"
end

local function parse_number(str, idx)
    local num_str = str:match("^-?%d+%.?%d*[eE]?[+-]?%d*", idx)
    if num_str and #num_str > 0 then
        local num = tonumber(num_str)
        if num ~= nil then
            return num, idx + #num_str
        end
    end
    return nil, idx, "invalid number at position " .. tostring(idx)
end

local function parse_array(str, idx)
    idx = idx + 1
    local arr = {}
    idx = skip_whitespace(str, idx)
    if str:sub(idx, idx) == "]" then
        return arr, idx + 1
    end
    local len = #str
    while idx <= len do
        local val, next_idx, err = parse_value(str, idx)
        if err then
            return nil, next_idx, err
        end
        table.insert(arr, val)
        idx = skip_whitespace(str, next_idx)
        local c = str:sub(idx, idx)
        if c == "]" then
            return arr, idx + 1
        elseif c == "," then
            idx = skip_whitespace(str, idx + 1)
        else
            return nil, idx, "expected ',' or ']' in array at position " .. tostring(idx)
        end
    end
    return nil, idx, "unterminated array"
end

local function parse_object(str, idx)
    idx = idx + 1
    local obj = {}
    idx = skip_whitespace(str, idx)
    if str:sub(idx, idx) == "}" then
        return obj, idx + 1
    end
    local len = #str
    while idx <= len do
        idx = skip_whitespace(str, idx)
        if str:sub(idx, idx) ~= '"' then
            return nil, idx, "expected string key at position " .. tostring(idx)
        end
        local key, next_idx, key_err = parse_string(str, idx)
        if key_err then
            return nil, next_idx, key_err
        end
        idx = skip_whitespace(str, next_idx)
        if str:sub(idx, idx) ~= ":" then
            return nil, idx, "expected ':' after object key at position " .. tostring(idx)
        end
        idx = skip_whitespace(str, idx + 1)
        local val, val_idx, val_err = parse_value(str, idx)
        if val_err then
            return nil, val_idx, val_err
        end
        obj[key] = val
        idx = skip_whitespace(str, val_idx)
        local c = str:sub(idx, idx)
        if c == "}" then
            return obj, idx + 1
        elseif c == "," then
            idx = skip_whitespace(str, idx + 1)
        else
            return nil, idx, "expected ',' or '}' in object at position " .. tostring(idx)
        end
    end
    return nil, idx, "unterminated object"
end

parse_value = function(str, idx)
    idx = skip_whitespace(str, idx)
    if idx > #str then
        return nil, idx, "unexpected end of JSON input"
    end
    local c = str:sub(idx, idx)
    if c == "{" then
        return parse_object(str, idx)
    elseif c == "[" then
        return parse_array(str, idx)
    elseif c == '"' then
        return parse_string(str, idx)
    elseif c == "t" and str:sub(idx, idx + 3) == "true" then
        return true, idx + 4
    elseif c == "f" and str:sub(idx, idx + 4) == "false" then
        return false, idx + 5
    elseif c == "n" and str:sub(idx, idx + 3) == "null" then
        return nil, idx + 4
    else
        return parse_number(str, idx)
    end
end

function JSON.decode(str)
    if type(str) ~= "string" or #str == 0 then
        return nil, "empty JSON input"
    end
    local val, next_idx, err = parse_value(str, 1)
    if err then
        return nil, err
    end
    next_idx = skip_whitespace(str, next_idx)
    if next_idx <= #str then
        return nil, "trailing characters at position " .. tostring(next_idx)
    end
    return val
end

function JSON.encode(val)
    local t = type(val)
    if t == "nil" then
        return "null"
    elseif t == "boolean" then
        return val and "true" or "false"
    elseif t == "number" then
        if val ~= val or val == math.huge or val == -math.huge then
            return "null"
        end
        return tostring(val)
    elseif t == "string" then
        local escaped = val
            :gsub("\\", "\\\\")
            :gsub('"', '\\"')
            :gsub("\b", "\\b")
            :gsub("\f", "\\f")
            :gsub("\n", "\\n")
            :gsub("\r", "\\r")
            :gsub("\t", "\\t")
        return '"' .. escaped .. '"'
    elseif t == "table" then
        local is_array = true
        local count = 0
        for k, _ in pairs(val) do
            count = count + 1
            if type(k) ~= "number" or k ~= count or math.floor(k) ~= k then
                is_array = false
            end
        end
        if count == 0 then
            return "{}"
        end
        local parts = {}
        if is_array then
            for i = 1, count do
                table.insert(parts, JSON.encode(val[i]))
            end
            return "[" .. table.concat(parts, ",") .. "]"
        else
            local keys = {}
            for k in pairs(val) do
                table.insert(keys, k)
            end
            table.sort(keys, function(a, b)
                return tostring(a) < tostring(b)
            end)
            for _, k in ipairs(keys) do
                table.insert(parts, JSON.encode(tostring(k)) .. ":" .. JSON.encode(val[k]))
            end
            return "{" .. table.concat(parts, ",") .. "}"
        end
    end
    return "null"
end

return JSON
    end

    ----------------------------------------------------------------------------
    -- Module: epicauth.crypto (src/epicauth/crypto.lua)
    ----------------------------------------------------------------------------
    _modules["epicauth.crypto"] = function(require, _LOADED)
local crypto = {}

crypto.DEFAULT_BASE_URL = "https://epicauth.cc/api/1.3/"
crypto.DEFAULT_PUBLIC_KEY = "95b38710f40927b16528a073b87d942e03bd4578d49963a19ebae177945f89ac"
crypto.MAX_CLOCK_DRIFT_SECONDS = 25

local _bit = (function()
    local floor = math.floor
    local toint = math.tointeger or floor

    local b = rawget(_G, "bit")
    if b and b.band and b.bxor and b.rshift and b.lshift then
        local band, bxor, bnot = b.band, b.bxor, b.bnot
        local rshift, lshift = b.rshift, b.lshift
        local bor = b.bor or function(x, y) return bxor(bxor(x, y), band(x, y)) end
        local ror = b.ror or function(x, n)
            return bor(rshift(x, n), lshift(x, (32 - n) % 32))
        end
        return {
            band = function(x, y) return band(x, y) % 4294967296 end,
            bxor = function(x, y) return bxor(x, y) % 4294967296 end,
            bnot = function(x) return bnot(x) % 4294967296 end,
            bor = function(x, y) return bor(x, y) % 4294967296 end,
            rshift = function(x, n) return rshift(x, n) % 4294967296 end,
            lshift = function(x, n) return lshift(x, n) % 4294967296 end,
            ror = function(x, n) return ror(x, n) % 4294967296 end,
            to32 = function(x) return toint(band(x, 0xFFFFFFFF) % 4294967296) end,
        }
    end

    local ok_load, fn_band = pcall(load, "return function(a, b) return (a & b) & 0xFFFFFFFF end")
    if ok_load and type(fn_band) == "function" then
        local band = fn_band()
        local bxor = load("return function(a, b) return (a ~ b) & 0xFFFFFFFF end")()
        local bor = load("return function(a, b) return (a | b) & 0xFFFFFFFF end")()
        local bnot = load("return function(a) return (~a) & 0xFFFFFFFF end")()
        local rshift = load("return function(a, n) return (a & 0xFFFFFFFF) >> n end")()
        local lshift = load("return function(a, n) return ((a & 0xFFFFFFFF) << n) & 0xFFFFFFFF end")()
        local ror = load(
            "return function(a, n) local u = a & 0xFFFFFFFF; "
                .. "return ((u >> n) | (u << ((32 - n) & 31))) & 0xFFFFFFFF end"
        )()
        local to32 = load("return function(a) return math.tointeger(a & 0xFFFFFFFF) end")()
        return {
            band = band, bxor = bxor, bnot = bnot, bor = bor,
            rshift = rshift, lshift = lshift, ror = ror,
            to32 = to32,
        }
    end

    local b32 = rawget(_G, "bit32")
    if b32 and b32.band and b32.bxor then
        return {
            band = b32.band, bxor = b32.bxor, bnot = b32.bnot, bor = b32.bor,
            rshift = b32.rshift, lshift = b32.lshift,
            ror = b32.rrotate or function(x, n)
                return b32.bor(b32.rshift(x, n), b32.lshift(x, (32 - n) % 32))
            end,
            to32 = function(x) return toint(b32.band(x, 0xFFFFFFFF)) end,
        }
    end

    local U32 = 4294967296
    local AND, XOR = {}, {}
    for a = 0, 15 do
        for c = 0, 15 do
            local av, cv, both, diff, place = a, c, 0, 0, 1
            for _ = 1, 4 do
                local x, y = av % 2, cv % 2
                if x == 1 and y == 1 then both = both + place end
                if x ~= y then diff = diff + place end
                av, cv, place = floor(av / 2), floor(cv / 2), place * 2
            end
            AND[a * 16 + c], XOR[a * 16 + c] = both, diff
        end
    end
    local function bitop(a, c, lookup)
        local val, place = 0, 1
        for _ = 1, 8 do
            val = val + lookup[(a % 16) * 16 + c % 16] * place
            a, c, place = floor(a / 16), floor(c / 16), place * 16
        end
        return val
    end
    local function band(a, c) return bitop(a % U32, c % U32, AND) end
    local function bxor(a, c) return bitop(a % U32, c % U32, XOR) end
    local function bor(a, c) return bxor(bxor(a, c), band(a, c)) end
    local function bnot(a) return (U32 - 1 - (a % U32)) end
    local function rshift(a, n) return floor((a % U32) / (2 ^ n)) end
    local function lshift(a, n) return ((a % (2 ^ (32 - n))) * (2 ^ n)) % U32 end
    local function ror(a, n)
        local divisor = 2 ^ n
        local x = a % U32
        return floor(x / divisor) + (x % divisor) * (2 ^ (32 - n))
    end
    return {
        band = band, bxor = bxor, bnot = bnot, bor = bor,
        rshift = rshift, lshift = lshift, ror = ror,
        to32 = function(x) return toint(floor(x) % U32) end,
    }
end)()

function crypto.sha256(msg)
    msg = msg or ""
    local band, bxor, bnot = _bit.band, _bit.bxor, _bit.bnot
    local rshift, ror, to32 = _bit.rshift, _bit.ror, _bit.to32

    local K256 = {
        0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
        0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
        0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
        0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
        0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
        0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
        0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
        0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
    }

    local len = #msg
    local extra = (55 - (len % 64)) % 64
    local bits = len * 8
    local pad = msg .. string.char(128) .. string.rep(string.char(0), extra)

    local high_bits = math.floor(bits / 4294967296)
    local low_bits = bits % 4294967296
    pad = pad .. string.char(
        math.floor(high_bits / 16777216) % 256,
        math.floor(high_bits / 65536) % 256,
        math.floor(high_bits / 256) % 256,
        high_bits % 256,
        math.floor(low_bits / 16777216) % 256,
        math.floor(low_bits / 65536) % 256,
        math.floor(low_bits / 256) % 256,
        low_bits % 256
    )

    local h0, h1, h2, h3 = 0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a
    local h4, h5, h6, h7 = 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19

    local w = {}
    for chunk = 1, #pad, 64 do
        for i = 0, 15 do
            local p = chunk + i * 4
            local b1, b2, b3, b4 = string.byte(pad, p, p + 3)
            w[i] = to32(b1 * 16777216 + b2 * 65536 + b3 * 256 + b4)
        end
        for i = 16, 63 do
            local v0 = w[i - 15]
            local s0 = bxor(bxor(ror(v0, 7), ror(v0, 18)), rshift(v0, 3))
            local v1 = w[i - 2]
            local s1 = bxor(bxor(ror(v1, 17), ror(v1, 19)), rshift(v1, 10))
            w[i] = to32(w[i - 16] + s0 + w[i - 7] + s1)
        end

        local a, b, c, d, e, f, g, h = h0, h1, h2, h3, h4, h5, h6, h7
        for i = 0, 63 do
            local s1 = bxor(bxor(ror(e, 6), ror(e, 11)), ror(e, 25))
            local ch = bxor(band(e, f), band(bnot(e), g))
            local temp1 = to32(h + s1 + ch + K256[i + 1] + w[i])
            local s0 = bxor(bxor(ror(a, 2), ror(a, 13)), ror(a, 22))
            local maj = bxor(bxor(band(a, b), band(a, c)), band(b, c))
            local temp2 = to32(s0 + maj)

            h = g
            g = f
            f = e
            e = to32(d + temp1)
            d = c
            c = b
            b = a
            a = to32(temp1 + temp2)
        end

        h0 = to32(h0 + a)
        h1 = to32(h1 + b)
        h2 = to32(h2 + c)
        h3 = to32(h3 + d)
        h4 = to32(h4 + e)
        h5 = to32(h5 + f)
        h6 = to32(h6 + g)
        h7 = to32(h7 + h)
    end

    return string.format("%08x%08x%08x%08x%08x%08x%08x%08x", h0, h1, h2, h3, h4, h5, h6, h7)
end

-- ---------------------------------------------------------------------------
-- Pure-Lua SHA-512 (32-bit hi/lo pairs, Lua 5.1-5.4 & LuaJIT compatible)
-- ---------------------------------------------------------------------------

local K512_HI = {
    0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
    0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
    0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
    0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
    0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
    0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
    0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
    0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
    0xca273ece, 0xd186b8c7, 0xeada7dd6, 0xf57d4f7f, 0x06f067aa, 0x0a637dc5, 0x113f9804, 0x1b710b35,
    0x28db77f5, 0x32caab7b, 0x3c9ebe0a, 0x431d67c4, 0x4cc5d4be, 0x597f299c, 0x5fcb6fab, 0x6c44198c,
}

local K512_LO = {
    0xd728ae22, 0x23ef65cd, 0xec4d3b2f, 0x8189dbbc, 0xf348b538, 0xb605d019, 0xaf194f9b, 0xda6d8118,
    0xa3030242, 0x45706fbe, 0x4ee4b28c, 0xd5ffb4e2, 0xf27b896f, 0x3b1696b1, 0x25c71235, 0xcf692694,
    0x9ef14ad2, 0x384f25e3, 0x8b8cd5b5, 0x77ac9c65, 0x592b0275, 0x6ea6e483, 0xbd41fbd4, 0x831153b5,
    0xee66dfab, 0x2db43210, 0x98fb213f, 0xbeef0ee4, 0x3da88fc2, 0x930aa725, 0xe003826f, 0x0a0e6e70,
    0x46d22ffc, 0x5c26c926, 0x5ac42aed, 0x9d95b3df, 0x8baf63de, 0x3c77b2a8, 0x47edaee6, 0x1482353b,
    0x4cf10364, 0xbc423001, 0xd0f89791, 0x0654be30, 0xd6ef5218, 0x5565a910, 0x5771202a, 0x32bbd1b8,
    0xb8d2d0c8, 0x5141ab53, 0xdf8eeb99, 0xe19b48a8, 0xc5c95a63, 0xe3418acb, 0x7763e373, 0xd6b2b8a3,
    0x5defb2fc, 0x43172f60, 0xa1f0ab72, 0x1a6439ec, 0x23631e28, 0xde82bde9, 0xb2c67915, 0xe372532b,
    0xea26619c, 0x21c0c207, 0xcde0eb1e, 0xee6ed178, 0x72176fba, 0xa2c898a6, 0xbef90dae, 0x131c471b,
    0x23047d84, 0x40c72493, 0x15c9bebc, 0x9c100d4c, 0xcb3e42b6, 0xfc657e2a, 0x3ad6faec, 0x4a475817,
}

local function add64(ah, al, bh, bl)
    local lo = al + bl
    local carry = math.floor(lo / 4294967296)
    return (ah + bh + carry) % 4294967296, lo % 4294967296
end

local function rotr64(hi, lo, n)
    local rshift, lshift, bor = _bit.rshift, _bit.lshift, _bit.bor
    if n < 32 then
        return bor(rshift(hi, n), lshift(lo, 32 - n)),
            bor(rshift(lo, n), lshift(hi, 32 - n))
    elseif n == 32 then
        return lo, hi
    else
        local m = n - 32
        return bor(rshift(lo, m), lshift(hi, 32 - m)),
            bor(rshift(hi, m), lshift(lo, 32 - m))
    end
end

local function shr64(hi, lo, n)
    local rshift, lshift, bor = _bit.rshift, _bit.lshift, _bit.bor
    return rshift(hi, n), bor(rshift(lo, n), lshift(hi, 32 - n))
end

local function u32_to_be(x)
    return string.char(
        math.floor(x / 16777216) % 256,
        math.floor(x / 65536) % 256,
        math.floor(x / 256) % 256,
        x % 256
    )
end

function crypto.sha512_bytes(msg)
    msg = msg or ""
    local band, bxor, bnot = _bit.band, _bit.bxor, _bit.bnot

    local len = #msg
    local extra = (111 - (len % 128)) % 128
    local bits = len * 8
    local high_bits = math.floor(bits / 4294967296)
    local low_bits = bits % 4294967296
    local pad = msg
        .. string.char(128)
        .. string.rep(string.char(0), extra)
        .. string.rep(string.char(0), 8)
        .. u32_to_be(high_bits)
        .. u32_to_be(low_bits)

    local H_hi = {
        0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a,
        0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19,
    }
    local H_lo = {
        0xf3bcc908, 0x84caa73b, 0xfe94f82b, 0x5f1d36f1,
        0xade682d1, 0x2b3e6c1f, 0xfb41bd6b, 0x137e2179,
    }

    local wh, wl = {}, {}
    for chunk = 1, #pad, 128 do
        for i = 0, 15 do
            local p = chunk + i * 8
            local b1, b2, b3, b4, b5, b6, b7, b8 = string.byte(pad, p, p + 7)
            wh[i] = b1 * 16777216 + b2 * 65536 + b3 * 256 + b4
            wl[i] = b5 * 16777216 + b6 * 65536 + b7 * 256 + b8
        end
        for i = 16, 79 do
            local v0h, v0l = wh[i - 15], wl[i - 15]
            local r1h, r1l = rotr64(v0h, v0l, 1)
            local r8h, r8l = rotr64(v0h, v0l, 8)
            local s7h, s7l = shr64(v0h, v0l, 7)
            local s0h = bxor(bxor(r1h, r8h), s7h)
            local s0l = bxor(bxor(r1l, r8l), s7l)

            local v1h, v1l = wh[i - 2], wl[i - 2]
            local r19h, r19l = rotr64(v1h, v1l, 19)
            local r61h, r61l = rotr64(v1h, v1l, 61)
            local s6h, s6l = shr64(v1h, v1l, 6)
            local s1h = bxor(bxor(r19h, r61h), s6h)
            local s1l = bxor(bxor(r19l, r61l), s6l)

            local t1h, t1l = add64(wh[i - 16], wl[i - 16], s0h, s0l)
            local t2h, t2l = add64(wh[i - 7], wl[i - 7], s1h, s1l)
            wh[i], wl[i] = add64(t1h, t1l, t2h, t2l)
        end

        local ah, al = H_hi[1], H_lo[1]
        local bh, bl = H_hi[2], H_lo[2]
        local ch, cl = H_hi[3], H_lo[3]
        local dh, dl = H_hi[4], H_lo[4]
        local eh, el = H_hi[5], H_lo[5]
        local fh, fl = H_hi[6], H_lo[6]
        local gh, gl = H_hi[7], H_lo[7]
        local hh, hl = H_hi[8], H_lo[8]

        for i = 0, 79 do
            local e14h, e14l = rotr64(eh, el, 14)
            local e18h, e18l = rotr64(eh, el, 18)
            local e41h, e41l = rotr64(eh, el, 41)
            local S1h = bxor(bxor(e14h, e18h), e41h)
            local S1l = bxor(bxor(e14l, e18l), e41l)

            local chh = bxor(band(eh, fh), band(bnot(eh), gh))
            local chl = bxor(band(el, fl), band(bnot(el), gl))

            local t1h, t1l = add64(hh, hl, S1h, S1l)
            t1h, t1l = add64(t1h, t1l, chh, chl)
            t1h, t1l = add64(t1h, t1l, K512_HI[i + 1], K512_LO[i + 1])
            t1h, t1l = add64(t1h, t1l, wh[i], wl[i])

            local a28h, a28l = rotr64(ah, al, 28)
            local a34h, a34l = rotr64(ah, al, 34)
            local a39h, a39l = rotr64(ah, al, 39)
            local S0h = bxor(bxor(a28h, a34h), a39h)
            local S0l = bxor(bxor(a28l, a34l), a39l)

            local majh = bxor(bxor(band(ah, bh), band(ah, ch)), band(bh, ch))
            local majl = bxor(bxor(band(al, bl), band(al, cl)), band(bl, cl))

            local t2h, t2l = add64(S0h, S0l, majh, majl)

            hh, hl = gh, gl
            gh, gl = fh, fl
            fh, fl = eh, el
            eh, el = add64(dh, dl, t1h, t1l)
            dh, dl = ch, cl
            ch, cl = bh, bl
            bh, bl = ah, al
            ah, al = add64(t1h, t1l, t2h, t2l)
        end

        H_hi[1], H_lo[1] = add64(H_hi[1], H_lo[1], ah, al)
        H_hi[2], H_lo[2] = add64(H_hi[2], H_lo[2], bh, bl)
        H_hi[3], H_lo[3] = add64(H_hi[3], H_lo[3], ch, cl)
        H_hi[4], H_lo[4] = add64(H_hi[4], H_lo[4], dh, dl)
        H_hi[5], H_lo[5] = add64(H_hi[5], H_lo[5], eh, el)
        H_hi[6], H_lo[6] = add64(H_hi[6], H_lo[6], fh, fl)
        H_hi[7], H_lo[7] = add64(H_hi[7], H_lo[7], gh, gl)
        H_hi[8], H_lo[8] = add64(H_hi[8], H_lo[8], hh, hl)
    end

    local out = {}
    for i = 1, 8 do
        out[i] = u32_to_be(H_hi[i]) .. u32_to_be(H_lo[i])
    end
    return table.concat(out)
end

-- ---------------------------------------------------------------------------
-- Hex encoding / strict decoding
-- ---------------------------------------------------------------------------

function crypto.hex_to_bytes(hex)
    if type(hex) ~= "string" then
        return nil, "hex input must be a string"
    end
    local cleaned = hex:gsub("^%s+", ""):gsub("%s+$", "")
    if #cleaned == 0 or (#cleaned % 2) ~= 0 then
        return nil, "invalid hex length"
    end
    if cleaned:find("[^%x]") then
        return nil, "invalid hex character"
    end
    local out = {}
    for i = 1, #cleaned, 2 do
        out[#out + 1] = string.char(tonumber(cleaned:sub(i, i + 1), 16))
    end
    return table.concat(out)
end

function crypto.bytes_to_hex(bytes)
    if type(bytes) ~= "string" then
        return ""
    end
    local out = {}
    for i = 1, #bytes do
        out[i] = string.format("%02x", string.byte(bytes, i))
    end
    return table.concat(out)
end

-- ---------------------------------------------------------------------------
-- Pure-Lua RFC 8032 Ed25519 Verification (TweetNaCl 16-limb GF(2^255 - 19))
-- ---------------------------------------------------------------------------

local function gf(init)
    local r = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 }
    if init then
        for i = 1, #init do
            r[i] = init[i]
        end
    end
    return r
end

local GF0 = gf()
local GF1 = gf({ 1 })
local ED_D = gf({
    0x78a3, 0x1359, 0x4dca, 0x75eb, 0xd8ab, 0x4141, 0x0a4d, 0x0070,
    0xe898, 0x7779, 0x4079, 0x8cc7, 0xfe73, 0x2b6f, 0x6cee, 0x5203,
})
local ED_D2 = gf({
    0xf159, 0x26b2, 0x9b94, 0xebd6, 0xb156, 0x8283, 0x149a, 0x00e0,
    0xd130, 0xeef3, 0x80f2, 0x198e, 0xfce7, 0x56df, 0xd9dc, 0x2406,
})
local ED_X = gf({
    0xd51a, 0x8f25, 0x2d60, 0xc956, 0xa7b2, 0x9525, 0xc760, 0x692c,
    0xdc5c, 0xfdd6, 0xe231, 0xc0a4, 0x53fe, 0xcd6e, 0x36d3, 0x2169,
})
local ED_Y = gf({
    0x6658, 0x6666, 0x6666, 0x6666, 0x6666, 0x6666, 0x6666, 0x6666,
    0x6666, 0x6666, 0x6666, 0x6666, 0x6666, 0x6666, 0x6666, 0x6666,
})
local ED_I = gf({
    0xa0b0, 0x4a0e, 0x1b27, 0xc4ee, 0xe478, 0xad2f, 0x1806, 0x2f43,
    0xd7a7, 0x3dfb, 0x0099, 0x2b4d, 0xdf0b, 0x4fc1, 0x2480, 0x2b83,
})
local ED_L = {
    0xed, 0xd3, 0xf5, 0x5c, 0x1a, 0x63, 0x12, 0x58,
    0xd6, 0x9c, 0xf7, 0xa2, 0xde, 0xf9, 0xde, 0x14,
    0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
    0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x10,
}

local function car25519(o)
    local floor = math.floor
    for i = 1, 16 do
        local c = floor(o[i] / 65536)
        o[i] = o[i] - c * 65536
        if i < 16 then
            o[i + 1] = o[i + 1] + c
        else
            o[1] = o[1] + 38 * c
        end
    end
end

local function gf_add(o, a, b)
    for i = 1, 16 do
        o[i] = a[i] + b[i]
    end
end

local function gf_sub(o, a, b)
    for i = 1, 16 do
        o[i] = a[i] - b[i]
    end
end

local function gf_mul(o, a, b)
    local t = {}
    for i = 1, 31 do
        t[i] = 0
    end
    for i = 1, 16 do
        local ai = a[i]
        for j = 1, 16 do
            t[i + j - 1] = t[i + j - 1] + ai * b[j]
        end
    end
    for i = 1, 15 do
        t[i] = t[i] + 38 * t[i + 16]
    end
    for i = 1, 16 do
        o[i] = t[i]
    end
    car25519(o)
    car25519(o)
end

local function gf_sq(o, a)
    gf_mul(o, a, a)
end

local function gf_set(o, a)
    for i = 1, 16 do
        o[i] = a[i]
    end
end

local function gf_inv(o, i)
    local c = gf(i)
    for a = 253, 0, -1 do
        gf_sq(c, c)
        if a ~= 2 and a ~= 4 then
            gf_mul(c, c, i)
        end
    end
    gf_set(o, c)
end

local function gf_pow2523(o, i)
    local c = gf(i)
    for a = 250, 0, -1 do
        gf_sq(c, c)
        if a ~= 1 then
            gf_mul(c, c, i)
        end
    end
    gf_set(o, c)
end

local function gf_pack(n)
    local t = gf(n)
    car25519(t)
    car25519(t)
    car25519(t)
    local m = gf()
    for _ = 1, 2 do
        m[1] = t[1] - 0xffed
        for i = 2, 15 do
            local carry = 0
            if m[i - 1] < 0 then
                carry = 1
                m[i - 1] = m[i - 1] + 65536
            end
            m[i] = t[i] - 0xffff - carry
        end
        local carry = 0
        if m[15] < 0 then
            carry = 1
            m[15] = m[15] + 65536
        end
        m[16] = t[16] - 0x7fff - carry
        if m[16] >= 0 then
            gf_set(t, m)
        end
    end
    local out = {}
    for i = 1, 16 do
        out[2 * i - 1] = t[i] % 256
        out[2 * i] = math.floor(t[i] / 256) % 256
    end
    return out
end

local function gf_neq(a, b)
    local c = gf_pack(a)
    local d = gf_pack(b)
    for i = 1, 32 do
        if c[i] ~= d[i] then
            return true
        end
    end
    return false
end

local function gf_par(a)
    local d = gf_pack(a)
    return d[1] % 2
end

local function gf_unpack(o, bytes)
    for i = 1, 16 do
        o[i] = bytes[2 * i - 1] + bytes[2 * i] * 256
    end
    o[16] = o[16] % 32768
end

local function pt_new()
    return { gf(), gf(), gf(), gf() }
end

local function pt_add(p, q)
    local a, b, c, d = gf(), gf(), gf(), gf()
    local t, e, f, g, h = gf(), gf(), gf(), gf(), gf()

    gf_sub(a, p[2], p[1])
    gf_sub(t, q[2], q[1])
    gf_mul(a, a, t)
    gf_add(b, p[1], p[2])
    gf_add(t, q[1], q[2])
    gf_mul(b, b, t)
    gf_mul(c, p[4], q[4])
    gf_mul(c, c, ED_D2)
    gf_mul(d, p[3], q[3])
    gf_add(d, d, d)
    gf_sub(e, b, a)
    gf_sub(f, d, c)
    gf_add(g, d, c)
    gf_add(h, b, a)

    gf_mul(p[1], e, f)
    gf_mul(p[2], h, g)
    gf_mul(p[3], g, f)
    gf_mul(p[4], e, h)
end

local function pt_scalarmult(p, q, s_bytes)
    gf_set(p[1], GF0)
    gf_set(p[2], GF1)
    gf_set(p[3], GF1)
    gf_set(p[4], GF0)

    local acc = { gf(q[1]), gf(q[2]), gf(q[3]), gf(q[4]) }
    for i = 1, 32 do
        local byte = s_bytes[i]
        for bit_idx = 0, 7 do
            if math.floor(byte / (2 ^ bit_idx)) % 2 == 1 then
                pt_add(p, acc)
            end
            pt_add(acc, acc)
        end
    end
end

local function pt_scalarbase(p, s_bytes)
    local q = pt_new()
    gf_set(q[1], ED_X)
    gf_set(q[2], ED_Y)
    gf_set(q[3], GF1)
    gf_mul(q[4], ED_X, ED_Y)
    pt_scalarmult(p, q, s_bytes)
end

local function pt_pack(p)
    local tx, ty, zi = gf(), gf(), gf()
    gf_inv(zi, p[3])
    gf_mul(tx, p[1], zi)
    gf_mul(ty, p[2], zi)
    local r = gf_pack(ty)
    if gf_par(tx) == 1 then
        r[32] = r[32] + 128
    end
    return r
end

local function pt_unpack_neg(r, bytes)
    local t, chk, num, den, den2, den4, den6 = gf(), gf(), gf(), gf(), gf(), gf(), gf()
    gf_set(r[3], GF1)
    gf_unpack(r[2], bytes)
    gf_sq(num, r[2])
    gf_mul(den, num, ED_D)
    gf_sub(num, num, r[3])
    gf_add(den, r[3], den)

    gf_sq(den2, den)
    gf_sq(den4, den2)
    gf_mul(den6, den4, den2)
    gf_mul(t, den6, num)
    gf_mul(t, t, den)

    gf_pow2523(t, t)
    gf_mul(t, t, num)
    gf_mul(t, t, den)
    gf_mul(t, t, den)
    gf_mul(r[1], t, den)

    gf_sq(chk, r[1])
    gf_mul(chk, chk, den)
    if gf_neq(chk, num) then
        gf_mul(r[1], r[1], ED_I)
    end

    gf_sq(chk, r[1])
    gf_mul(chk, chk, den)
    if gf_neq(chk, num) then
        return false
    end

    local sign = math.floor(bytes[32] / 128) % 2
    if gf_par(r[1]) == sign then
        gf_sub(r[1], GF0, r[1])
    end

    gf_mul(r[4], r[1], r[2])
    return true
end

local function reduce_mod_L(x)
    local floor = math.floor
    for i = 64, 33, -1 do
        local carry = 0
        local j = i - 32
        local k = i - 12
        while j < k do
            x[j] = x[j] + carry - 16 * x[i] * ED_L[j - (i - 32) + 1]
            carry = floor((x[j] + 128) / 256)
            x[j] = x[j] - carry * 256
            j = j + 1
        end
        x[j] = x[j] + carry
        x[i] = 0
    end

    local top = floor(x[32] / 16)
    local carry = 0
    for j = 1, 32 do
        x[j] = x[j] + carry - top * ED_L[j]
        carry = floor(x[j] / 256)
        x[j] = x[j] - carry * 256
    end
    for j = 1, 32 do
        x[j] = x[j] - carry * ED_L[j]
    end

    local r = {}
    for j = 1, 31 do
        x[j + 1] = x[j + 1] + floor(x[j] / 256)
        r[j] = x[j] % 256
    end
    r[32] = x[32] % 256
    return r
end

local function is_scalar_canonical(s_bytes)
    for i = 32, 1, -1 do
        if s_bytes[i] < ED_L[i] then
            return true
        elseif s_bytes[i] > ED_L[i] then
            return false
        end
    end
    return false
end

local function verify_ed25519_pure(sig_bytes, msg, pk_bytes)
    local pk = {}
    for i = 1, 32 do
        pk[i] = string.byte(pk_bytes, i)
    end
    local sig_r = {}
    local sig_s = {}
    for i = 1, 32 do
        sig_r[i] = string.byte(sig_bytes, i)
        sig_s[i] = string.byte(sig_bytes, 32 + i)
    end

    if not is_scalar_canonical(sig_s) then
        return false
    end

    local q_neg = pt_new()
    if not pt_unpack_neg(q_neg, pk) then
        return false
    end

    local h_raw = crypto.sha512_bytes(sig_bytes:sub(1, 32) .. pk_bytes .. msg)
    local h_arr = {}
    for i = 1, 64 do
        h_arr[i] = string.byte(h_raw, i)
    end
    local h_reduced = reduce_mod_L(h_arr)

    local p = pt_new()
    local q = pt_new()
    pt_scalarmult(p, q_neg, h_reduced)
    pt_scalarbase(q, sig_s)
    pt_add(p, q)

    local check_r = pt_pack(p)
    for i = 1, 32 do
        if check_r[i] ~= sig_r[i] then
            return false
        end
    end
    return true
end

function crypto.verify_signature(signature_hex, message_str, public_key_hex)
    local sig_bytes, sig_err = crypto.hex_to_bytes(signature_hex)
    if not sig_bytes then
        return false, "Invalid signature hex: " .. tostring(sig_err)
    end
    if #sig_bytes ~= 64 then
        return false, string.format("Invalid signature length: got %d, want 64", #sig_bytes)
    end

    local pk_bytes, pk_err = crypto.hex_to_bytes(public_key_hex)
    if not pk_bytes then
        return false, "Invalid public key hex: " .. tostring(pk_err)
    end
    if #pk_bytes ~= 32 then
        return false, string.format("Invalid public key length: got %d, want 32", #pk_bytes)
    end

    local msg = tostring(message_str or "")

    local ok_mono, monocypher = pcall(require, "monocypher")
    if ok_mono and monocypher and monocypher.check then
        return monocypher.check(sig_bytes, pk_bytes, msg) == true
    end

    local ok_sodium, sodium = pcall(require, "luasodium")
    if ok_sodium and sodium and sodium.crypto_sign and sodium.crypto_sign.verify_detached then
        return sodium.crypto_sign.verify_detached(sig_bytes, msg, pk_bytes) == true
    end

    local ok_nacl, nacl = pcall(require, "tweetnacl")
    if ok_nacl and nacl and nacl.sign_open then
        local opened = nacl.sign_open(sig_bytes .. msg, pk_bytes)
        return opened ~= nil
    end

    return verify_ed25519_pure(sig_bytes, msg, pk_bytes)
end

return crypto
    end

    ----------------------------------------------------------------------------
    -- Module: epicauth.hwid (src/epicauth/hwid.lua)
    ----------------------------------------------------------------------------
    _modules["epicauth.hwid"] = function(require, _LOADED)
local hwid = {}

local function load_internal(name)
    local ok, mod = pcall(require, "epicauth." .. name)
    if ok then return mod end
    ok, mod = pcall(require, "src.epicauth." .. name)
    if ok then return mod end
    return require(name)
end

local crypto = load_internal("crypto")

function hwid.get(custom_override)
    if type(custom_override) == "function" then
        local ok, val = pcall(custom_override)
        if ok and val and tostring(val) ~= "" then
            return tostring(val)
        end
    elseif (type(custom_override) == "string" or type(custom_override) == "number")
        and #tostring(custom_override) > 0 then
        return tostring(custom_override)
    end

    local is_windows = (package and type(package.config) == "string" and package.config:sub(1, 1) == "\\")
        or (os and type(os.getenv) == "function" and (os.getenv("OS") or ""):find("Windows") ~= nil)

    if is_windows and io and type(io.popen) == "function" then
        local ok, p = pcall(io.popen, 'reg query "HKLM\\SOFTWARE\\Microsoft\\Cryptography" /v MachineGuid 2>nul')
        if ok and p then
            local out = p:read("*a")
            p:close()
            local guid = out and out:match("MachineGuid%s+REG_SZ%s+([%w%-]+)")
            if guid and #guid > 5 then
                return guid
            end
        end

        local username = (os and type(os.getenv) == "function" and os.getenv("USERNAME")) or ""
        if #username > 0 then
            local cmd = string.format('wmic useraccount where name="%s" get sid 2>nul', username)
            local ok_sid, p_sid = pcall(io.popen, cmd)
            if ok_sid and p_sid then
                local sid_out = p_sid:read("*a")
                p_sid:close()
                local sid = sid_out and sid_out:match("(S%-%d%-[%d%-]+)")
                if sid and #sid > 10 then
                    return sid
                end
            end
        end
    end

    if not is_windows and io and type(io.open) == "function" then
        local f = io.open("/etc/machine-id", "r") or io.open("/var/lib/dbus/machine-id", "r")
        if f then
            local mid = f:read("*a")
            f:close()
            mid = mid and mid:gsub("%s+", "")
            if mid and #mid > 10 then
                return mid
            end
        end

        if type(io.popen) == "function" then
            local cmd = "ioreg -rd1 -c IOPlatformExpertDevice 2>/dev/null | grep IOPlatformSerialNumber"
            local ok, p = pcall(io.popen, cmd)
            if ok and p then
                local out = p:read("*a")
                p:close()
                local serial = out and out:match('"IOPlatformSerialNumber"%s*=%s*"([^"]+)"')
                if serial and #serial > 0 then
                    return serial
                end
            end
        end
    end

    local getenv = (os and type(os.getenv) == "function" and os.getenv) or function() return nil end
    local ostime = (os and type(os.time) == "function" and os.time) or function() return 0 end
    local fallback = table.concat({
        getenv("COMPUTERNAME") or getenv("HOSTNAME") or "DEVICE",
        getenv("USERNAME") or getenv("USER") or "USER",
        getenv("PROCESSOR_ARCHITECTURE") or getenv("HOSTTYPE") or "ARCH",
        getenv("PROCESSOR_IDENTIFIER") or getenv("OS") or "GENERIC",
        tostring(ostime())
    }, "|")

    return crypto.sha256(fallback):sub(1, 32)
end

return hwid
    end

    ----------------------------------------------------------------------------
    -- Module: epicauth.http (src/epicauth/http.lua)
    ----------------------------------------------------------------------------
    _modules["epicauth.http"] = function(require, _LOADED)
local http = {}

function http.url_encode(str)
    if type(str) ~= "string" then
        str = tostring(str)
    end
    return (str:gsub("[^%w%-%._~]", function(c)
        return string.format("%%%02X", string.byte(c))
    end))
end

function http.build_query(params)
    local keys = {}
    for k, v in pairs(params) do
        if v ~= nil then
            table.insert(keys, tostring(k))
        end
    end
    table.sort(keys)

    local parts = {}
    for _, k in ipairs(keys) do
        local v = params[k]
        if v ~= nil then
            table.insert(parts, http.url_encode(k) .. "=" .. http.url_encode(tostring(v)))
        end
    end
    return table.concat(parts, "&")
end

function http.normalize_headers(raw_h)
    local h = {}
    if type(raw_h) == "table" then
        for k, v in pairs(raw_h) do
            local val = type(v) == "table" and v[1] or v
            if val ~= nil then
                h[tostring(k):lower()] = tostring(val)
            end
        end
    end
    return h
end

local function parse_curl_response(raw)
    if type(raw) ~= "string" or #raw == 0 then
        return nil
    end

    local rest = raw
    local header_part = ""
    local body_part = raw

    while true do
        local h, b = rest:match("^(.-)\r?\n\r?\n(.*)$")
        if not h then
            break
        end
        if h:match("^HTTP/%d") then
            header_part = h
            body_part = b
            local status = tonumber(h:match("^HTTP/%d+%.?%d*%s+(%d+)"))
            if status and status >= 100 and status < 200 and b:match("^HTTP/%d") then
                rest = b
            else
                break
            end
        else
            break
        end
    end

    local headers_map = {}
    for line in header_part:gmatch("[^\r\n]+") do
        local k, v = line:match("^([^:]+)%s*:%s*(.*)$")
        if k and v then
            headers_map[k:lower()] = v:gsub("%s+$", "")
        end
    end

    local status = tonumber(header_part:match("^HTTP/%d+%.?%d*%s+(%d+)")) or 200
    return { status = status, body = body_part or "", headers = headers_map }
end

function http.post(url, post_data_str, custom_handler)
    if type(custom_handler) == "function" then
        local headers = { ["Content-Type"] = "application/x-www-form-urlencoded" }
        local ok, res, opt2, opt3 = pcall(custom_handler, url, headers, post_data_str)
        if not ok or res == nil then
            local ok2, res2, opt2_2, opt3_2 = pcall(custom_handler, {
                url = url,
                method = "POST",
                headers = headers,
                body = post_data_str,
            })
            if ok2 and res2 ~= nil then
                ok, res, opt2, opt3 = ok2, res2, opt2_2, opt3_2
            end
        end

        if not ok then
            error("Custom http_handler failed: " .. tostring(res))
        end

        if type(res) == "string" then
            local status_code = tonumber(opt2) or (type(opt2) == "table" and tonumber(opt3)) or 200
            local raw_h = (type(opt2) == "table" and opt2) or (type(opt3) == "table" and opt3) or {}
            return {
                status = status_code,
                body = res,
                headers = http.normalize_headers(raw_h),
            }
        elseif type(res) == "table" then
            local status_code = tonumber(
                res.status or res.statusCode or res.StatusCode or res.code or res.status_code
            ) or 200
            local body_str = tostring(res.body or res.Body or res.content or res.text or "")
            local raw_h = res.headers or res.Headers or {}
            return {
                status = status_code,
                body = body_str,
                headers = http.normalize_headers(raw_h),
            }
        end
        return res
    end

    local game_obj = rawget(_G, "game")
    if type(game_obj) == "userdata" or type(game_obj) == "table" then
        local ok, http_svc = pcall(function()
            return game_obj:GetService("HttpService")
        end)
        if ok and http_svc and http_svc.RequestAsync then
            local resp = http_svc:RequestAsync({
                Url = url,
                Method = "POST",
                Headers = { ["Content-Type"] = "application/x-www-form-urlencoded" },
                Body = post_data_str,
            })
            return {
                status = resp.StatusCode or 200,
                body = resp.Body or "",
                headers = http.normalize_headers(resp.Headers),
            }
        end
    end

    local gg = rawget(_G, "gg")
    if type(gg) == "table" and type(gg.makeRequest) == "function" then
        local res = gg.makeRequest(url, { ["Content-Type"] = "application/x-www-form-urlencoded" }, post_data_str)
        if res then
            return {
                status = tonumber(res.code) or 200,
                body = res.content or "",
                headers = http.normalize_headers(res.headers),
            }
        end
    end

    local has_ssl, https = pcall(require, "ssl.https")
    local has_ltn12, ltn12 = pcall(require, "ltn12")
    if has_ssl and has_ltn12 and type(https.request) == "function" then
        local resp_body = {}
        local _, code, resp_headers = https.request({
            url = url,
            method = "POST",
            headers = {
                ["Content-Type"] = "application/x-www-form-urlencoded",
                ["Content-Length"] = tostring(#post_data_str),
            },
            source = ltn12.source.string(post_data_str),
            sink = ltn12.sink.table(resp_body),
        })
        return {
            status = tonumber(code) or 200,
            body = table.concat(resp_body),
            headers = http.normalize_headers(resp_headers),
        }
    end

    if io and type(io.popen) == "function" and type(io.open) == "function" then
        local is_windows = (package and type(package.config) == "string" and package.config:sub(1, 1) == "\\")
            or (os and type(os.getenv) == "function" and (os.getenv("OS") or ""):find("Windows") ~= nil)
        local tmp_dir = (os and type(os.getenv) == "function" and (os.getenv("TEMP") or os.getenv("TMP")))
            or (is_windows and "." or "/tmp")
        local ostime = (os and type(os.time) == "function" and os.time()) or 0
        local tmp_file = string.format("%s/epicauth_%d_%d.tmp", tmp_dir, ostime, math.random(1000, 9999))
        local f = io.open(tmp_file, "wb")
        if f then
            f:write(post_data_str)
            f:close()
        end

        local cmd = string.format('curl -s -i -X POST "%s" --data-binary "@%s"', url, tmp_file)
        if is_windows then
            cmd = string.format('curl.exe -s -i -X POST "%s" --data-binary "@%s"', url, tmp_file)
        end

        local handle = io.popen(cmd, "r")
        if handle then
            local raw = handle:read("*a")
            handle:close()
            pcall(os.remove, tmp_file)

            local parsed = parse_curl_response(raw)
            if parsed then
                return parsed
            end
        end
        pcall(os.remove, tmp_file)
    end

    error("No supported HTTP transport available. Provide options.http_handler or install LuaSec/curl.")
end

return http
    end

    ----------------------------------------------------------------------------
    -- Module: epicauth.client (src/epicauth/client.lua)
    ----------------------------------------------------------------------------
    _modules["epicauth.client"] = function(require, _LOADED)
local client = {}

local function load_internal(name)
    local ok, mod = pcall(require, "epicauth." .. name)
    if ok then return mod end
    ok, mod = pcall(require, "src.epicauth." .. name)
    if ok then return mod end
    return require(name)
end

local EpicAuthError = load_internal("errors")
local JSON = load_internal("json")
local crypto = load_internal("crypto")
local http = load_internal("http")
local hwid_mod = load_internal("hwid")

local SIGNATURE_EXEMPT = {
    file = true,
    log = true,
    ["2faenable"] = true,
    ["2fadisable"] = true,
}

local _state = setmetatable({}, { __mode = "k" })

local function trim(val)
    if val == nil then
        return ""
    end
    return tostring(val):gsub("^%s+", ""):gsub("%s+$", "")
end

local function flex_int(val)
    if val == nil or type(val) == "boolean" then
        return 0
    end
    if type(val) == "number" then
        if val ~= val or val == math.huge or val == -math.huge then
            return 0
        end
        return math.floor(val)
    end
    if type(val) == "string" then
        local text = trim(val)
        local lower = text:lower()
        if text == "" or lower == "n/a" or lower == "null" or lower == "none" then
            return 0
        end
        local num = tonumber(text)
        if num ~= nil and num == num and num ~= math.huge and num ~= -math.huge then
            return math.floor(num)
        end
    end
    return 0
end

local function flex_uint(val)
    local n = flex_int(val)
    return n >= 0 and n or 0
end

local function response_success(resp)
    if type(resp) ~= "table" then
        return false
    end
    if resp.success ~= nil then
        return resp.success == true
    end
    if resp.sucess ~= nil then
        return resp.sucess == true
    end
    return false
end

local function extract_session_id(resp)
    if type(resp) ~= "table" then
        return ""
    end
    return trim(resp.sessionid or resp.sessionId)
end

local function extract_app_info(resp)
    if type(resp) ~= "table" then
        return nil
    end
    local raw = resp.appinfo or resp.appInfo
    if type(raw) == "table" then
        return raw
    end
    return nil
end

local APP_DATA_ALIASES = {
    num_users = "numUsers",
    num_keys = "numKeys",
    online_users = "onlineUsers",
}

local APP_DATA_MT = {
    __index = function(tbl, key)
        local target = APP_DATA_ALIASES[key]
        if target then
            return rawget(tbl, target)
        end
        return nil
    end,
}

local function clone_app_data(data)
    if type(data) ~= "table" then
        return nil
    end
    return setmetatable({
        numUsers = data.numUsers,
        numKeys = data.numKeys,
        app_ver = data.app_ver,
        customer_panel = data.customer_panel,
        onlineUsers = data.onlineUsers,
    }, APP_DATA_MT)
end

local function clone_user_data(data)
    if type(data) ~= "table" then
        return nil
    end
    local subs_copy = {}
    if type(data.subscriptions) == "table" then
        for i, s in ipairs(data.subscriptions) do
            if type(s) == "table" then
                subs_copy[i] = {
                    subscription = s.subscription,
                    key = s.key,
                    expiry = s.expiry,
                    timeleft = s.timeleft,
                    level = s.level,
                }
            end
        end
    end
    return {
        username = data.username,
        ip = data.ip,
        hwid = data.hwid,
        expires = data.expires,
        createdate = data.createdate,
        lastlogin = data.lastlogin,
        subscription = data.subscription,
        subscriptions = subs_copy,
    }
end

local function get_state(self)
    local st = _state[self]
    if not st then
        error(EpicAuthError.invalid_config("Invalid EpicAuth instance"), 2)
    end
    return st
end

local EpicAuth = {}

local INSTANCE_MT = {
    __index = function(self, key)
        local method = EpicAuth[key]
        if method ~= nil then
            return method
        end
        local st = _state[self]
        if not st then
            return nil
        end
        if key == "name" then
            return st.name
        elseif key == "ownerid" then
            return st.ownerid
        elseif key == "version" then
            return st.version
        elseif key == "url" or key == "base_url" then
            return st.url
        elseif key == "initialized" then
            return st.initialized and st.session_id ~= nil
        elseif key == "user_data" then
            return clone_user_data(st.user_data)
        elseif key == "app_data" then
            return clone_app_data(st.app_data)
        end
        return nil
    end,
    __newindex = function(_, key, _)
        error(
            EpicAuthError.immutable_state(
                "Cannot assign to encapsulated EpicAuth property '" .. tostring(key) .. "'"
            ),
            2
        )
    end,
    __tostring = function(self)
        local st = _state[self]
        if not st then
            return "EpicAuth(<invalid>)"
        end
        local is_init = st.initialized and st.session_id ~= nil
        local is_auth = st.user_data ~= nil
        return string.format(
            "EpicAuth(name=%q, ownerid=%q, version=%q, url=%q, initialized=%s, authenticated=%s)",
            st.name,
            st.ownerid,
            st.version,
            st.url,
            tostring(is_init),
            tostring(is_auth)
        )
    end,
}

function EpicAuth.new(options)
    if type(options) ~= "table" then
        error(EpicAuthError.invalid_config("Options table is required"), 2)
    end

    local name = trim(options.name)
    local ownerid = trim(options.ownerid)
    local version = trim(options.version)

    if name == "" or ownerid == "" or version == "" then
        error(EpicAuthError.invalid_config("name, ownerid, and version are required"), 2)
    end

    local url = trim(options.url or options.base_url)
    if url == "" then
        url = crypto.DEFAULT_BASE_URL
    end
    if not url:match("^https?://.+") then
        error(EpicAuthError.invalid_config("Invalid url: must start with http:// or https://"), 2)
    end

    local public_key = trim(options.public_key)
    if public_key == "" then
        public_key = crypto.DEFAULT_PUBLIC_KEY
    end

    local hash_to_check = trim(options.hash_to_check)
    if hash_to_check == "" then
        hash_to_check = nil
    end

    local token_path = trim(options.path or options.token_path)
    if token_path == "" then
        token_path = nil
    end

    local exit_on_error = false
    if options.exitOnError ~= nil then
        exit_on_error = options.exitOnError == true
    elseif options.exit_on_error ~= nil then
        exit_on_error = options.exit_on_error == true
    end

    local logging_enabled = (options.loggingEnabled == true) or (options.logging_enabled == true)
    local clock_fn = options.clock or options.now or function()
        return (os and type(os.time) == "function" and os.time()) or 0
    end

    local instance = setmetatable({}, INSTANCE_MT)
    _state[instance] = {
        name = name,
        ownerid = ownerid,
        version = version,
        hash_to_check = hash_to_check,
        url = url,
        path = token_path,
        public_key = public_key,
        exit_on_error = exit_on_error,
        logging_enabled = logging_enabled,
        custom_hwid = options.hwid or options.custom_hwid or options.hwid_handler,
        http_handler = options.http_handler or options.transport,
        clock = clock_fn,
        session_id = nil,
        initialized = false,
        user_data = nil,
        app_data = nil,
    }

    return instance
end

function EpicAuth:is_initialized()
    local st = get_state(self)
    return st.initialized and st.session_id ~= nil
end

function EpicAuth:is_authenticated()
    local st = get_state(self)
    return st.user_data ~= nil
end

function EpicAuth:get_user_data()
    local st = get_state(self)
    return clone_user_data(st.user_data)
end

function EpicAuth:get_app_data()
    local st = get_state(self)
    return clone_app_data(st.app_data)
end

function EpicAuth:debug_info()
    local st = get_state(self)
    return {
        name = st.name,
        ownerid = st.ownerid,
        version = st.version,
        url = st.url,
        initialized = st.initialized and st.session_id ~= nil,
        authenticated = st.user_data ~= nil,
        session_id = "[REDACTED]",
    }
end

function EpicAuth:check_init()
    if not self:is_initialized() then
        return self:_fail(EpicAuthError.not_initialized())
    end
    return true
end

function EpicAuth:get_hwid()
    local st = get_state(self)
    return hwid_mod.get(st.custom_hwid)
end

function EpicAuth:getUsername()
    if os and type(os.getenv) == "function" then
        return os.getenv("USERNAME") or os.getenv("USER") or "unknown"
    end
    return "unknown"
end

function EpicAuth:_fail(err_or_message, ms)
    local st = get_state(self)
    local err_obj
    if EpicAuthError.is(err_or_message) then
        err_obj = err_or_message
    else
        err_obj = EpicAuthError.api_error(tostring(err_or_message or "Unknown error"))
    end

    if st.exit_on_error then
        if io and io.stderr and type(io.stderr.write) == "function" then
            io.stderr:write(string.format("[EpicAuth] %s\n", tostring(err_obj)))
        else
            print(string.format("[EpicAuth] %s", tostring(err_obj)))
        end
        if ms and ms > 0 and os and type(os.execute) == "function" then
            local sec = math.ceil(ms / 1000)
            local is_windows = (package and type(package.config) == "string" and package.config:sub(1, 1) == "\\")
                or (os and type(os.getenv) == "function" and (os.getenv("OS") or ""):find("Windows") ~= nil)
            if is_windows then
                os.execute(
                    "timeout /t " .. sec .. " >nul 2>nul || ping -n " .. (sec + 1) .. " 127.0.0.1 >nul 2>nul"
                )
            else
                os.execute("sleep " .. sec .. " 2>/dev/null")
            end
        end
        if os and type(os.exit) == "function" then
            os.exit(1)
        end
    end
    error(err_obj, 2)
end

function EpicAuth:fail(message, ms)
    return self:_fail(message, ms)
end

function EpicAuth:redactField(content, field)
    local s = tostring(content or "")
    s = s:gsub('"' .. field .. '"%s*:%s*"[^"]*"', '"' .. field .. '": "[REDACTED]"')
    s = s:gsub("(" .. field .. "=)[^&%s]+", "%1[REDACTED]")
    return s
end

function EpicAuth:logEvent(message)
    local st = get_state(self)
    if not st.logging_enabled then
        return
    end

    local sanitized = tostring(message or "")
    local sensitive = {
        "sessionid",
        "sessionId",
        "session_id",
        "token",
        "thash",
        "ownerid",
        "app",
        "version",
        "fileid",
        "webhooks",
        "nonce",
        "pass",
        "password",
        "key",
    }
    for _, f in ipairs(sensitive) do
        sanitized = self:redactField(sanitized, f)
    end

    print(sanitized)

    local exe_path = (arg and arg[0]) or "epicauth_app"
    local exe_name = exe_path:match("[^/\\]+$") or "epicauth_app"
    local home = (os and type(os.getenv) == "function" and (os.getenv("USERPROFILE") or os.getenv("HOME"))) or "."
    local log_dir = home .. "/.epicauth/logs/" .. exe_name

    pcall(function()
        local is_windows = (package and type(package.config) == "string" and package.config:sub(1, 1) == "\\")
            or (os and type(os.getenv) == "function" and (os.getenv("OS") or ""):find("Windows") ~= nil)
        if os and type(os.execute) == "function" then
            if is_windows then
                os.execute('mkdir "' .. log_dir:gsub("/", "\\") .. '" 2>nul')
            else
                os.execute('mkdir -p "' .. log_dir .. '" 2>/dev/null')
            end
        end

        local date_str = (os and type(os.date) == "function" and os.date("%b_%d_%Y")) or "logs"
        local log_file = log_dir .. "/" .. date_str .. "_logs.txt"

        if io and type(io.open) == "function" then
            local f = io.open(log_file, "a")
            if f then
                local iso_time = (os and type(os.date) == "function" and os.date("!%Y-%m-%dT%H:%M:%SZ")) or ""
                f:write(string.format("[%s] [%s] %s\n", iso_time, exe_name, sanitized))
                f:close()
            end
        end
    end)
end

function EpicAuth:_load_app_data(data)
    local st = get_state(self)
    if type(data) ~= "table" then
        return nil
    end
    st.app_data = {
        numUsers = flex_uint(data.numUsers or data.num_users),
        numKeys = flex_uint(data.numKeys or data.num_keys),
        app_ver = tostring(data.version or data.app_ver or ""),
        customer_panel = tostring(data.customerPanelLink or data.customer_panel or ""),
        onlineUsers = flex_uint(data.numOnlineUsers or data.online_users),
    }
    return clone_app_data(st.app_data)
end

function EpicAuth:_load_user_data(data)
    local st = get_state(self)
    if type(data) ~= "table" or type(data.subscriptions) ~= "table" or #data.subscriptions == 0 then
        return self:_fail(EpicAuthError.missing_subscriptions())
    end

    local subs = {}
    for _, s in ipairs(data.subscriptions) do
        if type(s) == "table" then
            subs[#subs + 1] = {
                subscription = tostring(s.subscription or ""),
                key = tostring(s.key or ""),
                expiry = tostring(s.expiry or ""),
                timeleft = flex_int(s.timeleft),
                level = tostring(s.level or ""),
            }
        end
    end

    if #subs == 0 then
        return self:_fail(EpicAuthError.missing_subscriptions())
    end

    local primary = subs[1]
    local raw_hwid = data.hwid
    local hwid_val = (raw_hwid == nil) and "N/A" or tostring(raw_hwid)

    st.user_data = {
        username = tostring(data.username or ""),
        ip = tostring(data.ip or ""),
        hwid = hwid_val,
        expires = flex_int(primary.expiry),
        createdate = flex_int(data.createdate),
        lastlogin = flex_int(data.lastlogin),
        subscription = primary.subscription,
        subscriptions = subs,
    }
    return clone_user_data(st.user_data)
end

function EpicAuth:_request(body)
    local st = get_state(self)
    local post_str = http.build_query(body)
    local ok_http, resp = pcall(http.post, st.url, post_str, st.http_handler)
    if not ok_http or type(resp) ~= "table" then
        return self:_fail(EpicAuthError.network_error("HTTP request failed: " .. tostring(resp), resp))
    end

    local raw_body = tostring(resp.body or "")
    if raw_body == "EpicAuth_Invalid" then
        return self:_fail(EpicAuthError.invalid_application())
    end

    local status = tonumber(resp.status) or 0
    if status < 200 or status >= 300 then
        return self:_fail(EpicAuthError.api_error("HTTP " .. tostring(status), status))
    end

    local data, decode_err = JSON.decode(raw_body)
    if type(data) ~= "table" then
        local reason = decode_err and (": " .. tostring(decode_err)) or ""
        return self:_fail(EpicAuthError.json_decode_error("Failed to decode response JSON" .. reason))
    end

    local req_type = tostring(body.type or "")
    if not SIGNATURE_EXEMPT[req_type] then
        local headers = http.normalize_headers(resp.headers)
        local signature = trim(headers["x-signature-ed25519"])
        local timestamp = trim(headers["x-signature-timestamp"])

        if signature == "" or timestamp == "" then
            return self:_fail(EpicAuthError.missing_signature_headers())
        end

        local server_time = tonumber(timestamp)
        if not server_time or math.floor(server_time) ~= server_time then
            return self:_fail(EpicAuthError.signature_failed("Invalid signature timestamp header"))
        end

        local current_time = tonumber(st.clock()) or 0
        local time_diff = math.abs(server_time - current_time)
        if time_diff > crypto.MAX_CLOCK_DRIFT_SECONDS then
            return self:_fail(EpicAuthError.clock_desync(math.floor(time_diff)))
        end

        local message = timestamp .. raw_body
        local valid, sig_err = crypto.verify_signature(signature, message, st.public_key)
        if valid ~= true then
            local msg = "Signature verification failed. Response may have been tampered with."
            if sig_err then
                msg = msg .. " (" .. tostring(sig_err) .. ")"
            end
            return self:_fail(EpicAuthError.signature_failed(msg), 3000)
        end
    end

    if st.logging_enabled then
        self:logEvent(JSON.encode(data))
    end

    return data
end

function EpicAuth:_session_request(request_type, extra)
    local st = get_state(self)
    if not st.initialized or not st.session_id then
        return self:_fail(EpicAuthError.not_initialized())
    end

    local body = {
        type = request_type,
        name = st.name,
        ownerid = st.ownerid,
        sessionid = st.session_id,
    }
    if type(extra) == "table" then
        for k, v in pairs(extra) do
            if v ~= nil then
                body[k] = v
            end
        end
    end
    return self:_request(body)
end

-- ---------------------------------------------------------------------------
-- Session Lifecycle & Authentication
-- ---------------------------------------------------------------------------

function EpicAuth:init()
    local st = get_state(self)
    if st.initialized and st.session_id then
        return self:_fail(EpicAuthError.already_initialized(), 0)
    end

    local token = nil
    local thash = nil
    if st.path then
        if not io or type(io.open) ~= "function" then
            return self:_fail(EpicAuthError.invalid_config("io.open is unavailable to read token path"), 0)
        end
        local f = io.open(st.path, "r")
        if not f then
            return self:_fail(
                EpicAuthError.invalid_config(string.format("Failed to read file at path %s", st.path)),
                0
            )
        end
        token = trim(f:read("*a") or "")
        f:close()
        thash = crypto.sha256(token)
    end

    local body = {
        type = "init",
        ownerid = st.ownerid,
        version = st.version,
        name = st.name,
        hash = st.hash_to_check,
        token = token,
        thash = thash,
    }

    local response = self:_request(body)

    if response.message == "invalidver" then
        return self:_fail(EpicAuthError.outdated_version(response.download))
    end

    if not response_success(response) then
        return self:_fail(EpicAuthError.api_error(response.message or "init failed"))
    end

    local sid = extract_session_id(response)
    if sid == "" then
        return self:_fail(EpicAuthError.api_error("Server response missing sessionid"))
    end

    st.session_id = sid
    st.initialized = true

    local raw_app = extract_app_info(response)
    if raw_app then
        self:_load_app_data(raw_app)
    end

    return true, response
end

function EpicAuth:login(options, password, code, hwid)
    local username
    if type(options) == "table" then
        username = options.username
        password = options.password or options.pass
        code = options.code
        hwid = options.hwid
    else
        username = options
    end

    local resolved_hwid = (hwid ~= nil and tostring(hwid) ~= "") and tostring(hwid) or self:get_hwid()
    local extra = {
        username = username,
        pass = password,
        hwid = resolved_hwid,
        code = (code ~= nil and tostring(code) ~= "") and tostring(code) or nil,
    }

    local response = self:_session_request("login", extra)
    if response_success(response) then
        self:logEvent(response.message)
        self:_load_user_data(response.info)
        return true, response
    end
    self:logEvent(response.message)
    return self:_fail(EpicAuthError.api_error(response.message or "login failed"))
end

function EpicAuth:license(options, code, hwid)
    local key
    if type(options) == "table" then
        key = options.license or options.key
        code = options.code
        hwid = options.hwid
    else
        key = options
    end

    local resolved_hwid = (hwid ~= nil and tostring(hwid) ~= "") and tostring(hwid) or self:get_hwid()
    local extra = {
        key = key,
        hwid = resolved_hwid,
        code = (code ~= nil and tostring(code) ~= "") and tostring(code) or nil,
    }

    local response = self:_session_request("license", extra)
    if response_success(response) then
        self:logEvent(response.message)
        self:_load_user_data(response.info)
        return true, response
    end
    self:logEvent(response.message)
    return self:_fail(EpicAuthError.api_error(response.message or "license verification failed"))
end

function EpicAuth:register(options, password, key, hwid)
    local username
    if type(options) == "table" then
        username = options.username
        password = options.password or options.pass
        key = options.license or options.key
        hwid = options.hwid
    else
        username = options
    end

    local resolved_hwid = (hwid ~= nil and tostring(hwid) ~= "") and tostring(hwid) or self:get_hwid()
    local extra = {
        username = username,
        pass = password,
        key = key,
        hwid = resolved_hwid,
    }

    local response = self:_session_request("register", extra)
    if response_success(response) then
        self:logEvent(response.message)
        self:_load_user_data(response.info)
        return true, response
    end
    self:logEvent(response.message)
    return self:_fail(EpicAuthError.api_error(response.message or "registration failed"))
end

function EpicAuth:upgrade(options, key)
    local username
    if type(options) == "table" then
        username = options.username
        key = options.license or options.key
    else
        username = options
    end

    local response = self:_session_request("upgrade", {
        username = username,
        key = key,
    })
    if response_success(response) then
        self:logEvent(response.message)
        return true, response
    end
    self:logEvent(response.message)
    return self:_fail(EpicAuthError.api_error(response.message or "upgrade failed"))
end

function EpicAuth:check()
    local response = self:_session_request("check")
    if response_success(response) then
        return true
    end
    return self:_fail(EpicAuthError.api_error(response.message or "check failed"))
end

function EpicAuth:check_blacklist(options)
    local hwid
    if type(options) == "table" then
        hwid = options.hwid
    else
        hwid = options
    end
    local resolved_hwid = (hwid ~= nil and tostring(hwid) ~= "") and tostring(hwid) or self:get_hwid()

    local response = self:_session_request("checkblacklist", {
        hwid = resolved_hwid,
    })
    -- EpicAuth backend semantics:
    --   Blacklisted: success = true,  message = "Client is blacklisted"
    --   Clean:       success = false, message = "Client is not blacklisted"
    if response_success(response) then
        return self:_fail(EpicAuthError.blacklisted(response.message or "Client is blacklisted"))
    end
    return false
end

-- ---------------------------------------------------------------------------
-- Variables, Files, Webhooks, Logs, Stats, Chat, Account, 2FA
-- ---------------------------------------------------------------------------

function EpicAuth:var(options)
    local name = type(options) == "table" and (options.name or options.varid) or options
    local response = self:_session_request("var", {
        varid = name,
    })
    if response_success(response) then
        self:logEvent(response.message)
        return tostring(response.message or "")
    end
    return self:_fail(EpicAuthError.api_error(response.message or "var error"))
end

function EpicAuth:get_var(options)
    local name = type(options) == "table" and (options.name or options.var) or options
    local response = self:_session_request("getvar", {
        var = name,
    })
    if response_success(response) then
        self:logEvent(response.message)
        if response.response ~= nil and tostring(response.response) ~= "" then
            return tostring(response.response)
        end
        return tostring(response.message or "")
    end
    return self:_fail(EpicAuthError.api_error(response.message or "getvar error"))
end

function EpicAuth:set_var(options, value)
    local name
    if type(options) == "table" then
        name = options.name or options.varid
        value = options.value or options.data
    else
        name = options
    end

    local response = self:_session_request("setvar", {
        varid = name,
        data = value,
    })
    if response_success(response) then
        return true
    end
    return self:_fail(EpicAuthError.api_error(response.message or "setvar error"))
end

function EpicAuth:ban()
    local response = self:_session_request("ban")
    if response_success(response) then
        return true
    end
    return self:_fail(EpicAuthError.api_error(response.message or "ban error"))
end

function EpicAuth:file(options)
    local id = type(options) == "table" and (options.id or options.fileid) or options
    local response = self:_session_request("file", {
        fileid = id,
    })
    if response_success(response) then
        return tostring(response.contents or "")
    end
    return self:_fail(EpicAuthError.api_error(response.message or "file error"))
end

function EpicAuth:webhook(options, param, body_payload, conttype)
    local webid
    if type(options) == "table" then
        webid = options.id or options.webid
        param = options.param or options.params
        body_payload = options.body
        conttype = options.conttype or options.content_type
    else
        webid = options
    end

    local response = self:_session_request("webhook", {
        webid = webid,
        params = param or "",
        body = body_payload,
        conttype = conttype,
    })
    if response_success(response) then
        if response.response ~= nil and tostring(response.response) ~= "" then
            return tostring(response.response)
        end
        return tostring(response.message or "")
    end
    return self:_fail(EpicAuthError.api_error(response.message or "webhook error"))
end

function EpicAuth:log(options)
    local message = type(options) == "table" and options.message or options
    local response = self:_session_request("log", {
        message = message,
        pcuser = self:getUsername(),
    })
    return true, response
end

function EpicAuth:fetch_online()
    local response = self:_session_request("fetchOnline")
    if not response_success(response) then
        return nil
    end

    local users = response.users
    if type(users) == "number" then
        return users >= 0 and math.floor(users) or nil
    elseif type(users) == "string" then
        local text = trim(users)
        if text:match("^%d+$") then
            return tonumber(text)
        end
        return nil
    elseif type(users) == "table" then
        return #users
    end
    return nil
end

function EpicAuth:fetch_stats()
    local response = self:_session_request("fetchStats")
    local raw_app = extract_app_info(response)
    if response_success(response) and raw_app then
        return self:_load_app_data(raw_app)
    end
    return self:_fail(EpicAuthError.api_error(response.message or "fetchStats failed"))
end

function EpicAuth:chat_get(options)
    local channel = type(options) == "table" and options.channel or options
    local response = self:_session_request("chatget", {
        channel = channel,
    })
    if not response_success(response) then
        return self:_fail(EpicAuthError.api_error(response.message or "chatget failed"))
    end

    local result = {}
    if type(response.messages) == "table" then
        for _, m in ipairs(response.messages) do
            if type(m) == "table" then
                result[#result + 1] = {
                    author = tostring(m.author or ""),
                    message = tostring(m.message or ""),
                    timestamp = flex_int(m.timestamp),
                }
            end
        end
    end
    return result
end

function EpicAuth:chat_send(options, channel)
    local message
    if type(options) == "table" then
        message = options.message
        channel = options.channel
    else
        message = options
    end

    local response = self:_session_request("chatsend", {
        channel = channel,
        message = message,
    })
    if response_success(response) then
        return true
    end
    return false
end

function EpicAuth:change_username(options)
    local st = get_state(self)
    local username = type(options) == "table" and (options.username or options.new_username) or options
    local new_name = tostring(username or "")

    local response = self:_session_request("changeUsername", {
        newUsername = new_name,
    })
    if response_success(response) then
        if st.user_data then
            st.user_data.username = new_name
        end
        return true
    end
    return false
end

function EpicAuth:logout()
    local st = get_state(self)
    self:check_init()

    local ok, response = pcall(self._session_request, self, "logout")

    st.session_id = nil
    st.initialized = false
    st.user_data = nil

    if not ok then
        return self:_fail(response)
    end

    if response_success(response) then
        return true
    end
    return self:_fail(EpicAuthError.api_error(response.message or "logout failed"))
end

function EpicAuth:enable_2fa(options)
    local code
    if type(options) == "table" then
        code = options.code
    else
        code = options
    end

    local extra = {}
    if code ~= nil and tostring(code) ~= "" then
        extra.code = tostring(code)
    end

    local response = self:_session_request("2faenable", extra)
    if not response_success(response) then
        self:logEvent(response.message)
        return self:_fail(EpicAuthError.api_error(response.message or "2faenable failed"))
    end

    local raw_tf = response["2fa"] or response.twoFactor
    if type(raw_tf) == "table" then
        return {
            secret_code = tostring(raw_tf.secret_code or ""),
            qr_code = tostring(raw_tf.QRCode or raw_tf.qr_code or ""),
        }, response
    end
    return nil, response
end

function EpicAuth:disable_2fa(options)
    local code
    if type(options) == "table" then
        code = options.code
    else
        code = options
    end

    local cleaned = trim(code)
    if cleaned == "" then
        return self:_fail(EpicAuthError.invalid_config("2FA verification code is required"))
    end

    local response = self:_session_request("2fadisable", {
        code = cleaned,
    })
    if response_success(response) then
        self:logEvent(response.message)
        return true, response
    end
    return self:_fail(EpicAuthError.api_error(response.message or "2fadisable failed"))
end

-- ---------------------------------------------------------------------------
-- Legacy camelCase aliases (v1.0.x compatibility)
-- ---------------------------------------------------------------------------

EpicAuth.checkinit = EpicAuth.check_init
EpicAuth.checkblacklist = EpicAuth.check_blacklist
EpicAuth.getvar = EpicAuth.get_var
EpicAuth.setvar = EpicAuth.set_var
EpicAuth.fetchOnline = EpicAuth.fetch_online
EpicAuth.fetchStats = EpicAuth.fetch_stats
EpicAuth.chatGet = EpicAuth.chat_get
EpicAuth.chatSend = EpicAuth.chat_send
EpicAuth.changeUsername = EpicAuth.change_username
EpicAuth.enable2fa = EpicAuth.enable_2fa
EpicAuth.disable2fa = EpicAuth.disable_2fa
EpicAuth.getHWID = EpicAuth.get_hwid

client.EpicAuth = EpicAuth
client.flex_int = flex_int
client.flex_uint = flex_uint
return client
    end

    ----------------------------------------------------------------------------
    -- Module: epicauth.init (src/epicauth/init.lua)
    ----------------------------------------------------------------------------
    _modules["epicauth.init"] = function(require, _LOADED)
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
    end

    -- Export the root EpicAuth SDK module
    return _custom_require("epicauth.init")
end)(...)
