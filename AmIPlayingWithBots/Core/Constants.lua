-- Core/Constants.lua
-- Immutable constants and hard-constraint defaults (Lua 5.1)

local _, ns = ...

ns.Constants = {
    ADDON_NAME = "AmIPlayingWithBots",
    ADDON_VERSION = "0.1.0-alpha.2",
    SCHEMA_VERSION = 2,
    TARGET_INTERFACE = 50400,
    TARGET_CLIENT_VERSION = "5.4.8",

    -- Privacy & retention defaults
    DEFAULT_RETENTION_DAYS = 30,
    MAX_LOG_ENTRIES = 200,
    MAX_SESSION_ENTITIES = 10000,
    MAX_PERSISTED_ENTITIES = 5000,
    ENTITY_STATE_TTL_HOURS = 48,

    -- Policy-gated active /who defaults (disabled by default per Gate B)
    DEFAULT_ACTIVE_WHO_ENABLED = false,
    DEFAULT_WHO_INTERVAL_SEC = 10,
    MIN_WHO_INTERVAL_SEC = 5,
    WHO_SERVER_CAP_STANDARD = 49,
    WHO_CLIENT_CAP_548 = 50,

    -- Legacy 3-bucket categories (retained for Manski bounds compatibility; never drop UNKNOWN)
    CATEGORY_HUMAN_CORROBORATED = "human_corroborated",
    CATEGORY_AUTOMATION_ANOMALY = "automation_anomaly",
    CATEGORY_UNKNOWN = "unknown",

    -- 5-tier transparent behavioral evidence tiers (ADR-008; never drop UNKNOWN)
    TIER_HUMAN_LIKE = "human_like",
    TIER_LIKELY_HUMAN = "likely_human",
    TIER_UNKNOWN = "unknown",
    TIER_LIKELY_BOT_LIKE = "likely_bot_like",
    TIER_BOT_LIKE = "bot_like",
    EVIDENCE_TIER_ORDER = {
        "human_like",
        "likely_human",
        "unknown",
        "likely_bot_like",
        "bot_like",
    },

    -- Allowed passive observation sources
    SOURCE_WORLD_ENCOUNTER = "world_encounter",
    SOURCE_COMBAT_LOG = "combat_log",
    SOURCE_PUBLIC_CHAT = "public_chat",
    SOURCE_GUILD_ROSTER = "guild_roster",
    SOURCE_GROUP_ACTIVITY = "group_activity",
    SOURCE_AUCTION_HOUSE = "auction_house",
    SOURCE_WHO_CENSUS = "who_census",

    -- Pipeline stage names
    PIPELINE_STAGES = {
        "observation",
        "validation",
        "normalization",
        "deduplication",
        "storage",
        "aggregation",
        "analysis",
        "presentation",
    },
}
