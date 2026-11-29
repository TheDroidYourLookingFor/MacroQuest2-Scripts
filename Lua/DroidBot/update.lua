-- Pure-Lua Windows HTTPS & Git blob updater via LuaJIT FFI (WinHTTP + BCrypt + Win32).
-- No PowerShell, cmd.exe, curl, or external processes.
local updater = {}
local okFfi, ffi = pcall(require, 'ffi')
local native

if okFfi and ffi.os == 'Windows' then
    pcall(ffi.cdef, [[
        int __stdcall MultiByteToWideChar(uint32_t, uint32_t, const char*, int, uint16_t*, int);
        void* __stdcall WinHttpOpen(const uint16_t*, uint32_t, const uint16_t*, const uint16_t*, uint32_t);
        void* __stdcall WinHttpConnect(void*, const uint16_t*, uint16_t, uint32_t);
        void* __stdcall WinHttpOpenRequest(void*, const uint16_t*, const uint16_t*, const uint16_t*, const uint16_t*, const void*, uint32_t);
        int __stdcall WinHttpSetTimeouts(void*, int, int, int, int);
        int __stdcall WinHttpSendRequest(void*, const uint16_t*, uint32_t, void*, uint32_t, uint32_t, uintptr_t);
        int __stdcall WinHttpReceiveResponse(void*, void*);
        int __stdcall WinHttpQueryHeaders(void*, uint32_t, const uint16_t*, void*, uint32_t*, uint32_t*);
        int __stdcall WinHttpReadData(void*, void*, uint32_t, uint32_t*);
        int __stdcall WinHttpCloseHandle(void*);
        int32_t __stdcall BCryptOpenAlgorithmProvider(void**, const uint16_t*, const uint16_t*, uint32_t);
        int32_t __stdcall BCryptHash(void*, void*, uint32_t, const char*, uint32_t, uint8_t*, uint32_t);
        int32_t __stdcall BCryptCloseAlgorithmProvider(void*, uint32_t);
        void* __stdcall CreateFileW(const uint16_t*, uint32_t, uint32_t, void*, uint32_t, uint32_t, void*);
        int __stdcall CloseHandle(void*);
        int __stdcall MoveFileExW(const uint16_t*, const uint16_t*, uint32_t);
        int __stdcall DeleteFileW(const uint16_t*);
    ]])
    local okHttp, winhttp = pcall(ffi.load, 'winhttp')
    local okHash, bcrypt = pcall(ffi.load, 'bcrypt')
    if okHttp then
        native = {http = winhttp, hash = okHash and bcrypt or nil, files = ffi.C}
    end
end

local REPO = 'TheDroidYourLookingFor/MacroQuest2-Scripts'
local API_HEADERS = 'Accept: application/vnd.github+json\r\nX-GitHub-Api-Version: 2022-11-28\r\n'

local function safeReadTlo(fn, fallback)
    local callOk, value = pcall(fn)
    if callOk then return value end
    return fallback
end

