local Rings = {}

function Rings.new(mq, options)
    local self = {status = 'Waiting for a waystone hint.'}

    function self:hint(line)
        if not options.enabled() then return end
        self.hintZone = options.zone()
        self.followLink = nil
        self.status = 'Waystone hint detected.'
        if not mq.ExtractLinks or not mq.ExecuteTextLink then return end
        local ok, links = pcall(mq.ExtractLinks, line)
        if not ok or not links then return end
        for _, link in ipairs(links) do
            if tostring(link.text):lower():gsub('[%[%]]', '') == 'follow the hum'
                and mq.LinkTypes and link.type == mq.LinkTypes.Dialog then
                self.followLink = link
                return
            end
        end
    end

    function self:savePosition()
        local zone = options.zone()
        if not zone then return end
        local x, y, z = options.position()
        if not x or not y or not z then return end
        options.positions()[zone] = {x = x, y = y, z = z}
        options.dirty()
        self.status = 'Saved this ring location.'
    end

    function self:removePosition(zone)
        if not zone or not options.positions()[zone] then return false end
        options.positions()[zone] = nil
        options.dirty()
        self.status = 'Removed saved ring for ' .. zone .. '.'
        return true
    end

    function self:goToSavedRing()
        local zone = options.zone()
        if not zone then self.status = 'Current zone unavailable.'; return false end
        local point = options.positions()[zone]
        if type(point) ~= 'table' or not tonumber(point.x) or not tonumber(point.y) or not tonumber(point.z) then
            self.status = 'No saved ring position in ' .. zone .. '.'
            return false
        end
        if not options.canMove() then
            self.status = 'Cannot start MQ2Nav right now (busy, non-Manual mode, or in combat).'
            return false
        end
        local route = {}
        self.ringRoute = route
        self.status = 'Navigating to saved ring in ' .. zone .. '.'
        local started, reason = options.navigate(point, function()
            return self.ringRoute == route and options.enabled() and zone == options.zone() and options.canContinue()
        end, function(arrived, finishReason)
            if self.ringRoute ~= route then return end
            self.ringRoute = nil
            self.status = arrived and 'Reached the saved ring.' or (finishReason or 'Could not reach the ring.')
        end)
        if started == false and self.ringRoute == route then
            self.ringRoute = nil
            self.status = reason or 'Could not start MQ2Nav.'
            return false
        end
        return true
    end

    function self:startTour(input)
        local queue, seen = {}, {}
        for zone in input:lower():gmatch('[^,%s]+') do
            if not zone:match('^[a-z][a-z0-9_]*$') then
                self.status = 'Use zone short names separated by commas or spaces.'
                return
            end
            if not seen[zone] then queue[#queue + 1], seen[zone] = zone, true end
        end
        if #queue == 0 then return end
        if not options.hasTravel() then self.status = 'Load MQ2EasyFind to run a tour.'; return end
        self.tour = queue
    end

    function self:stopTour(reason)
        if self.travelTarget then mq.cmd('/travelto stop') end
        self.tour, self.travelTarget, self.travelUntil = nil, nil, nil
        self.hintZone, self.followLink, self.arrivedAt, self.ringRoute = nil, nil, nil, nil
        if reason then self.status = reason end
    end

    function self:pulse()
        if not options.enabled() then
            if self.tour or self.ringRoute or self.hintZone then self:stopTour('Waystones disabled.') end
            return
        end
        local zone = options.zone()
        local destination = self.tour and self.tour[1]
        if destination and destination ~= zone then
            if self.travelTarget then
                if not options.canContinue() or mq.gettime() >= self.travelUntil then
                    self:stopTour('Tour travel interrupted or timed out.')
                end
            elseif options.canMove() then
                self.travelTarget, self.travelUntil = destination, mq.gettime() + 300000
                self.status = 'Traveling to ' .. destination .. '.'
                mq.cmd('/travelto ' .. destination)
            end
            return
        end
        if self.travelTarget then
            self.travelTarget = nil
            self.arrivedAt = mq.gettime()
        end
        if destination and self.hintZone ~= zone and self.arrivedAt and not self.ringRoute
            and mq.gettime() - self.arrivedAt >= 5000 then
            self:stopTour('No waystone hint received here. Check this zone before continuing.')
            return
        end
        if not zone or self.hintZone ~= zone or not options.canMove() then return end
        if self.followLink then
            pcall(mq.ExecuteTextLink, self.followLink)
            self.followLink = nil
        end
        local point = options.positions()[zone]
        if type(point) ~= 'table' or not tonumber(point.x) or not tonumber(point.y) or not tonumber(point.z) then
            self.status = 'Ring location needed. Follow the map trail and save your position at the ring.'
            return
        end
        self.hintZone = nil
        local route = {}
        self.ringRoute = route
        self.status = 'Navigating to the waystone.'
        local started, reason = options.navigate(point, function()
            return self.ringRoute == route and options.enabled() and zone == options.zone() and options.canContinue()
        end, function(arrived, reason)
            if self.ringRoute ~= route then return end
            self.ringRoute = nil
            if self.tour and self.tour[1] == zone then
                if not arrived then self:stopTour(reason or 'Could not reach the ring.'); return end
                table.remove(self.tour, 1)
                self.arrivedAt = nil
                if #self.tour == 0 then self:stopTour('Tour reached the last ring.'); return end
            end
            self.status = arrived and 'Reached the ring. Check chat for the unlock.' or (reason or 'Could not reach the ring.')
        end)
        if started == false and self.ringRoute == route then
            self.ringRoute = nil
            self:stopTour(reason or 'Could not start MQ2Nav.')
        end
    end

    return self
end

return Rings
