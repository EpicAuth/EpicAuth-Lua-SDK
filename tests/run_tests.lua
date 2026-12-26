#!/usr/bin/env lua
-- ==============================================================================
-- EpicAuth Lua SDK - Unit & Integration Test Suite
-- Compatible with Lua 5.1, 5.2, 5.3, 5.4, and LuaJIT (zero external deps).
--
-- Usage:
--   lua tests/run_tests.lua
-- ==============================================================================

package.path = "./?.lua;./src/?.lua;./src/?/init.lua;" .. package.path

local EpicAuth = require("epicauth")
local EpicAuthError = EpicAuth.EpicAuthError
local Errors = EpicAuth.Errors
local crypto = require("epicauth.crypto")

local passed = 0
local failed = 0

local function assert_eq(actual, expected, msg)
    if actual ~= expected then
        error(
            string.format(
                "%s: expected %s (%s), got %s (%s)",
                msg or "assertion failed",
                tostring(expected),
                type(expected),
                tostring(actual),
                type(actual)
            ),
            2
        )
    end
end

local function assert_true(cond, msg)
    if not cond then
        error(msg or "expected condition to be true", 2)
    end
end

local function assert_error_code(fn, expected_code, msg)
    local ok, err = pcall(fn)
    if ok then
        error(string.format("%s: expected error [%s], but succeeded", msg or "assertion failed", expected_code), 2)
    end
    if not EpicAuthError.is(err, expected_code) then
        error(
            string.format(
                "%s: expected EpicAuthError[%s], got %s",
                msg or "assertion failed",
                expected_code,
                tostring(err)
            ),
            2
        )
    end
    return err
end

local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then
        passed = passed + 1
        print("  [PASS] " .. name)
    else
        failed = failed + 1
        print("  [FAIL] " .. name .. "\n         " .. tostring(err))
    end
end

-- ---------------------------------------------------------------------------
-- Pure-Lua Ed25519 Test Signer (for generating real signatures in mock server)
-- ---------------------------------------------------------------------------

