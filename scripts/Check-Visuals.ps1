<#
.SYNOPSIS
Lists what's out of date in the Workshop addon, the plugin versions it's made for, and the modes' server names. Changes nothing.

.DESCRIPTION
The addon, its pictures and its scripts are in GameModeManager: this runs its tools\check-addon.ps1 on this repo's maps and modes, then
checks what only this repo knows. Prints one line per finding, each saying what to run, and nothing when all is current.
Check-Updates.ps1 puts these in the weekly report, and Apply-Updates.ps1 prints them after an update.
#>
[CmdletBinding()]
param(
    [string]$WorkshopId = "3831211166",
    [string]$ZipFolder = (Join-Path $env:USERPROFILE "Downloads")
)

$ErrorActionPreference = "Stop"
$repo = Split-Path -Parent $PSScriptRoot
$gmm = Join-Path (Split-Path -Parent $repo) "GameModeManager"

# A component's version in plugins.yaml
function Get-PluginVersion([string]$Name) {
    $current = $null
    foreach ($line in Get-Content (Join-Path $repo "plugins.yaml")) {
        if ($line -match '^\s+- name:\s*(.+?)\s*$') { $current = $Matches[1] }
        elseif ($current -eq $Name -and $line -match '^\s+version:\s*"?([^"\s]+)"?') { return $Matches[1] }
    }
    return ""
}

$checkAddon = Join-Path $gmm "tools\check-addon.ps1"
if (-not (Test-Path $checkAddon)) {
    Write-Output "$gmm has no tools\check-addon.ps1, so the Workshop addon wasn't checked. Switch that repo to main and pull."
}
else {
    & $checkAddon -ServerFiles (Join-Path $repo "game\csgo") -WorkshopId $WorkshopId -ZipFolder $ZipFolder

    # The addon packs the menu files of the versions GameModeManager lists, which should be the ones this server runs
    . (Join-Path $gmm "tools\addon-common.ps1")
    $plugins = [ordered]@{ "PanoramaMenuManager" = "MenuManagerCS2"; "PMM_GG1MapChooser" = "PMM_GG1MapChooser"; "PMM_SimpleAdmin" = "PMM_SimpleAdmin" }
    foreach ($name in $plugins.Keys) {
        $made = "$($plugins[$name])-$($script:AddonPlugins[$plugins[$name]])"
        $version = Get-PluginVersion $name
        if ($version -ne $made) { Write-Output "plugins.yaml has $name $version, but the addon is made for $made. Update GameModeManager's tools\addon-common.ps1, then rebuild the addon." }
    }

    # GameModeManager's README lists GG1MapChooser's version too, which has nothing in the addon
    $listed = [regex]::Match([IO.File]::ReadAllText((Join-Path $gmm "README.md"), [Text.Encoding]::UTF8), "\|\s*\[GG1MapChooser\]\([^)]*\)\s*\|\s*([^|]+?)\s*\|").Groups[1].Value
    if ($listed -and $listed -ne (Get-PluginVersion "GG1MapChooser")) {
        Write-Output "GameModeManager's README says GG1MapChooser $listed, but plugins.yaml has $(Get-PluginVersion "GG1MapChooser"). Update its Included table."
    }
}

# Server names: a new mode, or one sharing another's cfg, would show the wrong name
$overrides = Join-Path $repo "custom_files\game\csgo\cfg"
$modesConfig = [IO.File]::ReadAllText((Join-Path $repo "game\csgo\addons\counterstrikesharp\configs\plugins\GameModeManager\GameModeManager.json"), [Text.Encoding]::UTF8)
$modesSection = $modesConfig.Substring($modesConfig.IndexOf('"MapGroupFile"'))
$seenNames = @{}
foreach ($mode in [regex]::Matches($modesSection, '"Name":\s*"([^"]+)",\s*"Config":\s*"([^"]+)"')) {
    $cfg = Join-Path $repo "game\csgo\cfg\$($mode.Groups[2].Value)"
    if (-not (Test-Path $cfg)) { continue }
    $text = [IO.File]::ReadAllText($cfg)
    $inner = [regex]::Match($text, '(?m)^\s*exec\s+"?(\w[\w.-]*)')
    $custom = [regex]::Match($text, '(?m)^\s*exec\s+"?(custom_[^\s"]+)').Groups[1].Value
    if (-not $custom -and $inner.Success -and (Test-Path (Join-Path $repo "game\csgo\cfg\$($inner.Groups[1].Value)"))) {
        $custom = [regex]::Match([IO.File]::ReadAllText((Join-Path $repo "game\csgo\cfg\$($inner.Groups[1].Value)")), '(?m)^\s*exec\s+"?(custom_[^\s"]+)').Groups[1].Value
    }
    if (-not $custom -or -not (Test-Path (Join-Path $overrides $custom))) {
        Write-Output "Mode '$($mode.Groups[1].Value)' has no server name. Add custom_files\game\csgo\cfg\$(if ($custom) { $custom } else { 'custom_<mode>.cfg, and exec it from its cfg' })."
    }
    elseif ($seenNames.ContainsKey($custom)) {
        Write-Output "Modes '$($seenNames[$custom])' and '$($mode.Groups[1].Value)' share $custom, so they show the same server name."
    }
    else { $seenNames[$custom] = $mode.Groups[1].Value }
}
