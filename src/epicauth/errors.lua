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