local TestEd25519 = (function()
    local floor = math.floor

    local function gf(init)
        local r = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 }
        if init then
            for i = 1, #init do r[i] = init[i] end
        end
        return r
    end

    local GF0 = gf()
    local GF1 = gf({ 1 })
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
    local ED_L = {
        0xed, 0xd3, 0xf5, 0x5c, 0x1a, 0x63, 0x12, 0x58,
        0xd6, 0x9c, 0xf7, 0xa2, 0xde, 0xf9, 0xde, 0x14,
        0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
        0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x10,
    }

    local function car(o)
        for i = 1, 16 do
            local c = floor(o[i] / 65536)
            o[i] = o[i] - c * 65536
            if i < 16 then o[i + 1] = o[i + 1] + c else o[1] = o[1] + 38 * c end
        end
    end
    local function add(o, a, b) for i = 1, 16 do o[i] = a[i] + b[i] end end
    local function sub(o, a, b) for i = 1, 16 do o[i] = a[i] - b[i] end end
    local function mul(o, a, b)
        local t = {}
        for i = 1, 31 do t[i] = 0 end
        for i = 1, 16 do
            for j = 1, 16 do t[i + j - 1] = t[i + j - 1] + a[i] * b[j] end
        end
        for i = 1, 15 do t[i] = t[i] + 38 * t[i + 16] end
        for i = 1, 16 do o[i] = t[i] end
        car(o); car(o)
    end
    local function set(o, a) for i = 1, 16 do o[i] = a[i] end end
    local function inv(o, i)
        local c = gf(i)
        for a = 253, 0, -1 do
            mul(c, c, c)
            if a ~= 2 and a ~= 4 then mul(c, c, i) end
        end
        set(o, c)
    end
    local function pack(n)
        local t = gf(n)
        car(t); car(t); car(t)
        local m = gf()
        for _ = 1, 2 do
            m[1] = t[1] - 0xffed
            for i = 2, 15 do
                local carry = 0
                if m[i - 1] < 0 then carry = 1; m[i - 1] = m[i - 1] + 65536 end
                m[i] = t[i] - 0xffff - carry
            end
            local carry = 0
            if m[15] < 0 then carry = 1; m[15] = m[15] + 65536 end
            m[16] = t[16] - 0x7fff - carry
            if m[16] >= 0 then set(t, m) end
        end
        local out = {}
        for i = 1, 16 do
            out[2 * i - 1] = t[i] % 256
            out[2 * i] = floor(t[i] / 256) % 256
        end
        return out
    end
    local function pt_add(p, q)
        local a, b, c, d, t, e, f, g, h = gf(), gf(), gf(), gf(), gf(), gf(), gf(), gf(), gf()
        sub(a, p[2], p[1]); sub(t, q[2], q[1]); mul(a, a, t)
        add(b, p[1], p[2]); add(t, q[1], q[2]); mul(b, b, t)
        mul(c, p[4], q[4]); mul(c, c, ED_D2)
        mul(d, p[3], q[3]); add(d, d, d)
        sub(e, b, a); sub(f, d, c); add(g, d, c); add(h, b, a)
        mul(p[1], e, f); mul(p[2], h, g); mul(p[3], g, f); mul(p[4], e, h)
    end
    local function scalarbase(s_bytes)
        local p = { gf(GF0), gf(GF1), gf(GF1), gf(GF0) }
        local q = { gf(ED_X), gf(ED_Y), gf(GF1), gf() }
        mul(q[4], ED_X, ED_Y)
        for i = 1, 32 do
            local byte = s_bytes[i]
            for bit_idx = 0, 7 do
                if floor(byte / (2 ^ bit_idx)) % 2 == 1 then pt_add(p, q) end
                pt_add(q, q)
            end
        end
        local tx, ty, zi = gf(), gf(), gf()
        inv(zi, p[3]); mul(tx, p[1], zi); mul(ty, p[2], zi)
        local r = pack(ty)
        local px = pack(tx)
        if px[1] % 2 == 1 then r[32] = r[32] + 128 end
        local chars = {}
        for i = 1, 32 do chars[i] = string.char(r[i]) end
        return table.concat(chars)
    end
    local function modL(x)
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
        for j = 1, 32 do x[j] = x[j] - carry * ED_L[j] end
        local r = {}
        for j = 1, 31 do
            x[j + 1] = x[j + 1] + floor(x[j] / 256)
            r[j] = x[j] % 256
        end
        r[32] = x[32] % 256
        return r
    end

    local function keypair(seed_hex)
        local seed = assert(crypto.hex_to_bytes(seed_hex))
        local h = crypto.sha512_bytes(seed)
        local a = {}
        for i = 1, 32 do a[i] = string.byte(h, i) end
        a[1] = a[1] - (a[1] % 8)
        a[32] = (a[32] % 64) + 64
        local pk = scalarbase(a)
        local prefix = h:sub(33, 64)
        return {
            a = a,
            prefix = prefix,
            pk = pk,
            pk_hex = crypto.bytes_to_hex(pk),
        }
    end

    local function sign(kp, msg)
        local r_hash = crypto.sha512_bytes(kp.prefix .. msg)
        local r_arr = {}
        for i = 1, 64 do r_arr[i] = string.byte(r_hash, i) end
        local r = modL(r_arr)
        local R = scalarbase(r)

        local k_hash = crypto.sha512_bytes(R .. kp.pk .. msg)
        local k_arr = {}
        for i = 1, 64 do k_arr[i] = string.byte(k_hash, i) end
        local k = modL(k_arr)

        local s = {}
        for i = 1, 64 do s[i] = 0 end
        for i = 1, 32 do s[i] = r[i] end
        for i = 1, 32 do
            for j = 1, 32 do
                s[i + j - 1] = s[i + j - 1] + k[i] * kp.a[j]
            end
        end
        local s_red = modL(s)
        local s_chars = {}
        for i = 1, 32 do s_chars[i] = string.char(s_red[i]) end
        return crypto.bytes_to_hex(R .. table.concat(s_chars))
    end

    return { keypair = keypair, sign = sign }
