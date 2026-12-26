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