local function wide(value)
    value = tostring(value or '')
    if native and native.files then
        local needed = native.files.MultiByteToWideChar(65001, 0, value, -1, nil, 0)
        if needed > 0 then
            local buf = ffi.new('uint16_t[?]', needed)
            native.files.MultiByteToWideChar(65001, 0, value, -1, buf, needed)
            return buf
        end
    end
    local fallback = ffi.new('uint16_t[?]', #value + 1)
    for i = 1, #value do fallback[i - 1] = value:byte(i) end
    return fallback
end

-- Pure-Lua SHA-1 fallback for offline CLI test runners without LuaJIT FFI/BCrypt.
local sha1Fallback
local function ensureSha1Fallback()
    if sha1Fallback then return sha1Fallback end
    local band, bor, bxor, bnot, rol32
    local okBit, bit = pcall(require, 'bit')
    if okBit and bit then
        band, bor, bxor, bnot, rol32 = bit.band, bit.bor, bit.bxor, bit.bnot, bit.rol
    else
        local loader = loadstring or load
        local ops = assert(loader([[
            return
                function(a, b) return (a & b) & 0xffffffff end,
                function(a, b) return (a | b) & 0xffffffff end,
                function(a, b) return (a ~ b) & 0xffffffff end,
                function(a) return (~a) & 0xffffffff end,
                function(x, n) x = x & 0xffffffff; return ((x << n) | (x >> (32 - n))) & 0xffffffff end
        ]]))
        band, bor, bxor, bnot, rol32 = ops()
    end
    sha1Fallback = function(msg)
        local len = #msg
        local bitLen = len * 8
        local hi = math.floor(bitLen / 4294967296)
        local lo = bitLen % 4294967296
        local padLen = (56 - ((len + 1) % 64)) % 64
        local tail = string.char(
            math.floor(hi / 16777216) % 256, math.floor(hi / 65536) % 256, math.floor(hi / 256) % 256, hi % 256,
            math.floor(lo / 16777216) % 256, math.floor(lo / 65536) % 256, math.floor(lo / 256) % 256, lo % 256
        )
        local data = msg .. '\128' .. string.rep('\0', padLen) .. tail
        local h0, h1, h2, h3, h4 = 0x67452301, 0xEFCDAB89, 0x98BADCFE, 0x10325476, 0xC3D2E1F0
        local w = {}
        for offset = 1, #data, 64 do
            for i = 0, 15 do
                local p = offset + i * 4
                local b1, b2, b3, b4 = data:byte(p, p + 3)
                w[i] = ((b1 * 256 + b2) * 256 + b3) * 256 + b4
            end
            for i = 16, 79 do
                w[i] = rol32(bxor(bxor(w[i - 3], w[i - 8]), bxor(w[i - 14], w[i - 16])), 1)
            end
            local a, b, c, d, e = h0, h1, h2, h3, h4
            for i = 0, 79 do
                local f, k
                if i < 20 then
                    f = bor(band(b, c), band(bnot(b), d))
                    k = 0x5A827999
                elseif i < 40 then
                    f = bxor(b, bxor(c, d))
                    k = 0x6ED9EBA1
                elseif i < 60 then
                    f = bor(bor(band(b, c), band(b, d)), band(c, d))
                    k = 0x8F1BBCDC
                else
                    f = bxor(b, bxor(c, d))
                    k = 0xCA62C1D6
                end
                local temp = (rol32(a, 5) % 4294967296 + f % 4294967296 + e + k + (w[i] % 4294967296)) % 4294967296
                e, d, c, b, a = d, c, rol32(b, 30) % 4294967296, a, temp
            end
            h0 = (h0 + a) % 4294967296
            h1 = (h1 + b) % 4294967296
            h2 = (h2 + c) % 4294967296
            h3 = (h3 + d) % 4294967296
            h4 = (h4 + e) % 4294967296
        end
        local function hex32(v)
            return string.format('%04x%04x', math.floor(v / 65536), v % 65536)
        end
        return hex32(h0) .. hex32(h1) .. hex32(h2) .. hex32(h3) .. hex32(h4)
    end
    return sha1Fallback
end

-- In MacroQuest (LuaJIT FFI), use native Windows BCryptHash (<0.5ms for 1.5 MB, zero Lua instruction hook yields).
function updater.blobHash(bytes)
    bytes = tostring(bytes or '')
    local blob = 'blob ' .. #bytes .. '\0' .. bytes
    if native and native.hash then
        local hash = native.hash
        local alg, digest = ffi.new('void*[1]'), ffi.new('uint8_t[20]')
        if hash.BCryptOpenAlgorithmProvider(alg, wide('SHA1'), nil, 0) == 0 then
            local status = hash.BCryptHash(alg[0], nil, 0, blob, #blob, digest, 20)
            hash.BCryptCloseAlgorithmProvider(alg[0], 0)
            if status == 0 then
                local hex = {}
                for i = 0, 19 do hex[i + 1] = string.format('%02x', digest[i]) end
                return table.concat(hex)
            end
        end
    end
    return ensureSha1Fallback()(blob)
end

local function openHttpClient()
    if updater._transport then return updater._transport() end
    local http = native.http
    -- Use WINHTTP_ACCESS_TYPE_DEFAULT_PROXY (0) to avoid multi-second Windows WPAD DNS auto-discovery delays.
    local session = http.WinHttpOpen(wide('MacroQuest-Lua-Updater/1.0'), 0, nil, nil, 0)
    assert(session ~= nil, 'Could not open Windows HTTPS session.')
    http.WinHttpSetTimeouts(session, 3000, 3000, 3000, 5000)
    local connections = {}

    local function closeAll()
        for host, conn in pairs(connections) do
            if conn ~= nil then http.WinHttpCloseHandle(conn) end
            connections[host] = nil
        end
        if session ~= nil then
            http.WinHttpCloseHandle(session)
            session = nil
        end
    end

    local function get(host, path, extraHeaders)
        local conn = connections[host]
        if conn == nil then
            conn = http.WinHttpConnect(session, wide(host), 443, 0)
            assert(conn ~= nil, 'Could not connect to ' .. host .. '.')
            connections[host] = conn
        end
        local request = http.WinHttpOpenRequest(conn, wide('GET'), wide(path), nil, nil, nil, 0x00800000)
        assert(request ~= nil, 'Could not create HTTPS request.')
        local hdrWide = extraHeaders and wide(extraHeaders) or nil
        local hdrLen = extraHeaders and #extraHeaders or 0
        local okReq, body = pcall(function()
            assert(http.WinHttpSendRequest(request, hdrWide, hdrLen, nil, 0, 0, 0) ~= 0
                and http.WinHttpReceiveResponse(request, nil) ~= 0, 'GitHub HTTPS request failed or timed out.')
            local status, length = ffi.new('uint32_t[1]'), ffi.new('uint32_t[1]', 4)
            assert(http.WinHttpQueryHeaders(request, 0x20000013, nil, status, length, nil) ~= 0,
                'Could not read GitHub HTTP status.')
            local code = tonumber(status[0]) or 0
            assert(code == 200, (code == 403 or code == 429)
                and ('GitHub rate limit reached (HTTP ' .. code .. '). Try again in a few minutes.')
                or ('GitHub returned HTTP ' .. code .. '.'))
            local chunks, total = {}, 0
            local buffer, count = ffi.new('char[32768]'), ffi.new('uint32_t[1]')
            repeat
                assert(http.WinHttpReadData(request, buffer, 32768, count) ~= 0, 'GitHub download was interrupted.')
                total = total + count[0]
                assert(total <= 12 * 1024 * 1024, 'GitHub response exceeded 12 MB.')
                if count[0] > 0 then chunks[#chunks + 1] = ffi.string(buffer, count[0]) end
            until count[0] == 0
            return table.concat(chunks)
        end)
        http.WinHttpCloseHandle(request)
        if not okReq then error(body, 0) end
        return body
    end

    return {get = get, close = closeAll}
end

local function matchesGitSha(bytes, expectedSha)
    if not bytes then return false end
    if updater.blobHash(bytes) == expectedSha then return true end
    local lf = bytes:gsub('\r\n', '\n')
    return lf ~= bytes and updater.blobHash(lf) == expectedSha
end

local function readFile(path)
    local file = io.open(path, 'rb')
    if not file then return nil end
    local content = file:read('*a')
    file:close()
    return content
end

local function writeFile(path, content)
    local file, reason = io.open(path, 'wb')
    if not file then return nil, reason end
    local written, writeError = file:write(content)
    local closed, closeError = file:close()
    return written and closed, writeError or closeError
end

local function removeFile(path)
    if native and native.files and native.files.DeleteFileW(wide(path)) ~= 0 then return true end
    return os.remove(path) ~= nil
end

local function cleanupLegacyPowerShellFiles(folder)
    if not folder then return end
    removeFile(folder .. '/update.ps1')
    removeFile(folder .. '/.update-status')
end

local function replaceFile(path, content)
    local staged = path .. '.update-new'
    local written, reason = writeFile(staged, content)
    if not written then
        removeFile(staged)
        return nil, reason or ('Could not stage ' .. path)
    end
    if native and native.files then
        if native.files.MoveFileExW(wide(staged), wide(path), 0x9) ~= 0 then return true end
        removeFile(staged)
        return nil, 'Could not replace ' .. path
    end
    local backup = path .. '.update-bak'
    removeFile(backup)
    local hadExisting = io.open(path, 'rb')
    if hadExisting then
        hadExisting:close()
        if not os.rename(path, backup) then
            removeFile(staged)
            return nil, 'Could not back up ' .. path
        end
    end
    if os.rename(staged, path) then
        removeFile(backup)
        return true
    end
    if hadExisting then os.rename(backup, path) end
    removeFile(staged)
    return nil, 'Could not replace ' .. path
end

function updater.parseDirectoryListing(listing)
    local files, found = {}, {}
    local flattened = tostring(listing or ''):gsub('"_links"%s*:%s*%b{}', '')
    for entry in flattened:gmatch('%b{}') do
        local name = entry:match('"name"%s*:%s*"([%w_.-]+)"')
        local sha = entry:match('"sha"%s*:%s*"([0-9a-f]+)"')
        local kind = entry:match('"type"%s*:%s*"([^"]+)"')
        if kind == 'file' and name and name:match('^[%w_][%w_.-]*%.lua$') and sha and #sha == 40 then
            files[#files + 1] = {name = name, sha = sha:lower()}
            found[name] = true
        end
    end
    return files, found
end

local function acquireLock()
    if updater._transport or not native then return true end
    local lockPath = updater.folder .. '/.update-lock'
    local handle = native.files.CreateFileW(wide(lockPath), 0x40000000, 0, nil, 4, 0x04000100, nil)
    if handle == ffi.cast('void*', -1) then return false end
    updater.lock = ffi.gc(handle, native.files.CloseHandle)
    return true
end

local function releaseLock()
    if updater.lock and native then
        native.files.CloseHandle(ffi.gc(updater.lock, nil))
        updater.lock = nil
    end
end

local function closeJob(job)
    if job and job.client then
        job.client.close()
        job.client = nil
    end
    releaseLock()
    updater.job = nil
    updater.busy = false
end

local function stepJob(job)
    local app = job.app
    assert(app == 'DroidBot' or app == 'GPS', 'Unsupported script target: ' .. tostring(app))
    local prefix = '/repos/' .. REPO
    local base = 'Lua/' .. app

    if job.step == 'ref' then
        job.client = openHttpClient()
        local refJson = job.client.get('api.github.com', prefix .. '/git/ref/heads/main', API_HEADERS)
        local revision = refJson:match('"sha"%s*:%s*"([0-9a-f]+)"')
        assert(revision and #revision == 40, 'GitHub did not return a valid main branch commit.')
        job.revision = revision:lower()
        job.short = job.revision:sub(1, 7)
        if job.checkOnly and updater.cleanRevision == job.revision then
            updater.updateAvailable = nil
            return app .. ' is up to date (' .. job.short .. ').'
        end
        job.step = 'list'
        updater.message = 'Comparing local files with GitHub (' .. job.short .. ')...'
        return nil
    end

    if job.step == 'list' then
        local listing = job.client.get('api.github.com', prefix .. '/contents/' .. base .. '?ref=' .. job.revision, API_HEADERS)
        local files, found = updater.parseDirectoryListing(listing)
        assert(found['init.lua'] and found['update.lua'],
            'GitHub main is missing init.lua or update.lua in ' .. base .. '.')

        local changes = {}
        for _, file in ipairs(files) do
            file.path = updater.folder .. '/' .. file.name
            file.old = readFile(file.path)
            if not matchesGitSha(file.old, file.sha) then
                changes[#changes + 1] = file
            end
        end

        if #changes == 0 then
            updater.cleanRevision = job.revision
            updater.updateAvailable = nil
            cleanupLegacyPowerShellFiles(updater.folder)
            return app .. ' is up to date (' .. job.short .. ').'
        end

        if job.checkOnly then
            updater.updateAvailable = job.short
            return string.format('Update available (%s, %d %s). Use Update %s from GitHub in Settings.',
                job.short, #changes, #changes == 1 and 'file' or 'files', app)
        end

        job.changes = changes
        job.index = 1
        job.step = 'download'
        updater.message = string.format('Downloading %s (1/%d)...', changes[1].name, #changes)
        return nil
    end

    if job.step == 'download' then
        local file = job.changes[job.index]
        local content = job.client.get('raw.githubusercontent.com',
            '/' .. REPO .. '/' .. job.revision .. '/' .. base .. '/' .. file.name)
        assert(matchesGitSha(content, file.sha), 'Checksum verification failed for ' .. file.name .. '.')
        if file.name == 'update.lua' then
            assert(content:find('WinHttpOpen', 1, true),
                'GitHub main still has the old PowerShell updater. Commit and push update.lua to main first.')
        end
        local loader = loadstring or load
        local chunk, syntaxError = loader(content, '@' .. file.name)
        assert(chunk, 'Syntax check failed for ' .. file.name .. ': ' .. tostring(syntaxError))
        file.content = content:gsub('\r\n', '\n'):gsub('\n', '\r\n')

        job.index = job.index + 1
        if job.index <= #job.changes then
            updater.message = string.format('Downloading %s (%d/%d)...',
                job.changes[job.index].name, job.index, #job.changes)
            return nil
        end
        job.step = 'install'
    end

    if job.step == 'install' then
        -- Keep the replaced copies so local edits are never lost.
        for _, file in ipairs(job.changes) do
            if file.old then
                local saved, reason = writeFile(file.path .. '.bak', file.old)
                assert(saved, 'Could not back up ' .. file.name .. ': ' .. tostring(reason))
            end
        end
        local installed = {}
        for _, file in ipairs(job.changes) do
            local replaced, reason = replaceFile(file.path, file.content)
            if not replaced then
                for idx = #installed, 1, -1 do
                    local prev = installed[idx]
                    local restored = prev.old and replaceFile(prev.path, prev.old)
                        or (prev.old == nil and removeFile(prev.path))
                    if not restored then reason = reason .. ' Rollback failed for ' .. prev.name .. '.' end
                end
                error(reason, 0)
            end
            installed[#installed + 1] = file
        end

        cleanupLegacyPowerShellFiles(updater.folder)
        updater.cleanRevision = job.revision
        updater.updateAvailable = nil
        updater.needsRestart = true
        return string.format('Updated %s to %s (%d %s). Previous copies are saved as .lua.bak. Restart %s to load the update.',
            app, job.short, #installed, #installed == 1 and 'file' or 'files', app)
    end
end

local function initialize(mq, app)
    if updater.folder then return end
    updater.folder = mq.luaDir .. '/' .. app
    updater.settingsPath = (mq.configDir or updater.folder) .. '/' .. app .. '-check-updates.txt'
    updater.enabled = (readFile(updater.settingsPath) or ''):match('^1') ~= nil
    cleanupLegacyPowerShellFiles(updater.folder)
end

local function clientSafeForAutoCheck(mq)
    if not mq or not mq.TLO or not mq.TLO.Me then return true end
    local me = mq.TLO.Me
    if safeReadTlo(function() return me.Zoning() end, false) == true then return false end
    if safeReadTlo(function() return me.Combat() end, false) == true then return false end
    if (tonumber(safeReadTlo(function() return me.Casting.ID() end, 0)) or 0) > 0 then return false end
    local combatState = tostring(safeReadTlo(function() return me.CombatState() end, '') or ''):upper()
    return combatState ~= 'COMBAT'
end

function updater.trigger(checkOnly)
    if updater.job then return false end
    if checkOnly then
        updater.checkRequested = true
        updater.message = 'Checking GitHub...'
    else
        updater.request = true
        updater.message = 'Updating from GitHub...'
    end
    return true
end

function updater.pulse(mq, app)
    initialize(mq, app)
    local now = mq.gettime()
    if not updater.startupDelayUntil then updater.startupDelayUntil = now + 3000 end
    if not updater.job then
        if updater.request then
            updater.request = nil
            if native or updater._transport then
                if not acquireLock() then
                    updater.message = 'Another update is already running in this folder.'
                    return
                end
                updater.message = 'Updating from GitHub...'
                updater.busy = true
                updater.job = {app = app, checkOnly = false, step = 'ref'}
            else
                updater.message = 'The updater requires Windows LuaJIT with FFI.'
            end
        elseif updater.checkRequested then
            updater.checkRequested = nil
            updater.nextCheck = now + 3600000
            if native or updater._transport then
                updater.message = 'Checking GitHub...'
                updater.busy = true
                updater.job = {app = app, checkOnly = true, step = 'ref'}
            else
                updater.message = 'The updater requires Windows LuaJIT with FFI.'
            end
        elseif updater.enabled and now >= updater.startupDelayUntil and now >= (updater.nextCheck or 0)
            and clientSafeForAutoCheck(mq) then
            updater.nextCheck = now + 3600000
            if native or updater._transport then
                updater.message = 'Checking GitHub...'
                updater.busy = true
                updater.job = {app = app, checkOnly = true, step = 'ref'}
            else
                updater.message = 'The updater requires Windows LuaJIT with FFI.'
            end
        end
    end
    local job = updater.job
    if not job then return end
    local success, result = pcall(stepJob, job)
    if not success then
        closeJob(job)
        updater.message = 'Update failed. ' .. tostring(result)
        return
    end
    if result == nil then return end
    closeJob(job)
    updater.message = result
    local revision = result:match('^Update available %(([0-9a-f]+)')
    if revision and updater.notified ~= revision then
        updater.notified = revision
        mq.cmd('/echo [' .. app .. '] ' .. result)
    end
end

function updater.draw(mq, ImGui, app)
    initialize(mq, app)
    local enabled = ImGui.Checkbox('Automatically check GitHub for updates', updater.enabled)
    if enabled ~= updater.enabled then
        if writeFile(updater.settingsPath, enabled and '1\r\n' or '0\r\n') then
            updater.enabled, updater.nextCheck = enabled, nil
        else
            updater.message = 'Could not save the update-check setting.'
        end
    end
    local busy = updater.job ~= nil
    if busy and ImGui.BeginDisabled then ImGui.BeginDisabled() end
    if ImGui.Button('Update ' .. app .. ' from GitHub') and not busy then
        updater.trigger(false)
    end
    if ImGui.SameLine then ImGui.SameLine() end
    if ImGui.Button('Check Now##' .. app .. '_upd_check') and not busy then
        updater.trigger(true)
    end
    if busy and ImGui.EndDisabled then ImGui.EndDisabled() end
    if updater.needsRestart then
        if ImGui.SameLine then ImGui.SameLine() end
        if ImGui.Button('Restart ' .. app .. ' Now') then
            mq.cmd('/timed 10 /lua run ' .. app)
            mq.cmd('/lua stop ' .. app)
        end
    end
    if updater.message then ImGui.TextWrapped(updater.message) end
end

return updater