end)()

local TEST_KP = TestEd25519.keypair("9d61b19deffd5a60ba844af492ec2cc44449c5697b326919703bac031cae7f60")
local FIXED_TIME = 1770000000

local function parse_form(body)
    local params = {}
    for pair in (body or ""):gmatch("[^&]+") do
        local k, v = pair:match("^([^=]+)=(.*)$")
        if k then
            local dk = k:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end)
            local dv = v:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end)
            params[dk] = dv
        end
    end
    return params
end

local function make_signed_response(body_str, ts, opts)
    opts = opts or {}
    local timestamp = tostring(ts or FIXED_TIME)
    local sig = opts.signature or TestEd25519.sign(TEST_KP, timestamp .. body_str)
    local headers = opts.headers or {
        ["X-Signature-Ed25519"] = sig,
        ["X-Signature-Timestamp"] = timestamp,
    }
    return {
        status = opts.status or 200,
        body = body_str,
        headers = headers,
    }
end

local function make_client(handler, extra_opts)
    local opts = {
        name = "TestApp",
        ownerid = "OWNER12345",
        version = "1.0",
        public_key = TEST_KP.pk_hex,
        clock = function() return FIXED_TIME end,
        http_handler = handler,
        hwid = "TEST-HWID-001",
    }
    if extra_opts then
        for k, v in pairs(extra_opts) do
            opts[k] = v
        end
    end
    return EpicAuth.new(opts)
end

print("Running EpicAuth Lua SDK Test Suite on " .. tostring(_VERSION) .. "...")

-- ---------------------------------------------------------------------------
-- 1. Crypto & RFC 8032 Ed25519 Tests
-- ---------------------------------------------------------------------------

test("SHA-256 standard vectors", function()
    assert_eq(
        crypto.sha256(""),
        "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
        "sha256 empty"
    )
    assert_eq(
        crypto.sha256("hello"),
        "2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824",
        "sha256 hello"
    )
end)

test("SHA-512 standard vectors", function()
    assert_eq(
        crypto.bytes_to_hex(crypto.sha512_bytes("")),
        "cf83e1357eefb8bdf1542850d66d8007d620e4050b5715dc83f4a921d36ce9ce"
            .. "47d0d13c5d85f2b0ff8318d2877eec2f63b931bd47417a81a538327af927da3e",
        "sha512 empty"
    )
    assert_eq(
        crypto.bytes_to_hex(crypto.sha512_bytes("abc")),
        "ddaf35a193617abacc417349ae20413112e6fa4e89a97ea20a9eeee64b55d39a"
            .. "2192992a274fc1a836ba3c23a3feebbd454d4423643ce80e2a9ac94fa54ca49f",
        "sha512 abc"
    )
end)

