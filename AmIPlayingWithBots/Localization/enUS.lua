-- Localization/enUS.lua
-- Plain-English UI copy for Am I Playing With Bots? (WoW 5.4.8, Lua 5.1)

local _, ns = ...

ns.L = {
    ADDON_TITLE = "Am I Playing With Bots?",
    ADDON_SHORT = "AIPWB",

    DISCLAIMER_BANNER = "Client-side observation only. Not ground truth. Not affiliated with Blizzard or any server.",
    NON_IDENTIFIABLE_NOTICE = "Insufficient evidence to estimate the human-controlled population reliably.",
    PROJECTION_DISCLAIMER = "Experimental client-side signal projection—not server ground truth.",

    STATUS_PASSIVE_RUNNING = "Passive observation: ACTIVE (default)",
    STATUS_PASSIVE_PAUSED = "Passive observation: PAUSED",
    STATUS_WHO_DISABLED = "Active /who census: DISABLED (policy-gated default)",
    STATUS_WHO_OPTIN_WARNING = "WARNING: Active /who queries are disabled by default because server policies may restrict automated /who scans. This addon is NOT ban-proof. Check your server rules first. To opt in, run: /aipwb census optin confirm",
    STATUS_WHO_OPTIN_DONE = "Active /who census ENABLED by explicit user opt-in. Run '/aipwb census start' to begin or '/aipwb census stop' anytime.",
    STATUS_WHO_DISABLED_DONE = "Active /who census DISABLED.",
    STATUS_WHO_NEED_OPTIN = "Active /who census is disabled. Run '/aipwb census optin' to review the server-policy warning first.",
    STATUS_WHO_STARTED = "Conservative /who census started. Use '/aipwb census pause' or '/aipwb census stop' anytime.",
    STATUS_WHO_PAUSED = "Active /who census paused.",
    STATUS_WHO_RESUMED = "Active /who census resumed.",
    STATUS_WHO_STOPPED = "Active /who census stopped.",

    OPTIN_MODAL_TITLE = "Confirm Active /who Census Opt-In",
    OPTIN_MODAL_TEXT = "Active /who census is disabled by default.\nServer policies may restrict automated /who scans.\nThis addon is NOT ban-proof.\n\nConfirm you accept this risk and want to enable & start conservative /who queries?",
    WIPE_MODAL_TITLE = "Confirm Permanent Data Wipe",
    WIPE_MODAL_TEXT = "This will permanently delete all saved observations,\nhourly history, and rotate your local pseudonym salt.\n\nThis action cannot be undone. Proceed?",

    BTN_START_WHO = "Start /who",
    BTN_STOP_WHO = "Stop /who",
    BTN_TOGGLE_PASSIVE = "Pause Passive",
    BTN_RESUME_PASSIVE = "Resume Passive",
    BTN_EXPORT = "Export JSON",
    BTN_COMPARE = "Compare",
    BTN_CLEAR = "Clear",
    BTN_REFRESH = "Refresh",
    BTN_WIPE = "Wipe Data",
    BTN_CONFIRM = "Confirm",
    BTN_CANCEL = "Cancel",
    BTN_CLOSE = "Close",

    CMD_HELP_HEADER = "Am I Playing With Bots? — Commands:",
    CMD_HELP_OPEN = "  /aipwb — Toggle dashboard window",
    CMD_HELP_START = "  /aipwb start — Resume passive observation",
    CMD_HELP_STOP = "  /aipwb stop — Pause passive observation and stop any /who scan",
    CMD_HELP_STATUS = "  /aipwb status — Print current session & build summary",
    CMD_HELP_HISTORY = "  /aipwb history — Print multi-hour historical summary & data quality",
    CMD_HELP_BOUNDS = "  /aipwb bounds — Print Manski observed-sample bounds & sensitivity range",
    CMD_HELP_EXPORT = "  /aipwb export — Open copyable privacy-safe aggregate JSON (no character names)",
    CMD_HELP_CENSUS = "  /aipwb census [optin|optin confirm|disable|start|pause|resume|stop|status|interval <sec>]",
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
