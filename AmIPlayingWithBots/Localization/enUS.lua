-- Localization/enUS.lua
-- Plain-English UI copy for Am I Playing With Bots? (WoW 5.4.8, Lua 5.1)

local _, ns = ...

ns.L = {
    ADDON_TITLE = "Am I Playing With Bots?",
    ADDON_SHORT = "AIPWB",

    DISCLAIMER_BANNER = "Client-side observation only. Not ground truth. Not affiliated with Blizzard or any server.",
    NON_IDENTIFIABLE_NOTICE = "Insufficient evidence to estimate the human-controlled population reliably.",

    STATUS_PASSIVE_RUNNING = "Passive observation: ACTIVE (default)",
    STATUS_PASSIVE_PAUSED = "Passive observation: PAUSED",
    STATUS_WHO_DISABLED = "Active /who census: DISABLED (policy-gated default)",
    STATUS_WHO_NOT_IMPLEMENTED = "Active /who census: Not enabled in Milestone 1 foundation",

    BTN_TOGGLE_PASSIVE = "Pause / Resume",
    BTN_REFRESH = "Refresh",
    BTN_WIPE = "Wipe Data",
    BTN_CLOSE = "Close",

    CMD_HELP_HEADER = "Am I Playing With Bots? — Commands:",
    CMD_HELP_OPEN = "  /aipwb — Toggle dashboard window",
    CMD_HELP_START = "  /aipwb start — Resume passive observation",
    CMD_HELP_STOP = "  /aipwb stop — Pause passive observation",
    CMD_HELP_STATUS = "  /aipwb status — Print current session & build summary",
    CMD_HELP_DEBUG = "  /aipwb debug — Toggle diagnostic debug logging",
    CMD_HELP_WIPE = "  /aipwb wipe confirm — Permanently delete all saved data & rotate salt",
    CMD_HELP_HELP = "  /aipwb help — Show this help message",

    MSG_STARTED = "Passive observation resumed.",
    MSG_STOPPED = "Passive observation paused.",
    MSG_DEBUG_ON = "Diagnostic debug logging ENABLED.",
    MSG_DEBUG_OFF = "Diagnostic debug logging DISABLED.",
    MSG_WIPE_PROMPT = "To permanently delete all saved data and rotate the local salt, run: /aipwb wipe confirm",
    MSG_WIPE_DONE = "All saved data deleted and local pseudonymization salt rotated.",
    MSG_DB_RECOVERED = "SavedVariables appeared corrupted or incompatible; backed up and reset to clean defaults.",
    MSG_UNKNOWN_CMD = "Unknown command. Type /aipwb help for usage.",
}
