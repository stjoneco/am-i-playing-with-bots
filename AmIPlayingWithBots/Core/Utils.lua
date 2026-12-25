-- Core/Utils.lua
-- Pure Lua 5.1 utility functions (no WoW API dependencies)

local _, ns = ...

local Utils = {}
ns.Utils = Utils

local floor = math.floor
local byte = string.byte
local format = string.format
local tostring = tostring
local type = type
local pairs = pairs

-- Trim leading/trailing whitespace (pure Lua 5.1)
function Utils.Trim(s)
    if type(s) ~= "string" then
        return ""
    end
    return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

-- Shallow/deep copy for plain data tables (booleans, numbers, strings, nested tables)
function Utils.DeepCopy(value, seen)
    if type(value) ~= "table" then
        return value
    end
    seen = seen or {}
    if seen[value] then
        return seen[value]
    end
    local copy = {}
    seen[value] = copy
    for k, v in pairs(value) do
        local ck = Utils.DeepCopy(k, seen)
        local cv = Utils.DeepCopy(v, seen)
        copy[ck] = cv
    end
    return copy
end

-- Canonicalize a player identifier across all collectors (CLEU, mouseover, chat, guild, AH, /who)
-- Returns lowercase "name-realm", or nil if empty/transient "Unknown".
function Utils.NormalizePlayerId(rawName, defaultRealm)
    if type(rawName) ~= "string" then
        return nil
    end
    local clean = Utils.Trim(rawName)
    if clean == "" then
        return nil
    end
    local lowerClean = string.lower(clean)
    if lowerClean == "unknown" or lowerClean == "unknown entity" then
        return nil
    end
    if lowerClean:find("-", 1, true) then
        return lowerClean
    end
    local realm = Utils.Trim(defaultRealm or "")
    if realm ~= "" then
        return lowerClean .. "-" .. string.lower(realm)
    end
    return lowerClean
end

-- Exact 53-bit-safe Lua 5.1 DJB2 salted 32-bit hash (max intermediate ~1.42e11 << 2^53)
-- Produces deterministic 8-hex-char pseudonymous token: "p_<8hex>"
-- Splits into two 16-bit halves so WoW 5.4.8's 32-bit signed string.format never overflows on >= 2^31.
function Utils.Pseudonymize(rawId, salt)
    if type(rawId) ~= "string" or rawId == "" then
        return nil
    end
    local s = (type(salt) == "string" and salt or "default-salt") .. ":" .. rawId
    local hash = 5381
    local mod32 = 4294967296
    for i = 1, #s do
        local b = byte(s, i)
        hash = (hash * 33 + b) % mod32
    end
    local h = floor(hash)
    local lo = h % 65536
    local hi = floor(h / 65536) % 65536
    return format("p_%04x%04x", hi, lo)
end

-- Generate a local non-cryptographic salt from clock/random state
function Utils.GenerateSalt(nowEpoch, seedExtra)
    local t = tonumber(nowEpoch) or 0
    local extra = tostring(seedExtra or "")
    local r1 = math.random(100000, 999999)
    local r2 = math.random(100000, 999999)
    local raw = format("%.0f:%s:%d:%d", floor(t), extra, r1, r2)
    return Utils.Pseudonymize(raw, "aipwb-salt-v1") or "p_00000001"
end

-- Compute UTC-like hour bucket key ("YYYY-MM-DDTHH" or numeric hour index) from unix epoch
function Utils.HourBucket(epochSeconds)
    local t = tonumber(epochSeconds) or 0
    if t < 0 then
        t = 0
    end
    return floor(t / 3600)
end

-- Clamp a number between minVal and maxVal
function Utils.Clamp(val, minVal, maxVal)
    if type(val) ~= "number" then
        return minVal
    end
    if val < minVal then
        return minVal
    end
    if val > maxVal then
        return maxVal
    end
    return val
end

-- Safe table count for associative tables
function Utils.CountKeys(t)
    if type(t) ~= "table" then
        return 0
    end
    local n = 0
    for _ in pairs(t) do
        n = n + 1
    end
    return n
end

-- Format proportion as percentage string with explicit N/A on zero denominator
function Utils.FormatPercent(numerator, denominator)
    if type(numerator) ~= "number" or type(denominator) ~= "number" or denominator <= 0 then
        return "N/A"
    end
    return format("%.1f%%", (numerator / denominator) * 100)
end
