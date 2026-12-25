-- Collectors/PassiveCollectors.lua
-- Six validated, low-overhead, strictly passive WoW 5.4.8 collectors (Lua 5.1).
-- Zero per-frame overhead, per-entity cooldown throttling, zero raw chat text stored,
-- zero prohibited APIs (no NotifyInspect, no SendChatMessage, no QueryAuctionItems).

local _, ns = ...

local PassiveCollectors = {}
ns.PassiveCollectors = PassiveCollectors

local floor = math.floor
local type = type
local tostring = tostring

-- Pure Lua 5.1 bit-flag test for COMBATLOG_OBJECT_TYPE_PLAYER (0x00000400 = 1024)
-- Works identically in WoW 5.4.8 (which has bit.band) and standard Lua 5.1 (no bit32).
local PLAYER_FLAG = 1024
local function IsPlayerCombatFlag(flags)
    if type(flags) ~= "number" or flags <= 0 then
        return false
    end
    return (floor(flags / PLAYER_FLAG) % 2) == 1
end

PassiveCollectors.IsPlayerCombatFlag = IsPlayerCombatFlag

function PassiveCollectors.New(opts)
    opts = opts or {}
    local C = ns.Constants
    local self = {
        adapter = opts.adapter,
        pipeline = opts.pipeline,
        logger = opts.logger,
        enabled = opts.enabled ~= false,

        -- Per-entity cooldown cache to prevent combat-log / mouseover spam (bounded)
        cooldownSec = opts.cooldownSec or 30,
        lastSeenCache = {},
        cacheCount = 0,
        maxCacheEntries = opts.maxCacheEntries or 5000,
        lastGuildScan = -999,
        lastGroupScan = -999,

        -- Aggregate chat stats (message text is NEVER retained)
        chatStats = {
            messages = 0,
            shortMsgs = 0,  -- <= 20 chars
            mediumMsgs = 0, -- 21..80 chars
            longMsgs = 0,   -- > 80 chars
        },
        -- Ephemeral hashed message repetition counter (keyed by pseudoId; zero raw text stored)
        chatRepCache = {},
        chatRepCount = 0,
    }

    local function shouldAccept(key, now)
        local prev = self.lastSeenCache[key]
        if prev and (now - prev) >= 0 and (now - prev) < self.cooldownSec then
            return false
        end
        if not prev then
            if self.cacheCount >= self.maxCacheEntries then
                -- Reset ephemeral throttle cache when cap hit (bounded memory)
                self.lastSeenCache = {}
                self.cacheCount = 0
            end
            self.cacheCount = self.cacheCount + 1
        end
        self.lastSeenCache[key] = now
        return true
    end

    local function getDefaultRealm()
        if self.pipeline and self.pipeline.realmName then
            return self.pipeline.realmName
        end
        if self.adapter then
            local _, realmName = self.adapter:GetRealmKey()
            return realmName
        end
        return ""
    end

    local function ingestSafe(source, rawName, now, zone, anomalyFlag)
        if not self.pipeline then
            return false
        end
        local canonicalId = ns.Utils.NormalizePlayerId(rawName, getDefaultRealm())
        if not canonicalId then
            return false
        end
        local salt = (self.pipeline.db and self.pipeline.db.salt) or "default-salt"
        local pid = ns.Utils.Pseudonymize(canonicalId, salt)
        if not pid or not shouldAccept(source .. ":" .. pid, now) then
            return false
        end
        local ok = self.pipeline:Ingest({
            source = source,
            rawId = canonicalId,
            timestamp = now,
            category = C.CATEGORY_UNKNOWN, -- Scored dynamically by EvidenceScorer
            anomalyFlag = anomalyFlag == true,
            zone = zone,
        })
        return ok
    end

    function self:Reset()
        self.lastSeenCache = {}
        self.cacheCount = 0
        self.lastGuildScan = -999
        self.lastGroupScan = -999
        self.chatStats = {
            messages = 0,
            shortMsgs = 0,
            mediumMsgs = 0,
            longMsgs = 0,
        }
        self.chatRepCache = {}
        self.chatRepCount = 0
    end

    function self:SetEnabled(enabled)
        self.enabled = enabled == true
    end

    -- 1. World encounters (natural target / mouseover only; never NotifyInspect)
    function self:HandleUnitEncounter(unit)
        local env = self.adapter and self.adapter.env
        if not env or type(env.UnitIsPlayer) ~= "function" or type(env.UnitName) ~= "function" then
            return 0
        end
        if not env.UnitIsPlayer(unit) then
            return 0
        end
        local name, realm = env.UnitName(unit)
        if type(name) ~= "string" or name == "" then
            return 0
        end
        local fullName = (type(realm) == "string" and realm ~= "") and (name .. "-" .. realm) or name
        local now = self.adapter:GetEpochTime()
        local zone = self.adapter:GetZoneName()
        return ingestSafe(C.SOURCE_WORLD_ENCOUNTER, fullName, now, zone) and 1 or 0
    end

    -- 2. Combat log (5.4.8 11-arg OnEvent varargs; NO CombatLogGetCurrentEventInfo)
    function self:HandleCombatLog(...)
        local _, _, _, _, sourceName, sourceFlags, _, _, destName, destFlags = ...
        local count = 0
        local now = self.adapter:GetEpochTime()
        local zone = self.adapter:GetZoneName()
        if type(sourceName) == "string" and sourceName ~= "" and IsPlayerCombatFlag(sourceFlags) then
            if ingestSafe(C.SOURCE_COMBAT_LOG, sourceName, now, zone) then
                count = count + 1
            end
        end
        if type(destName) == "string" and destName ~= "" and IsPlayerCombatFlag(destFlags) then
            if ingestSafe(C.SOURCE_COMBAT_LOG, destName, now, zone) then
                count = count + 1
            end
        end
        return count
    end

    -- 3. Public chat (aggregate metrics only; message text immediately discarded; NEVER whispers)
    function self:HandlePublicChat(msg, author)
        if type(author) ~= "string" or author == "" then
            return 0
        end
        local len = (type(msg) == "string") and #msg or 0
        self.chatStats.messages = self.chatStats.messages + 1
        if len <= 20 then
            self.chatStats.shortMsgs = self.chatStats.shortMsgs + 1
        elseif len <= 80 then
            self.chatStats.mediumMsgs = self.chatStats.mediumMsgs + 1
        else
            self.chatStats.longMsgs = self.chatStats.longMsgs + 1
        end
        -- Ephemeral hashed repetition check (zero raw chat text stored)
        local anomalyFlag = false
        if type(msg) == "string" and len > 0 and self.pipeline then
            local canonicalId = ns.Utils.NormalizePlayerId(author, getDefaultRealm())
            if canonicalId then
                local salt = (self.pipeline.db and self.pipeline.db.salt) or "default-salt"
                local pid = ns.Utils.Pseudonymize(canonicalId, salt)
                local msgHash = ns.Utils.Pseudonymize(string.lower(ns.Utils.Trim(msg)), salt .. ":chat")
                if pid and msgHash then
                    local rec = self.chatRepCache[pid]
                    if not rec then
                        if self.chatRepCount >= self.maxCacheEntries then
                            self.chatRepCache = {}
                            self.chatRepCount = 0
                        end
                        self.chatRepCache[pid] = { lastHash = msgHash, streak = 1 }
                        self.chatRepCount = self.chatRepCount + 1
                    elseif rec.lastHash == msgHash then
                        rec.streak = rec.streak + 1
                        if rec.streak >= 3 then
                            anomalyFlag = true
                        end
                    else
                        rec.lastHash = msgHash
                        rec.streak = 1
                    end
                end
            end
        end
        local now = self.adapter:GetEpochTime()
        return ingestSafe(C.SOURCE_PUBLIC_CHAT, author, now, nil, anomalyFlag) and 1 or 0
    end

    -- 4. Guild roster (passive listener on GUILD_ROSTER_UPDATE; throttled to 60s)
    function self:HandleGuildRoster()
        local env = self.adapter and self.adapter.env
        if not env or type(env.GetNumGuildMembers) ~= "function" or type(env.GetGuildRosterInfo) ~= "function" then
            return 0
        end
        local now = self.adapter:GetEpochTime()
        if (now - self.lastGuildScan) >= 0 and (now - self.lastGuildScan) < 60 then
            return 0
        end
        self.lastGuildScan = now

        local rawTotal = env.GetNumGuildMembers()
        local total = tonumber(rawTotal) or 0
        local limit = total > 1000 and 1000 or total
        local added = 0
        for i = 1, limit do
            local fullName, _, _, _, _, zone, _, _, online = env.GetGuildRosterInfo(i)
            if online and type(fullName) == "string" and fullName ~= "" then
                if ingestSafe(C.SOURCE_GUILD_ROSTER, fullName, now, type(zone) == "string" and zone or nil) then
                    added = added + 1
                end
            end
        end
        return added
    end

    -- 5. Group / Battleground activity (passive listener)
    function self:HandleGroupRoster()
        local env = self.adapter and self.adapter.env
        if not env or type(env.GetNumGroupMembers) ~= "function" or type(env.UnitName) ~= "function" then
            return 0
        end
        local now = self.adapter:GetEpochTime()
        if (now - self.lastGroupScan) >= 0 and (now - self.lastGroupScan) < 30 then
            return 0
        end
        self.lastGroupScan = now

        local rawGroup = env.GetNumGroupMembers()
        local n = tonumber(rawGroup) or 0
        local isRaid = type(env.IsInRaid) == "function" and env.IsInRaid()
        local prefix = isRaid and "raid" or "party"
        local maxUnits = n > 40 and 40 or n
        local added = 0
        for i = 1, maxUnits do
            local unit = prefix .. tostring(i)
            local name, realm = env.UnitName(unit)
            if type(name) == "string" and name ~= "" then
                local fullName = (type(realm) == "string" and realm ~= "") and (name .. "-" .. realm) or name
                if ingestSafe(C.SOURCE_GROUP_ACTIVITY, fullName, now, nil) then
                    added = added + 1
                end
            end
        end
        return added
    end

    function self:HandleBattlefieldScore()
        local env = self.adapter and self.adapter.env
        if not env or type(env.GetNumBattlefieldScores) ~= "function" or type(env.GetBattlefieldScore) ~= "function" then
            return 0
        end
        local now = self.adapter:GetEpochTime()
        local rawScores = env.GetNumBattlefieldScores()
        local n = tonumber(rawScores) or 0
        local limit = n > 80 and 80 or n
        local added = 0
        for i = 1, limit do
            local name = env.GetBattlefieldScore(i)
            if type(name) == "string" and name ~= "" then
                if ingestSafe(C.SOURCE_GROUP_ACTIVITY, name, now, nil) then
                    added = added + 1
                end
            end
        end
        return added
    end

    -- 6. Auction House on-browse passive snapshot (NEVER calls QueryAuctionItems)
    function self:HandleAuctionBrowse()
        local env = self.adapter and self.adapter.env
        if not env or type(env.GetNumAuctionItems) ~= "function" or type(env.GetAuctionItemInfo) ~= "function" then
            return 0
        end
        local now = self.adapter:GetEpochTime()
        local rawBatch = env.GetNumAuctionItems("list")
        local numBatch = tonumber(rawBatch) or 0
        local limit = numBatch > 50 and 50 or numBatch
        local added = 0
        for i = 1, limit do
            -- Verified 5.4.8 GetAuctionItemInfo: owner is return #14
            local _, _, _, _, _, _, _, _, _, _, _, _, _, owner = env.GetAuctionItemInfo("list", i)
            if type(owner) == "string" and owner ~= "" then
                if ingestSafe(C.SOURCE_AUCTION_HOUSE, owner, now, nil) then
                    added = added + 1
                end
            end
        end
        return added
    end

    function self:OnEvent(event, ...)
        if not self.enabled then
            return 0
        end
        if event == "UPDATE_MOUSEOVER_UNIT" then
            return self:HandleUnitEncounter("mouseover")
        elseif event == "PLAYER_TARGET_CHANGED" then
            return self:HandleUnitEncounter("target")
        elseif event == "COMBAT_LOG_EVENT_UNFILTERED" then
            return self:HandleCombatLog(...)
        elseif event == "CHAT_MSG_CHANNEL" or event == "CHAT_MSG_SAY" or event == "CHAT_MSG_YELL" then
            local msg, author = ...
            return self:HandlePublicChat(msg, author)
        elseif event == "GUILD_ROSTER_UPDATE" then
            return self:HandleGuildRoster()
        elseif event == "GROUP_ROSTER_UPDATE" then
            return self:HandleGroupRoster()
        elseif event == "UPDATE_BATTLEFIELD_SCORE" then
            return self:HandleBattlefieldScore()
        elseif event == "AUCTION_ITEM_LIST_UPDATE" then
            return self:HandleAuctionBrowse()
        end
        return 0
    end

    function self:GetChatStats()
        return self.chatStats
    end

    return self
end
