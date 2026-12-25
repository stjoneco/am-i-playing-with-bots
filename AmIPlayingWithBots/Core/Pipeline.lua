-- Core/Pipeline.lua
-- Explicit 8-stage observation pipeline:
-- Observation -> Validation -> Normalization -> Deduplication -> Storage -> Aggregation -> Analysis -> Presentation
-- Pure Lua 5.1; decoupled from WoW APIs.

local _, ns = ...

local Pipeline = {}
ns.Pipeline = Pipeline

local VALID_SOURCES = nil
local VALID_CATEGORIES = nil

local function EnsureLookupTables()
    if VALID_SOURCES then
        return
    end
    local C = ns.Constants
    VALID_SOURCES = {
        [C.SOURCE_WORLD_ENCOUNTER] = true,
        [C.SOURCE_COMBAT_LOG] = true,
        [C.SOURCE_PUBLIC_CHAT] = true,
        [C.SOURCE_GUILD_ROSTER] = true,
        [C.SOURCE_GROUP_ACTIVITY] = true,
        [C.SOURCE_AUCTION_HOUSE] = true,
        [C.SOURCE_WHO_CENSUS] = true,
    }
    VALID_CATEGORIES = {
        [C.CATEGORY_HUMAN_CORROBORATED] = true,
        [C.CATEGORY_AUTOMATION_ANOMALY] = true,
        [C.CATEGORY_UNKNOWN] = true,
    }
end

