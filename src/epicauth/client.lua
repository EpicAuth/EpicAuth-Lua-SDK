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
