local updater = {}

local function initialize(mq, app)
    if updater.folder then return end
    updater.folder = mq.luaDir .. '/' .. app
    updater.settingsPath = (mq.configDir or updater.folder) .. '/' .. app .. '-check-updates.txt'
    local file = io.open(updater.settingsPath, 'r')
    updater.enabled = file ~= nil and file:read('*l') == '1'
    if file then file:close() end
end

local function launch(mq, checkOnly)
    -- cmd.exe expands percent variables inside quotes, so reject them in the path.
    if updater.folder:find('[%%"!\r\n]') then
        updater.message = 'The install path contains characters the updater cannot pass to PowerShell.'
        return
    end
    local launched = os.execute('start "" /b powershell.exe -NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File "'
        .. updater.folder:gsub('/', '\\') .. '\\update.ps1"' .. (checkOnly and ' -CheckOnly' or ''))
    updater.message = (launched == 0 or launched == true) and (checkOnly and 'Checking GitHub...' or 'Updating from GitHub...')
        or 'Could not start the updater.'
    updater.nextRead = mq.gettime() + 1500
end

function updater.pulse(mq, app)
    initialize(mq, app)
    local now = mq.gettime()
    if updater.enabled and now >= (updater.nextCheck or 0) then
        updater.nextCheck = now + 3600000
        launch(mq, true)
    end
    if updater.nextRead and now >= updater.nextRead then
        updater.nextRead = now + 1000
        local file = io.open(updater.folder .. '/.update-status', 'r')
        if file then
            local status = file:read('*a')
            file:close()
            if status ~= '' then
                updater.message = status
                if status ~= 'Checking GitHub...' and status ~= 'Updating from GitHub...' then updater.nextRead = nil end
                local revision = status:match('^Update available %(([0-9a-f]+)%)%.')
                if updater.enabled and revision and updater.notified ~= revision then
                    updater.notified = revision
                    mq.cmd('/echo [' .. app .. '] ' .. status)
                end
            end
        end
    end
end

function updater.draw(mq, ImGui, app)
    initialize(mq, app)
    local enabled = ImGui.Checkbox('Check for updates', updater.enabled)
    if enabled ~= updater.enabled then
        local file = io.open(updater.settingsPath, 'w')
        if file then
            file:write(enabled and '1\n' or '0\n')
            file:close()
            updater.enabled, updater.nextCheck = enabled, nil
        else
            updater.message = 'Could not save the update-check setting.'
        end
    end
    if ImGui.Button('Update ' .. app .. ' from GitHub') then launch(mq, false) end
    if updater.message then ImGui.TextWrapped(updater.message) end
end

return updater
