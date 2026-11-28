param([switch]$CheckOnly)

$ErrorActionPreference = 'Stop'
$app = Split-Path -Leaf $PSScriptRoot
$status = Join-Path $PSScriptRoot '.update-status'
$lock = $null
$stage = $null
$installed = @()

function Set-UpdateStatus($message) {
    [IO.File]::WriteAllText($status, $message)
}

function Get-GitBlobHash([byte[]]$bytes) {
    $header = [Text.Encoding]::ASCII.GetBytes("blob $($bytes.Length)" + [char]0)
    $sha = [Security.Cryptography.SHA1]::Create()
    try {
        [BitConverter]::ToString($sha.ComputeHash([byte[]]($header + $bytes))).Replace('-', '')
    } finally { $sha.Dispose() }
}

try {
    if ($app -notin 'DroidBot', 'GPS') { throw 'Install this updater inside the DroidBot or GPS folder.' }
    try {
        $lock = [IO.File]::Open((Join-Path $PSScriptRoot '.update-lock'), 'OpenOrCreate', 'ReadWrite', 'None')
    } catch [IO.IOException] {
        exit
    }

    Set-UpdateStatus $(if ($CheckOnly) { 'Checking GitHub...' } else { 'Updating from GitHub...' })
    $repo = 'TheDroidYourLookingFor/MacroQuest2-Scripts'
    $api = "https://api.github.com/repos/$repo"
    $headers = @{ 'User-Agent' = "$app-MacroQuest-Updater"; Accept = 'application/vnd.github+json' }
    $revision = (Invoke-RestMethod "$api/commits/main" -Headers $headers -TimeoutSec 20).sha
    if ($revision -notmatch '^[0-9a-f]{40}$') { throw 'GitHub did not return a valid commit.' }
    $listing = Invoke-RestMethod "$api/contents/Lua/${app}?ref=$revision" -Headers $headers -TimeoutSec 20
    $files = @($listing |
        Where-Object { $_.type -eq 'file' -and $_.name -match '^[A-Za-z0-9_][A-Za-z0-9_.-]*\.(lua|ps1)$' })
    $required = @('init.lua', 'update.lua', 'update.ps1')
    foreach ($name in $required) {
        if ($name -notin $files.name) { throw "GitHub main is missing $name in Lua/$app. Publish the updater files to main first." }
    }

    if ($CheckOnly) {
        foreach ($file in $files) {
            $path = Join-Path $PSScriptRoot $file.name
            if ([IO.File]::Exists($path)) {
                $bytes = [IO.File]::ReadAllBytes($path)
                if ((Get-GitBlobHash $bytes) -eq $file.sha) { continue }
                $normalized = [Text.Encoding]::UTF8.GetBytes(([Text.Encoding]::UTF8.GetString($bytes) -replace "\r\n", "`n"))
                if ((Get-GitBlobHash $normalized) -eq $file.sha) { continue }
            }
            Set-UpdateStatus "Update available ($($revision.Substring(0, 7))). Use Update $app from GitHub in Settings."
            return
        }
        Set-UpdateStatus "$app is up to date."
        return
    }

    $stage = Join-Path $PSScriptRoot ('.update-' + [Guid]::NewGuid().ToString('N'))
    [void][IO.Directory]::CreateDirectory($stage)
    foreach ($file in $files) {
        $source = Join-Path $stage $file.name
        Invoke-WebRequest "https://raw.githubusercontent.com/$repo/$revision/Lua/$app/$($file.name)" `
            -UseBasicParsing -TimeoutSec 20 -OutFile $source
        $actual = Get-GitBlobHash ([IO.File]::ReadAllBytes($source))
        if ($actual -ne $file.sha) { throw "Download verification failed for $($file.name)." }
        # GitHub serves canonical Git bytes. Preserve the Windows checkout's CRLF endings.
        $byteEncoding = [Text.Encoding]::GetEncoding(28591)
        $content = $byteEncoding.GetString([IO.File]::ReadAllBytes($source))
        [IO.File]::WriteAllBytes($source, $byteEncoding.GetBytes(($content -replace "(?<!`r)`n", "`r`n")))
    }

    foreach ($file in $files) {
        $source = Join-Path $stage $file.name
        $destination = Join-Path $PSScriptRoot $file.name
        if ([IO.File]::Exists($destination)) {
            if ((Get-FileHash -LiteralPath $destination).Hash -eq (Get-FileHash -LiteralPath $source).Hash) { continue }
            $backup = Join-Path $stage ($file.name + '.bak')
            [IO.File]::Replace($source, $destination, $backup)
        } else {
            $backup = $null
            [IO.File]::Move($source, $destination)
        }
        $installed += @{ destination = $destination; backup = $backup }
    }
    if ($installed.Count -gt 0) {
        Set-UpdateStatus "Updated $app to $($revision.Substring(0, 7)). Restart the script to load it."
    } else {
        Set-UpdateStatus "$app is up to date."
    }
} catch {
    $failure = $_.Exception.Message
    $rollbackFailed = $false
    foreach ($file in $installed) {
        try {
            if ($file.backup) { [IO.File]::Copy($file.backup, $file.destination, $true) }
            else { [IO.File]::Delete($file.destination) }
        } catch { $rollbackFailed = $true }
    }
    if ($rollbackFailed) { $failure += " Rollback incomplete. Backups are in $stage." }
    Set-UpdateStatus "Update failed. $failure"
} finally {
    if ($stage -and -not $rollbackFailed) {
        $resolvedStage = [IO.Path]::GetFullPath($stage)
        $appRoot = [IO.Path]::GetFullPath($PSScriptRoot).TrimEnd('\') + '\'
        if ($resolvedStage.StartsWith($appRoot, [StringComparison]::OrdinalIgnoreCase)) {
            [IO.Directory]::Delete($resolvedStage, $true)
        }
    }
    if ($lock) { $lock.Dispose() }
}