test("RFC 8032 Ed25519 Test Vectors 1, 2, 3 and tamper rejection", function()
    -- Vector 1: empty message
    local pk1 = "d75a980182b10ab7d54bfed3c964073a0ee172f3daa62325af021a68f707511a"
    local sig1 = "e5564300c360ac729086e2cc806e828a84877f1eb8e5d974d873e06522490155"
        .. "5fb8821590a33bacc61e39701cf9b46bd25bf5f0595bbe24655141438e7a100b"
    assert_eq(crypto.verify_signature(sig1, "", pk1), true, "RFC 8032 vector 1")
    assert_eq(crypto.verify_signature(sig1, "tampered", pk1), false, "RFC 8032 vector 1 tampered")

    -- Vector 2: 1-byte message 0x72
    local pk2 = "3d4017c3e843895a92b70aa74d1b7ebc9c982ccf2ec4968cc0cd55f12af4660c"
    local sig2 = "92a009a9f0d4cab8720e820b5f642540a2b27b5416503f8fb3762223ebdb69da"
        .. "085ac1e43e15996e458f3613d0f11d8c387b2eaeb4302aeeb00d291612bb0c00"
    assert_eq(crypto.verify_signature(sig2, string.char(0x72), pk2), true, "RFC 8032 vector 2")

    -- Vector 3: 2-byte message 0xaf 0x82
    local pk3 = "fc51cd8e6218a1a38da47ed00230f0580816ed13ba3303ac5deb911548908025"
    local sig3 = "6291d657deec24024827e69c3abe01a30ce548a284743a445e3680d7db5ac3ac"
        .. "18ff9b538d16f290ae67f760984dc6594a7c15e9716ed28dc027beceea1ec40a"
    assert_eq(crypto.verify_signature(sig3, string.char(0xaf, 0x82), pk3), true, "RFC 8032 vector 3")

    -- Malformed hex / wrong lengths
    assert_eq(crypto.verify_signature("not-hex", "msg", pk1), false, "malformed sig hex")
    assert_eq(crypto.verify_signature("abcd", "msg", pk1), false, "short sig")
    assert_eq(crypto.verify_signature(sig1, "", "abcd"), false, "short pubkey")
end)

-- ---------------------------------------------------------------------------
-- 2. Constructor, Encapsulation & Redaction Tests
-- ---------------------------------------------------------------------------

test("Constructor validates required options and url", function()
    assert_error_code(function() EpicAuth.new() end, Errors.INVALID_CONFIG, "missing options")
    assert_error_code(
        function() EpicAuth.new({ name = "A", ownerid = "B" }) end,
        Errors.INVALID_CONFIG,
        "missing version"
    )
    assert_error_code(
        function() EpicAuth.new({ name = "A", ownerid = "B", version = "1.0", url = "ftp://bad" }) end,
        Errors.INVALID_CONFIG,
        "invalid url"
    )

    -- __call shorthand works
    local app = EpicAuth({ name = "MyApp", ownerid = "OWN1234567", version = "1.0" })
    assert_eq(app.name, "MyApp", "name accessor")
    assert_eq(app.ownerid, "OWN1234567", "ownerid accessor")
    assert_eq(app.version, "1.0", "version accessor")
    assert_eq(app:is_initialized(), false, "uninitialized by default")
end)

test("Encapsulation blocks direct mutation and redacts session_id", function()
    local calls = 0
    local app = make_client(function(_, _, body)
        calls = calls + 1
        local p = parse_form(body)
        if p.type == "init" then
            return make_signed_response(
                '{"success":true,"sessionid":"SECRET_SID_999","appinfo":'
                    .. '{"numUsers":"10","numKeys":"20","version":"1.0",'
                    .. '"customerPanelLink":"https://p","numOnlineUsers":"3"}}'
            )
        end
        return make_signed_response('{"success":true}')
    end)

    -- Before init: session-bound calls fail without hitting network
    assert_error_code(function() app:check() end, Errors.NOT_INITIALIZED, "check before init")
    assert_error_code(function() app:license("KEY-1") end, Errors.NOT_INITIALIZED, "license before init")
    assert_eq(calls, 0, "no HTTP calls before init")

    -- Init once
    local ok = app:init()
    assert_true(ok, "init succeeded")
    assert_eq(app:is_initialized(), true, "is_initialized true")
    assert_eq(app.initialized, true, "initialized property true")

    -- session_id is strictly private
    assert_eq(app.sessionid, nil, "sessionid not exposed")
    assert_eq(app.session_id, nil, "session_id not exposed")

    -- tostring and debug_info redact session_id
    local s = tostring(app)
    assert_true(s:find("SECRET_SID_999", 1, true) == nil, "tostring must not leak session_id")
    assert_true(s:find("initialized=true", 1, true) ~= nil, "tostring shows initialized")

    local dbg = app:debug_info()
    assert_eq(dbg.session_id, "[REDACTED]", "debug_info redacts session_id")
    assert_eq(dbg.initialized, true, "debug_info initialized")

    -- Direct assignment is blocked
    assert_error_code(function() app.session_id = "evil" end, Errors.IMMUTABLE_STATE, "block session_id assignment")
    assert_error_code(function() app.initialized = false end, Errors.IMMUTABLE_STATE, "block initialized assignment")
    assert_error_code(function() app.user_data = {} end, Errors.IMMUTABLE_STATE, "block user_data assignment")

    -- Double init is rejected without hitting network
    assert_error_code(function() app:init() end, Errors.ALREADY_INITIALIZED, "double init blocked")
    assert_eq(calls, 1, "double init made no network call")
end)