function Pipeline.New(opts)
    EnsureLookupTables()
    opts = opts or {}
    local self = {
        db = opts.db,
        realmKey = opts.realmKey or "UnknownRealm-UnknownFaction",
        realmName = opts.realmName or "UnknownRealm",
        faction = opts.faction or "UnknownFaction",
        logger = opts.logger,
        onPresentationUpdate = opts.onPresentationUpdate,
        maxEntities = opts.maxEntities or ns.Constants.MAX_SESSION_ENTITIES,

        -- Ephemeral in-memory session state (never persists raw character names)
        session = {
            startedAt = tonumber(opts.startedAt) or 0,
            totalObservations = 0,
            rejectedObservations = 0,
            entities = {}, -- keyed by pseudonymous id ("p_xxxxxxxx")
            entityCount = 0,
            categoryCounts = {
                human_corroborated = 0,
                automation_anomaly = 0,
                unknown = 0,
            },
            hourEntities = {}, -- hourIndex -> { [pseudoId] = true }
            bySource = {},
        },
    }

    -- Stage 1 & 2: Validate raw observation
    function self:Validate(rawObs)
        if type(rawObs) ~= "table" then
            return false, "obs_not_table"
        end
        if type(rawObs.source) ~= "string" or not VALID_SOURCES[rawObs.source] then
            return false, "invalid_source"
        end
        if type(rawObs.rawId) ~= "string" or rawObs.rawId == "" then
            return false, "missing_raw_id"
        end
        if type(rawObs.timestamp) ~= "number" or rawObs.timestamp < 0 then
            return false, "invalid_timestamp"
        end
        return true, nil
    end

    -- Stage 3: Normalize & pseudonymize immediately (drop raw identifier)
    function self:Normalize(rawObs)
        local C = ns.Constants
        local salt = (self.db and self.db.salt) or "default-salt"
        local pseudoId = ns.Utils.Pseudonymize(rawObs.rawId, salt)
        local category = rawObs.category
        if not VALID_CATEGORIES[category] then
            category = C.CATEGORY_UNKNOWN
        end
        return {
            pseudoId = pseudoId,
            source = rawObs.source,
            timestamp = rawObs.timestamp,
            hourIndex = ns.Utils.HourBucket(rawObs.timestamp),
            category = category,
            zone = type(rawObs.zone) == "string" and rawObs.zone or nil,
        }
    end

    -- Stage 4: Deduplicate within session & hour (bounded memory)
    function self:Deduplicate(norm)
        local pid = norm.pseudoId
        local isNewSessionEntity = false
        local prevCategory = nil

        local existing = self.session.entities[pid]
        if not existing then
            if self.session.entityCount < self.maxEntities then
                self.session.entities[pid] = {
                    firstSeen = norm.timestamp,
                    lastSeen = norm.timestamp,
                    count = 1,
                    category = norm.category,
                    sources = { [norm.source] = true },
                }
                self.session.entityCount = self.session.entityCount + 1
                self.session.categoryCounts[norm.category] = (self.session.categoryCounts[norm.category] or 0) + 1
                isNewSessionEntity = true
            end
        else
            prevCategory = existing.category
            existing.lastSeen = norm.timestamp
            existing.count = existing.count + 1
            existing.sources[norm.source] = true
            -- Never silently drop UNKNOWN; only upgrade UNKNOWN -> specific evidence category if observed
            if existing.category == ns.Constants.CATEGORY_UNKNOWN and norm.category ~= ns.Constants.CATEGORY_UNKNOWN then
                self.session.categoryCounts[existing.category] = (self.session.categoryCounts[existing.category] or 1) - 1
                existing.category = norm.category
                self.session.categoryCounts[norm.category] = (self.session.categoryCounts[norm.category] or 0) + 1
            end
        end

        local hMap = self.session.hourEntities[norm.hourIndex]
        if not hMap then
            hMap = {}
            self.session.hourEntities[norm.hourIndex] = hMap
        end
        local isNewHourEntity = (hMap[pid] == nil)
        local upgradedHourFrom = nil
        if isNewHourEntity then
            hMap[pid] = norm.category
        elseif hMap[pid] == ns.Constants.CATEGORY_UNKNOWN and norm.category ~= ns.Constants.CATEGORY_UNKNOWN then
            upgradedHourFrom = hMap[pid]
            hMap[pid] = norm.category
        end

        return {
            isNewSessionEntity = isNewSessionEntity,
            isNewHourEntity = isNewHourEntity,
            upgradedHourFrom = upgradedHourFrom,
            prevCategory = prevCategory,
        }
    end

    -- Stage 5 & 6: Store & aggregate into SavedVariables hour buckets (aggregate-only, no raw names)
    function self:StoreAndAggregate(norm, dedup)
        self.session.totalObservations = self.session.totalObservations + 1
        self.session.bySource[norm.source] = (self.session.bySource[norm.source] or 0) + 1

        if not self.db then
            return
        end
        local realmBucket = ns.Database.GetOrCreateRealm(
            self.db, self.realmKey, self.realmName, self.faction, norm.timestamp
        )
        local hourBucket = ns.Database.GetOrCreateHourBucket(realmBucket, norm.hourIndex)
        hourBucket.observations = (hourBucket.observations or 0) + 1
        hourBucket.bySource[norm.source] = (hourBucket.bySource[norm.source] or 0) + 1

        if dedup.isNewHourEntity then
            hourBucket.uniqueCount = (hourBucket.uniqueCount or 0) + 1
            hourBucket.categories[norm.category] = (hourBucket.categories[norm.category] or 0) + 1
        elseif dedup.upgradedHourFrom then
            hourBucket.categories[dedup.upgradedHourFrom] = math.max(0, (hourBucket.categories[dedup.upgradedHourFrom] or 1) - 1)
            hourBucket.categories[norm.category] = (hourBucket.categories[norm.category] or 0) + 1
        end
        self.db.updatedAt = norm.timestamp
    end

    -- Stage 7: Analyze current session snapshot
    function self:Analyze()
        if ns.Summary and type(ns.Summary.BuildSessionSummary) == "function" then
            return ns.Summary.BuildSessionSummary(self.session)
        end
        return nil
    end

    -- Stage 8: Trigger presentation callback (if bound)
    function self:Present(summary)
        if type(self.onPresentationUpdate) == "function" then
            self.onPresentationUpdate(summary)
        end
    end

    -- End-to-end ingestion entry point
    function self:Ingest(rawObs)
        local ok, err = self:Validate(rawObs)
        if not ok then
            self.session.rejectedObservations = self.session.rejectedObservations + 1
            if self.logger then
                self.logger:Debug("Pipeline rejected observation: " .. tostring(err))
            end
            return false, err
        end
        local norm = self:Normalize(rawObs)
        local dedup = self:Deduplicate(norm)
        self:StoreAndAggregate(norm, dedup)
        local summary = self:Analyze()
        self:Present(summary)
        return true, norm
    end

    function self:ResetSession(startedAt)
        self.session = {
            startedAt = tonumber(startedAt) or 0,
            totalObservations = 0,
            rejectedObservations = 0,
            entities = {},
            entityCount = 0,
            categoryCounts = {
                human_corroborated = 0,
                automation_anomaly = 0,
                unknown = 0,
            },
            hourEntities = {},
            bySource = {},
        }
    end

    return self
end
