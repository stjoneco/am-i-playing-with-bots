-- Collectors/PassiveBase.lua
-- Passive collector registry & lifecycle controller (default active mode).
-- Concrete passive collectors (CLEU, chat aggregates, guild, group/BG, AH) are added in Milestone 3.

local _, ns = ...

local PassiveBase = {}
ns.PassiveBase = PassiveBase

local pairs = pairs

function PassiveBase.New(opts)
    opts = opts or {}
    local self = {
        enabled = opts.enabled ~= false,
        pipeline = opts.pipeline,
        logger = opts.logger,
        collectors = {},
    }

    function self:Register(name, collector)
        self.collectors[name] = collector
    end

    function self:SetEnabled(enabled)
        self.enabled = enabled == true
        for _, col in pairs(self.collectors) do
            if type(col.SetEnabled) == "function" then
                col:SetEnabled(self.enabled)
            end
        end
    end

    function self:IsEnabled()
        return self.enabled
    end

    function self:DispatchEvent(event, ...)
        if not self.enabled then
            return 0
        end
        local handled = 0
        for _, col in pairs(self.collectors) do
            if type(col.OnEvent) == "function" then
                col:OnEvent(event, ...)
                handled = handled + 1
            end
        end
        return handled
    end

    return self
end