-- ---------------------------------------------------------------------------
-- 3. Snapshot Isolation & Session Continuity Tests
-- ---------------------------------------------------------------------------

test("Snapshot isolation for user_data and app_data + session continuity", function()
    local seen_sids = {}
    local app = make_client(function(_, _, body)
        local p = parse_form(body)
        if p.type == "init" then
            return make_signed_response(
                '{"success":true,"sessionid":"SID_CONTINUOUS_42","appinfo":'
                    .. '{"numUsers":"150","numKeys":200,"version":"1.0",'
                    .. '"customerPanelLink":"https://panel","numOnlineUsers":"12"}}'
            )
        elseif p.type == "license" then
            seen_sids[#seen_sids + 1] = p.sessionid
            return make_signed_response(
                '{"success":true,"message":"Logged in!","info":{'
                    .. '"username":"alice","ip":"1.2.3.4","hwid":"HWID-1",'
                    .. '"createdate":"1700000000","lastlogin":"1700001000",'
                    .. '"subscriptions":[{"subscription":"Pro","key":"KEY-PRO",'
                    .. '"expiry":"1900000000","timeleft":500,"level":"1"}]}}'
            )
        elseif p.type == "check" then
            seen_sids[#seen_sids + 1] = p.sessionid
            return make_signed_response('{"success":true,"message":"Session is validated."}')
        elseif p.type == "logout" then
            seen_sids[#seen_sids + 1] = p.sessionid
            return make_signed_response('{"success":true,"message":"Logged out"}')
        end
        return make_signed_response('{"success":false,"message":"unexpected"}')
    end)

    app:init()

    -- Mutate app_data snapshot and verify internal state is untouched
    local stats = app.app_data
    assert_eq(stats.numUsers, 150, "numUsers")
    assert_eq(stats.num_users, 150, "num_users alias")
    assert_eq(stats.online_users, 12, "online_users alias")
    stats.numUsers = 999999
    assert_eq(app:get_app_data().numUsers, 150, "internal app_data unaffected by mutation")

    -- Authenticate & mutate user_data snapshot
    app:license({ license = "KEY-PRO" })
    assert_eq(app:is_authenticated(), true, "is_authenticated true")

    local user = app.user_data
    assert_eq(user.username, "alice", "username")
    assert_eq(user.subscription, "Pro", "subscription")
    assert_eq(user.expires, 1900000000, "expires")
    user.username = "tampered"
    user.subscriptions[1].subscription = "Hacked"

    local fresh = app:get_user_data()
    assert_eq(fresh.username, "alice", "internal username unaffected")
    assert_eq(fresh.subscriptions[1].subscription, "Pro", "internal subscriptions unaffected")

    -- Check and logout reuse exact same session_id
    assert_eq(app:check(), true, "check succeeded")
    assert_eq(app:logout(), true, "logout succeeded")

    assert_eq(#seen_sids, 3, "three session-bound calls")
    assert_eq(seen_sids[1], "SID_CONTINUOUS_42", "license used session_id")
    assert_eq(seen_sids[2], "SID_CONTINUOUS_42", "check used session_id")
    assert_eq(seen_sids[3], "SID_CONTINUOUS_42", "logout used session_id")

    -- Post-logout state is cleared
    assert_eq(app:is_initialized(), false, "uninitialized after logout")
    assert_eq(app:is_authenticated(), false, "unauthenticated after logout")
    assert_eq(app.user_data, nil, "user_data cleared after logout")
    assert_error_code(function() app:check() end, Errors.NOT_INITIALIZED, "check after logout fails")
end)

-- ---------------------------------------------------------------------------
-- 4. Ed25519 Signature & Anti-Replay Enforcement Tests
-- ---------------------------------------------------------------------------

test("Rejects missing headers, clock desync, and invalid Ed25519 signatures", function()
    -- Missing headers
    local app_missing = make_client(function()
        return { status = 200, body = '{"success":true,"sessionid":"s1"}', headers = {} }
    end)
    assert_error_code(function() app_missing:init() end, Errors.MISSING_SIGNATURE_HEADERS, "missing headers")

    -- Clock desync (> 25s)
    local app_desync = make_client(function()
        return make_signed_response('{"success":true,"sessionid":"s1"}', FIXED_TIME - 40)
    end)
    local desync_err = assert_error_code(function() app_desync:init() end, Errors.CLOCK_DESYNC, "clock desync")
    assert_eq(desync_err.clock_diff, 40, "clock_diff recorded")

    -- Invalid signature
    local app_bad_sig = make_client(function()
        return make_signed_response('{"success":true,"sessionid":"s1"}', FIXED_TIME, {
            signature = string.rep("00", 64),
        })
    end)
    assert_error_code(function() app_bad_sig:init() end, Errors.SIGNATURE_VERIFICATION_FAILED, "bad signature")
end)

-- ---------------------------------------------------------------------------
-- 5. Full API v1.3 Parity & Legacy/Malformed Payload Tests
-- ---------------------------------------------------------------------------

test("Full API v1.3 methods, exempt endpoints, and legacy/malformed payloads", function()
    local app = make_client(function(_, _, body)
        local p = parse_form(body)
        if p.type == "init" then
            -- Legacy typo "sucess", camelCase "sessionId" and "appInfo", plus "N/A" numbers
            return make_signed_response(
                '{"sucess":true,"sessionId":"SID_LEGACY","appInfo":'
                    .. '{"numUsers":"N/A","numKeys":"42","version":"1.0",'
                    .. '"customerPanelLink":"","numOnlineUsers":"null"}}'
            )
        elseif p.type == "login" then
            return make_signed_response(
                '{"success":true,"message":"ok","info":{'
                    .. '"username":"bob","ip":"5.6.7.8","hwid":null,'
                    .. '"createdate":"N/A","lastlogin":"1700000100",'
                    .. '"subscriptions":[{"subscription":"VIP","key":"K",'
                    .. '"expiry":"N/A","timeleft":"N/A","level":"2"}]}}'
            )
        elseif p.type == "register" then
            return make_signed_response(
                '{"success":true,"message":"registered","info":{'
                    .. '"username":"charlie","ip":"9.9.9.9","hwid":"H",'
                    .. '"createdate":1,"lastlogin":2,'
                    .. '"subscriptions":[{"subscription":"Basic","key":"K2",'
                    .. '"expiry":"1800000000","timeleft":10,"level":"1"}]}}'
            )
        elseif p.type == "upgrade" then
            return make_signed_response('{"success":true,"message":"Upgraded"}')
        elseif p.type == "checkblacklist" then
            if p.hwid == "BAD-HWID" then
                return make_signed_response('{"success":true,"message":"Client is blacklisted"}')
            end
            return make_signed_response('{"success":false,"message":"Client is not blacklisted"}')
        elseif p.type == "var" then
            return make_signed_response('{"success":true,"message":"global_val"}')
        elseif p.type == "getvar" then
            return make_signed_response('{"success":true,"response":"user_val"}')
        elseif p.type == "setvar" then
            return make_signed_response('{"success":true,"message":"saved"}')
        elseif p.type == "ban" then
            return make_signed_response('{"success":true,"message":"banned"}')
        elseif p.type == "file" then
            -- Signature-exempt: no signature headers
            return { status = 200, body = '{"success":true,"contents":"HELLO_FILE"}', headers = {} }
        elseif p.type == "webhook" then
            return make_signed_response('{"success":true,"response":"hook_ok"}')
        elseif p.type == "log" then
            -- Signature-exempt
            return { status = 200, body = '{"success":true,"message":"logged"}', headers = {} }
        elseif p.type == "fetchOnline" then
            return make_signed_response('{"success":true,"users":["u1","u2","u3"]}')
        elseif p.type == "fetchStats" then
            return make_signed_response(
                '{"success":true,"appinfo":{"numUsers":5,"numKeys":6,"version":"1.0",'
                    .. '"customerPanelLink":"https://c","numOnlineUsers":2}}'
            )
        elseif p.type == "chatget" then
            return make_signed_response(
                '{"success":true,"messages":['
                    .. '{"author":"bob","message":"hi","timestamp":"1700000050"},'
                    .. '{"author":"sys","message":"x","timestamp":"N/A"}]}'
            )
        elseif p.type == "chatsend" then
            return make_signed_response('{"success":true,"message":"sent"}')
        elseif p.type == "changeUsername" then
            return make_signed_response('{"success":true,"message":"changed"}')
        elseif p.type == "2faenable" then
            -- Signature-exempt + twoFactor alias
            return {
                status = 200,
                body = '{"success":true,"twoFactor":{"secret_code":"SEC123","QRCode":"https://qr"}}',
                headers = {},
            }
        elseif p.type == "2fadisable" then
            -- Signature-exempt
            return { status = 200, body = '{"success":true,"message":"disabled"}', headers = {} }
        end
        return make_signed_response('{"success":false,"message":"unknown"}')
    end)

    app:init()
    assert_eq(app.app_data.numUsers, 0, "N/A numUsers parsed as 0")
    assert_eq(app.app_data.numKeys, 42, "numeric string numKeys")
    assert_eq(app.app_data.onlineUsers, 0, "null onlineUsers parsed as 0")

    app:login({ username = "bob", password = "pw" })
    assert_eq(app.user_data.hwid, "N/A", "null hwid defaults to N/A")
    assert_eq(app.user_data.createdate, 0, "N/A createdate parsed as 0")
    assert_eq(app.user_data.expires, 0, "N/A expiry parsed as 0")

    app:register({ username = "charlie", password = "pw", license = "K2" })
    assert_eq(app.user_data.username, "charlie", "register updates user_data")

    assert_eq(app:upgrade({ username = "charlie", license = "K3" }), true, "upgrade succeeds")
    assert_eq(app:check_blacklist(), false, "clean HWID returns false")
    assert_error_code(function() app:check_blacklist("BAD-HWID") end, Errors.BLACKLISTED, "blacklisted HWID raises")

    assert_eq(app:var("v1"), "global_val", "var")
    assert_eq(app:get_var("u1"), "user_val", "get_var")
    assert_eq(app:getvar("u1"), "user_val", "getvar legacy alias")
    assert_eq(app:set_var("u1", "x"), true, "set_var")
    assert_eq(app:setvar("u1", "x"), true, "setvar legacy alias")
    assert_eq(app:ban(), true, "ban")
    assert_eq(app:file("f1"), "HELLO_FILE", "file exempt")
    assert_eq(app:webhook({ id = "w1", param = "?a=1" }), "hook_ok", "webhook")
    assert_eq(app:log("audit"), true, "log exempt")
    assert_eq(app:fetch_online(), 3, "fetch_online array length")
    assert_eq(app:fetchOnline(), 3, "fetchOnline legacy alias")

    local st = app:fetch_stats()
    assert_eq(st.numUsers, 5, "fetch_stats")
    assert_eq(app:fetchStats().numKeys, 6, "fetchStats legacy alias")

    local msgs = app:chat_get("general")
    assert_eq(#msgs, 2, "chat_get count")
    assert_eq(msgs[1].timestamp, 1700000050, "chat timestamp parsed")
    assert_eq(msgs[2].timestamp, 0, "chat N/A timestamp parsed as 0")
    assert_eq(app:chat_send({ channel = "general", message = "hello" }), true, "chat_send")

    assert_eq(app:change_username("charlie2"), true, "change_username")
    assert_eq(app.user_data.username, "charlie2", "cached username updated")

    local tf = app:enable_2fa()
    assert_eq(tf.secret_code, "SEC123", "2fa secret_code")
    assert_eq(tf.qr_code, "https://qr", "2fa qr_code")
    assert_eq(app:disable_2fa("123456"), true, "disable_2fa")
end)

test("Error handling for EpicAuth_Invalid, outdated version, malformed JSON, missing subscriptions", function()
    local app_invalid = make_client(function()
        return { status = 200, body = "EpicAuth_Invalid", headers = {} }
    end)
    assert_error_code(function() app_invalid:init() end, Errors.INVALID_APPLICATION, "EpicAuth_Invalid")

    local app_outdated = make_client(function()
        return make_signed_response('{"success":false,"message":"invalidver","download":"https://dl.example/v2"}')
    end)
    local out_err = assert_error_code(function() app_outdated:init() end, Errors.OUTDATED_VERSION, "outdated version")
    assert_eq(out_err.download_url, "https://dl.example/v2", "download_url attached")

    local app_bad_json = make_client(function()
        return { status = 200, body = "{not-valid-json", headers = {} }
    end)
    assert_error_code(function() app_bad_json:init() end, Errors.JSON_DECODE_ERROR, "malformed JSON")

    local app_no_subs = make_client(function(_, _, body)
        local p = parse_form(body)
        if p.type == "init" then
            return make_signed_response('{"success":true,"sessionid":"s_nosubs"}')
        end
        return make_signed_response('{"success":true,"info":{"username":"x","subscriptions":[]}}')
    end)
    app_no_subs:init()
    assert_error_code(function() app_no_subs:license("K") end, Errors.MISSING_SUBSCRIPTIONS, "empty subscriptions")
end)

-- ---------------------------------------------------------------------------
-- 6. Single-File Bundle Smoke Test (if dist/epicauth.bundle.lua exists)
-- ---------------------------------------------------------------------------

local f_bundle = io.open("dist/epicauth.bundle.lua", "rb")
if f_bundle then
    f_bundle:close()
    test("Single-file bundle lifecycle & snapshot parity", function()
        local BundleEpicAuth = dofile("dist/epicauth.bundle.lua")
        assert_eq(BundleEpicAuth.VERSION, EpicAuth.VERSION, "bundle version matches source")

        local bapp = BundleEpicAuth.new({
            name = "BundleApp",
            ownerid = "OWNER12345",
            version = "1.0",
            public_key = TEST_KP.pk_hex,
            clock = function() return FIXED_TIME end,
            hwid = "BUNDLE-HWID",
            http_handler = function(_, _, body)
                local p = parse_form(body)
                if p.type == "init" then
                    return make_signed_response('{"success":true,"sessionid":"BUNDLE_SID"}')
                elseif p.type == "check" then
                    assert_eq(p.sessionid, "BUNDLE_SID", "bundle attached sessionid")
                    return make_signed_response('{"success":true}')
                elseif p.type == "logout" then
                    return make_signed_response('{"success":true}')
                end
                return make_signed_response('{"success":false}')
            end,
        })

        assert_true(bapp:init(), "bundle init")
        assert_eq(bapp.sessionid, nil, "bundle sessionid encapsulated")
        assert_eq(bapp:check(), true, "bundle check")
        assert_eq(bapp:logout(), true, "bundle logout")
    end)
end

print(string.format("\nResults: %d passed, %d failed", passed, failed))
if failed > 0 then
    os.exit(1)
end
