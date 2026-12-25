-- Census/Stub.lua
-- Policy-gated /who census interface placeholder for Milestone 1.
-- Full conservative /who scheduler is implemented in Milestone 2 (Gate B: disabled by default).

local _, ns = ...

local Census = {}
ns.Census = Census

function Census.New(opts)
    opts = opts or {}
    local self = {
        enabled = false, -- Hard Gate B default
        optInConfirmed = false,
        running = false,
        logger = opts.logger,
    }

    function self:IsEnabled()
        return self.enabled and self.optInConfirmed
    end

    function self:IsRunning()
        return self.running
    end

    function self:GetStatusText()
        if not self:IsEnabled() then
            return ns.L and ns.L.STATUS_WHO_DISABLED or "Active /who census: DISABLED"
        end
        return ns.L and ns.L.STATUS_WHO_NOT_IMPLEMENTED or "Active /who census: idle"
    end

    function self:Stop()
        self.running = false
    end

    return self
end
