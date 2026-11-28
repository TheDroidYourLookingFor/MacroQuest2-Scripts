local Expedition = {}

local function read(fn)
    local ok, value = pcall(fn)
    if ok then return value end
end

function Expedition.tryTravel(mq, window, trip)
    if not trip.needsEcho or trip.expeditionTried then return false end
    if read(function() return window.Open() end) ~= true
        or read(function() return window.Child('MyExpeditionButton').Enabled() end) ~= true
        or read(function() return window.Child('GroupCheckbox').Checked() end) ~= false
        or read(function() return window.Child('AutoAcceptCheckbox').Checked() end) ~= true then
        return false
    end
    trip.expeditionTried = true
    mq.cmd('/notify WaypointsWnd MyExpeditionButton leftmouseup')
    return true
end

return Expedition
