-- Core/Logger.lua
-- Bounded in-memory diagnostic ring buffer & optional chat output (Lua 5.1)

local _, ns = ...

local Logger = {}
ns.Logger = Logger

local tinsert = table.insert
local tremove = table.remove
local format = string.format

function Logger.New(opts)
    opts = opts or {}
    local maxEntries = opts.maxEntries or (ns.Constants and ns.Constants.MAX_LOG_ENTRIES) or 200
    local self = {
        entries = {},
        maxEntries = maxEntries,
        debugEnabled = opts.debugEnabled == true,
        printer = opts.printer,
        clock = opts.clock or function() return 0 end,
    }

    function self:SetDebug(enabled)
        self.debugEnabled = enabled == true
    end

    function self:IsDebug()
        return self.debugEnabled
    end

    function self:SetPrinter(fn)
        self.printer = fn
    end

    function self:Log(level, message)
        local entry = {
            ts = self.clock(),
            level = level or "INFO",
            msg = tostring(message or ""),
        }
        tinsert(self.entries, entry)
        if #self.entries > self.maxEntries then
            tremove(self.entries, 1)
        end
        if self.printer and (level == "ERROR" or level == "WARN" or self.debugEnabled) then
            self.printer(format("[%s][%s] %s", ns.L and ns.L.ADDON_SHORT or "AIPWB", entry.level, entry.msg))
        end
        return entry
    end

    function self:Info(msg)
        return self:Log("INFO", msg)
    end

    function self:Warn(msg)
        return self:Log("WARN", msg)
    end

    function self:Error(msg)
        return self:Log("ERROR", msg)
    end

    function self:Debug(msg)
        if not self.debugEnabled then
            return nil
        end
        return self:Log("DEBUG", msg)
    end

    function self:GetEntries()
        return self.entries
    end

    function self:Clear()
        self.entries = {}
    end

    return self
end
