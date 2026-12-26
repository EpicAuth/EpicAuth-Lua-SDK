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
