-- Presses CONTINUE on RatQuest's mythic finish screen. The RatQuest client add-on draws it,
-- so MacroQuest cannot see it: this sends real Windows clicks to the button's known spots.
local Finish = {}

-- Button height as a fraction of the window: with the Sigil panel, then without it.
-- The lower spot goes first, so the second click covers the shorter screen.
local SPOTS = {0.806, 0.525}
-- Wait after the reward message, then between attempts (the reel and Sigil roll animate).
local DELAYS = {4000, 6000, 8000}

local function windowsDriver(mq)
    local ffi = require('ffi')
    pcall(ffi.cdef, [[
        typedef struct { long left; long top; long right; long bottom; } DBT_RECT;
        typedef struct { long x; long y; } DBT_POINT;
        void* FindWindowExA(void* parent, void* after, const char* class, const char* title);
        void* GetForegroundWindow(void);
        unsigned long GetWindowThreadProcessId(void* window, unsigned long* pid);
        unsigned long GetCurrentProcessId(void);
        int GetClientRect(void* window, DBT_RECT* rect);
        int ClientToScreen(void* window, DBT_POINT* point);
        int GetCursorPos(DBT_POINT* point);
        int SetCursorPos(int x, int y);
        int PostMessageA(void* window, unsigned int message, uintptr_t wparam, intptr_t lparam);
    ]])
    local user32 = ffi.load('user32')
    local driver = {}

    local function ownWindow()
        local window = user32.GetForegroundWindow()
        if window == nil then return nil end
        local pid = ffi.new('unsigned long[1]')
        user32.GetWindowThreadProcessId(window, pid)
        if pid[0] == ffi.C.GetCurrentProcessId() then return window end
    end

    function driver.ready()
        return ownWindow() ~= nil
    end

    -- Moves the cursor to the spot, clicks, and puts the cursor back.
    function driver.click(fraction)
        local window = ownWindow()
        if not window then return false end
        local rect = ffi.new('DBT_RECT')
        user32.GetClientRect(window, rect)
        local x = math.floor(tonumber(rect.right) * 0.5)
        local y = math.floor(tonumber(rect.bottom) * fraction)
        local old, point = ffi.new('DBT_POINT'), ffi.new('DBT_POINT', x, y)
        local restore = user32.GetCursorPos(old) ~= 0
        user32.ClientToScreen(window, point)
        user32.SetCursorPos(point.x, point.y)
        local at = y * 65536 + x
        user32.PostMessageA(window, 0x200, 0, at)
        mq.delay(200)
        user32.PostMessageA(window, 0x201, 1, at)
        mq.delay(150)
        user32.PostMessageA(window, 0x202, 0, at)
        mq.delay(150)
        if restore then user32.SetCursorPos(old.x, old.y) end
        return true
    end

    return driver
end

function Finish.new(mq, options, driver)
    local self = {pending = nil}

    function self:arm()
        local now = mq.gettime()
        self.pending = {at = now + DELAYS[1], attempt = 1, expires = now + 600000}
    end

    -- An item on the cursor could be dropped by a click that lands in the game world.
    local function holdingItem()
        local ok, id = pcall(function() return mq.TLO.Cursor.ID() end)
        return ok and (tonumber(id) or 0) > 0
    end

    function self:pulse()
        local pending = self.pending
        if not pending then return end
        local now = mq.gettime()
        if now >= pending.expires then
            self.pending = nil
            options.message('warn', 'Gave up on the Mythic finish screen. Click CONTINUE yourself.')
            return
        end
        if now < pending.at then return end
        if options.busy() or holdingItem() then
            pending.at = now + 2000
            return
        end
        if not driver then
            local ok, result = pcall(windowsDriver, mq)
            if not ok then
                self.pending = nil
                options.message('warn', 'Cannot press CONTINUE: ' .. tostring(result))
                return
            end
            driver = result
        end
        if not driver.ready() then
            if not pending.warned then
                pending.warned = true
                options.message('warn', 'Bring EverQuest to the front so DroidBot can press CONTINUE.')
            end
            pending.at = now + 2000
            return
        end
        for index, fraction in ipairs(SPOTS) do
            if index > 1 then mq.delay(700) end
            if holdingItem() or not driver.click(fraction) then break end
        end
        pending.attempt = pending.attempt + 1
        if DELAYS[pending.attempt] then
            pending.at = mq.gettime() + DELAYS[pending.attempt]
        else
            self.pending = nil
        end
    end

    return self
end

return Finish
