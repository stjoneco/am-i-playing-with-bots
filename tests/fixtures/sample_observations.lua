-- tests/fixtures/sample_observations.lua
-- Reusable synthetic observations for unit and integration tests (Lua 5.1)

return {
    baseEpoch = 1798220000,
    validPassive = {
        { source = "world_encounter", rawId = "0x00000000000000A1", timestamp = 1798220010, category = "unknown", zone = "Shrine of Seven Stars" },
        { source = "combat_log",      rawId = "0x00000000000000A1", timestamp = 1798220025, category = "unknown", zone = "Shrine of Seven Stars" },
        { source = "public_chat",     rawId = "PlayerAlpha-Stormstout", timestamp = 1798220040, category = "human_corroborated", zone = "Shrine of Seven Stars" },
        { source = "world_encounter", rawId = "0x00000000000000B2", timestamp = 1798220055, category = "automation_anomaly", zone = "Jade Forest" },
    },
    invalidObs = {
        "not-a-table",
        { source = "unknown_source", rawId = "abc", timestamp = 1798220010 },
        { source = "combat_log", rawId = "", timestamp = 1798220010 },
        { source = "combat_log", rawId = "abc", timestamp = -5 },
    },
}
