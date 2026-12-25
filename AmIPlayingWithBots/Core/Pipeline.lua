-- Core/Pipeline.lua
-- Explicit 8-stage observation pipeline:
-- Observation -> Validation -> Normalization -> Deduplication -> Storage -> Aggregation -> Analysis -> Presentation
-- Pure Lua 5.1; decoupled from WoW APIs.

local _, ns = ...

local Pipeline = {}
ns.Pipeline = Pipeline

local VALID_SOURCES = nil
local VALID_CATEGORIES = nil

local PASSIVE_SOURCE_BITS = {
    world_encounter = 1,
    combat_log = 2,
    public_chat = 4,
    guild_roster = 8,
    group_activity = 16,
    auction_house = 32,
}

local function hasBit(mask, bitVal)
    return (math.floor((mask or 0) / bitVal) % 2) == 1
end

local function addBit(mask, bitVal)
    if hasBit(mask, bitVal) then
        return mask
    end
    return (mask or 0) + bitVal
end

local function maskToSources(mask)
    local sources = {}
    local count = 0
    for src, bitVal in pairs(PASSIVE_SOURCE_BITS) do
        if hasBit(mask, bitVal) then
            sources[src] = true
            count = count + 1
        end
    end
    return sources, count
end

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
            corroboratedInWorld = 0,
            whoOnly = 0,
            categoryCounts = {
                human_corroborated = 0,
                automation_anomaly = 0,
                unknown = 0,
            },
            tierCounts = {
                human_like = 0,
                likely_human = 0,
                unknown = 0,
                likely_bot_like = 0,
                bot_like = 0,
            },
            hourEntities = {}, -- hourIndex -> { [pseudoId] = { category, tier, corroborated, whoOnly } }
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
        local explicitCategory = nil
        if VALID_CATEGORIES[rawObs.category] and rawObs.category ~= C.CATEGORY_UNKNOWN then
            explicitCategory = rawObs.category
        end
        return {
            pseudoId = pseudoId,
            source = rawObs.source,
            timestamp = rawObs.timestamp,
            hourIndex = ns.Utils.HourBucket(rawObs.timestamp),
            explicitCategory = explicitCategory,
            anomalyFlag = rawObs.anomalyFlag == true,
            zone = type(rawObs.zone) == "string" and rawObs.zone or nil,
        }
    end

    local function classifyAndResolve(ent, explicitCategory)
        local C = ns.Constants
        local tier, corroborated, whoOnly = ns.EvidenceScorer.ClassifyEntity(ent)
        if explicitCategory == C.CATEGORY_AUTOMATION_ANOMALY and tier ~= C.TIER_BOT_LIKE then
            tier = C.TIER_LIKELY_BOT_LIKE
        elseif explicitCategory == C.CATEGORY_HUMAN_CORROBORATED and tier == C.TIER_UNKNOWN then
            tier = C.TIER_LIKELY_HUMAN
        end
        local cat = ns.EvidenceScorer.TierToLegacyCategory(tier)
        return tier, cat, corroborated, whoOnly
    end

    local function persistEntity(pid, ent, hourIndex)
        if not self.db then
            return
        end
        local realmBucket = ns.Database.GetOrCreateRealm(
            self.db, self.realmKey, self.realmName, self.faction, ent.lastSeen or 0
        )
        local state = realmBucket.entityState
        if type(state) ~= "table" then
            state = {}
            realmBucket.entityState = state
        end
        local maxPersisted = ns.Constants.MAX_PERSISTED_ENTITIES or 5000
        if not state[pid] and self.persistedEntityCount >= maxPersisted then
            return
        end
        if not state[pid] then
            self.persistedEntityCount = self.persistedEntityCount + 1
        end
        local ec = nil
        if ent.explicitCategory == ns.Constants.CATEGORY_HUMAN_CORROBORATED then
            ec = 1
        elseif ent.explicitCategory == ns.Constants.CATEGORY_AUTOMATION_ANOMALY then
            ec = 2
        end
        state[pid] = {
            lh = hourIndex,
            hc = ent.distinctHourCount,
            ps = ent.passiveSourceMask or 0,
            ws = ent.whoScans or 0,
            af = ent.anomalyFlags or 0,
            ec = ec,
            tr = ent.tier,
            co = ent.corroboratedInWorld and true or false,
            wo = ent.whoOnly and true or false,
        }
    end

    -- Hydrate rolling cross-session / cross-character pseudonymous entity state from SavedVariables
    function self:HydrateFromDB(nowEpoch)
        self.persistedEntityCount = 0
        self.session.entities = {}
        self.session.entityCount = 0
        self.session.corroboratedInWorld = 0
        self.session.whoOnly = 0
        self.session.categoryCounts = {
            human_corroborated = 0,
            automation_anomaly = 0,
            unknown = 0,
        }
        self.session.tierCounts = {
            human_like = 0,
            likely_human = 0,
            unknown = 0,
            likely_bot_like = 0,
            bot_like = 0,
        }
        self.session.hourEntities = {}

        if not self.db then
            return 0
        end
        local realmBucket = ns.Database.GetOrCreateRealm(
            self.db, self.realmKey, self.realmName, self.faction, nowEpoch or self.session.startedAt or 0
        )
        local state = realmBucket.entityState
        if type(state) ~= "table" then
            return 0
        end

        local C = ns.Constants
        local hydrated = 0
        for pid, rec in pairs(state) do
            if type(pid) == "string" and type(rec) == "table" and self.session.entityCount < self.maxEntities then
                local mask = tonumber(rec.ps) or 0
                local sources, pCount = maskToSources(mask)
                local ws = tonumber(rec.ws) or 0
                if ws > 0 then
                    sources[C.SOURCE_WHO_CENSUS] = true
                end
                local lh = tonumber(rec.lh) or 0
                local explicitCategory = nil
                if rec.ec == 1 then
                    explicitCategory = C.CATEGORY_HUMAN_CORROBORATED
                elseif rec.ec == 2 then
                    explicitCategory = C.CATEGORY_AUTOMATION_ANOMALY
                end
                local ent = {
                    firstSeen = 0,
                    lastSeen = 0,
                    count = math.max(1, ws + pCount),
                    sources = sources,
                    passiveSourceMask = mask,
                    passiveSourceCount = pCount,
                    whoScans = ws,
                    hours = { [lh] = true },
                    distinctHourCount = math.max(1, tonumber(rec.hc) or 1),
                    anomalyFlags = tonumber(rec.af) or 0,
                    explicitCategory = explicitCategory,
                }
                local tier, cat, corroborated, whoOnly = classifyAndResolve(ent, ent.explicitCategory)
                ent.tier = tier
                ent.category = cat
                ent.corroboratedInWorld = corroborated
                ent.whoOnly = whoOnly

                self.session.entities[pid] = ent
                self.session.entityCount = self.session.entityCount + 1
                self.persistedEntityCount = self.persistedEntityCount + 1
                self.session.tierCounts[tier] = (self.session.tierCounts[tier] or 0) + 1
                self.session.categoryCounts[cat] = (self.session.categoryCounts[cat] or 0) + 1
                if corroborated then
                    self.session.corroboratedInWorld = self.session.corroboratedInWorld + 1
                end
                if whoOnly then
                    self.session.whoOnly = self.session.whoOnly + 1
                end

                if lh > 0 then
                    local hMap = self.session.hourEntities[lh]
                    if not hMap then
                        hMap = {}
                        self.session.hourEntities[lh] = hMap
                    end
                    hMap[pid] = { tier = tier, cat = cat, corr = corroborated, whoOnly = whoOnly }
                end
                hydrated = hydrated + 1
            end
        end
        return hydrated
    end

    -- Stage 4: Deduplicate within session & hour (bounded memory) and compute 5-tier behavioral evidence
    function self:Deduplicate(norm)
        local C = ns.Constants
        local pid = norm.pseudoId
        local isNewSessionEntity = false
        local isWho = (norm.source == C.SOURCE_WHO_CENSUS)
        local srcBit = PASSIVE_SOURCE_BITS[norm.source]

        local existing = self.session.entities[pid]
        if not existing then
            if self.session.entityCount < self.maxEntities then
                local initMask = srcBit or 0
                existing = {
                    firstSeen = norm.timestamp,
                    lastSeen = norm.timestamp,
                    count = 1,
                    sources = { [norm.source] = true },
                    passiveSourceMask = initMask,
                    passiveSourceCount = isWho and 0 or 1,
                    whoScans = isWho and 1 or 0,
                    hours = { [norm.hourIndex] = true },
                    distinctHourCount = 1,
                    anomalyFlags = norm.anomalyFlag and 1 or 0,
                    explicitCategory = norm.explicitCategory,
                }
                local tier, cat, corroborated, whoOnly = classifyAndResolve(existing, existing.explicitCategory)
                existing.tier = tier
                existing.category = cat
                existing.corroboratedInWorld = corroborated
                existing.whoOnly = whoOnly

                self.session.entities[pid] = existing
                self.session.entityCount = self.session.entityCount + 1
                self.session.tierCounts[tier] = (self.session.tierCounts[tier] or 0) + 1
                self.session.categoryCounts[cat] = (self.session.categoryCounts[cat] or 0) + 1
                if corroborated then
                    self.session.corroboratedInWorld = self.session.corroboratedInWorld + 1
                end
                if whoOnly then
                    self.session.whoOnly = self.session.whoOnly + 1
                end
                persistEntity(pid, existing, norm.hourIndex)
                isNewSessionEntity = true
            end
        else
            local oldTier = existing.tier
            local oldCat = existing.category
            local oldCorr = existing.corroboratedInWorld
            local oldWhoOnly = existing.whoOnly

            existing.lastSeen = norm.timestamp
            existing.count = existing.count + 1
            if not existing.sources[norm.source] then
                existing.sources[norm.source] = true
                if not isWho then
                    existing.passiveSourceCount = existing.passiveSourceCount + 1
                end
            end
            if srcBit then
                existing.passiveSourceMask = addBit(existing.passiveSourceMask, srcBit)
            end
            if isWho then
                existing.whoScans = existing.whoScans + 1
            end
            if not existing.hours[norm.hourIndex] then
                existing.hours[norm.hourIndex] = true
                existing.distinctHourCount = existing.distinctHourCount + 1
            end
            if norm.anomalyFlag then
                existing.anomalyFlags = existing.anomalyFlags + 1
            end
            if norm.explicitCategory and not existing.explicitCategory then
                existing.explicitCategory = norm.explicitCategory
            end

            local newTier, newCat, newCorr, newWhoOnly = classifyAndResolve(existing, existing.explicitCategory)
            if newTier ~= oldTier then
                self.session.tierCounts[oldTier] = math.max(0, (self.session.tierCounts[oldTier] or 1) - 1)
                self.session.tierCounts[newTier] = (self.session.tierCounts[newTier] or 0) + 1
                existing.tier = newTier
            end
            if newCat ~= oldCat then
                self.session.categoryCounts[oldCat] = math.max(0, (self.session.categoryCounts[oldCat] or 1) - 1)
                self.session.categoryCounts[newCat] = (self.session.categoryCounts[newCat] or 0) + 1
                existing.category = newCat
            end
            if newCorr ~= oldCorr then
                self.session.corroboratedInWorld = math.max(0, self.session.corroboratedInWorld + (newCorr and 1 or -1))
                existing.corroboratedInWorld = newCorr
            end
            if newWhoOnly ~= oldWhoOnly then
                self.session.whoOnly = math.max(0, self.session.whoOnly + (newWhoOnly and 1 or -1))
                existing.whoOnly = newWhoOnly
            end
            persistEntity(pid, existing, norm.hourIndex)
        end

        local curTier = existing and existing.tier or C.TIER_UNKNOWN
        local curCat = existing and existing.category or C.CATEGORY_UNKNOWN
        local curCorr = existing and existing.corroboratedInWorld or false
        local curWhoOnly = existing and existing.whoOnly or false

        local hMap = self.session.hourEntities[norm.hourIndex]
        if not hMap then
            hMap = {}
            self.session.hourEntities[norm.hourIndex] = hMap
        end
        local prevHourRec = hMap[pid]
        local isNewHourEntity = (prevHourRec == nil)
        local hourDelta = {
            tierFrom = nil,
            tierTo = curTier,
            catFrom = nil,
            catTo = curCat,
            corrDelta = 0,
            whoOnlyDelta = 0,
        }
        if isNewHourEntity then
            hMap[pid] = { tier = curTier, cat = curCat, corr = curCorr, whoOnly = curWhoOnly }
            hourDelta.corrDelta = curCorr and 1 or 0
            hourDelta.whoOnlyDelta = curWhoOnly and 1 or 0
        else
            if prevHourRec.tier ~= curTier then
                hourDelta.tierFrom = prevHourRec.tier
                prevHourRec.tier = curTier
            end
            if prevHourRec.cat ~= curCat then
                hourDelta.catFrom = prevHourRec.cat
                prevHourRec.cat = curCat
            end
            if prevHourRec.corr ~= curCorr then
                hourDelta.corrDelta = curCorr and 1 or -1
                prevHourRec.corr = curCorr
            end
            if prevHourRec.whoOnly ~= curWhoOnly then
                hourDelta.whoOnlyDelta = curWhoOnly and 1 or -1
                prevHourRec.whoOnly = curWhoOnly
            end
        end

        return {
            isNewSessionEntity = isNewSessionEntity,
            isNewHourEntity = isNewHourEntity,
            hourDelta = hourDelta,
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
        ns.Database.EnsureHourBucketFields(hourBucket)
        hourBucket.observations = (hourBucket.observations or 0) + 1
        hourBucket.bySource[norm.source] = (hourBucket.bySource[norm.source] or 0) + 1

        local hd = dedup.hourDelta
        if dedup.isNewHourEntity then
            hourBucket.uniqueCount = (hourBucket.uniqueCount or 0) + 1
            hourBucket.categories[hd.catTo] = (hourBucket.categories[hd.catTo] or 0) + 1
            hourBucket.tiers[hd.tierTo] = (hourBucket.tiers[hd.tierTo] or 0) + 1
        else
            if hd.catFrom then
                hourBucket.categories[hd.catFrom] = math.max(0, (hourBucket.categories[hd.catFrom] or 1) - 1)
                hourBucket.categories[hd.catTo] = (hourBucket.categories[hd.catTo] or 0) + 1
            end
            if hd.tierFrom then
                hourBucket.tiers[hd.tierFrom] = math.max(0, (hourBucket.tiers[hd.tierFrom] or 1) - 1)
                hourBucket.tiers[hd.tierTo] = (hourBucket.tiers[hd.tierTo] or 0) + 1
            end
        end
        if hd.corrDelta ~= 0 then
            hourBucket.corroboratedInWorld = math.max(0, (hourBucket.corroboratedInWorld or 0) + hd.corrDelta)
        end
        if hd.whoOnlyDelta ~= 0 then
            hourBucket.whoOnly = math.max(0, (hourBucket.whoOnly or 0) + hd.whoOnlyDelta)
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
        self.persistedEntityCount = 0
        self.session = {
            startedAt = tonumber(startedAt) or 0,
            totalObservations = 0,
            rejectedObservations = 0,
            entities = {},
            entityCount = 0,
            corroboratedInWorld = 0,
            whoOnly = 0,
            categoryCounts = {
                human_corroborated = 0,
                automation_anomaly = 0,
                unknown = 0,
            },
            tierCounts = {
                human_like = 0,
                likely_human = 0,
                unknown = 0,
                likely_bot_like = 0,
                bot_like = 0,
            },
            hourEntities = {},
            bySource = {},
        }
    end

    self.persistedEntityCount = 0
    if self.db then
        self:HydrateFromDB(opts.startedAt)
    end

    return self
end
