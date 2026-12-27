# Bisect Hosting API and Server Management Functions
# Shared utilities for install.ps1 and update.ps1

function Invoke-BisectApi {
    <#
    .SYNOPSIS
    Calls Bisect Hosting API endpoints
    
    .PARAMETER Endpoint
    API endpoint path (e.g., /servers, /servers/{uuid}/power)
    
    .PARAMETER Method
    HTTP method (GET, POST, etc.)
    
    .PARAMETER Body
    Request body as object (will be converted to JSON)
    
    .PARAMETER ApiKey
    Bearer token for authentication
    #>
    
    param(
        [string]$Endpoint,
        [string]$Method = "GET",
        [object]$Body,
        [string]$ApiKey
    )
    
    $headers = @{
        "Authorization" = "Bearer $ApiKey"
        "Accept" = "application/json"
    }
    
    $uri = "https://games.bisecthosting.com/api/client$Endpoint"
    
    try {
        $params = @{
            Uri = $uri
            Headers = $headers
            Method = $Method
            ErrorAction = "Stop"
        }
        
        if ($Body) {
            $params["Body"] = $Body | ConvertTo-Json
            $params["ContentType"] = "application/json"
        }
        
        return Invoke-RestMethod @params
    }
    catch {
        Write-Error-Status "API call failed: $($_.Exception.Message)"
        throw $_
    }
}

function Stop-BisectServer {
    <#
    .SYNOPSIS
    Stops a server via Bisect Hosting API
    
    .PARAMETER ServerUuid
    UUID of the server to stop
    
    .PARAMETER ApiKey
    API key for authentication
    
    .OUTPUTS
    $true if stopped successfully, $false otherwise
    #>
    
    param([string]$ServerUuid, [string]$ApiKey)
    
    Write-Status "Stopping server via Bisect API..."
    
    try {
        # Send stop signal
        Invoke-BisectApi -Endpoint "/servers/$ServerUuid/power" -Method "POST" -ApiKey $ApiKey -Body @{ signal = "stop" } | Out-Null
        
        # Poll for stopped status (60 second timeout)
        $stopwatch = [System.Diagnostics.Stopwatch]::StartNew()
        while ($stopwatch.Elapsed.TotalSeconds -lt 60) {
            Start-Sleep -Seconds 2
            
            $resources = Invoke-BisectApi -Endpoint "/servers/$ServerUuid/resources" -ApiKey $ApiKey
            $currentState = $resources.attributes.current_state
            
            # Check for common stopped states
            if ($currentState -in @("stopped", "offline", "off", "idle")) {
                Write-Success "Server stopped (state: $currentState)"
                return $true
            }
        }
        
        Write-Error-Status "Server did not stop within 60 seconds (final state: $currentState)"
        return $false
    }
    catch {
        Write-Error-Status "Failed to stop server: $_"
        return $false
    }
}

function Start-BisectServer {
    <#
    .SYNOPSIS
    Sends the start signal to a server via the Bisect Hosting API. $true if Bisect accepted it.

    .PARAMETER AfterFailure
    The deploy failed after the server was stopped: start it with what's on it now, rather than leave it off
    #>

    param([string]$ServerUuid, [string]$ApiKey, [switch]$AfterFailure)

    if ($AfterFailure) { Write-Log "Starting the server again after the failure. It may have only part of the update: deploy again once the problem is fixed." -Level Warning }
    else { Write-Status "Starting server..." }
    try {
        Invoke-BisectApi -Endpoint "/servers/$ServerUuid/power" -Method "POST" -ApiKey $ApiKey -Body @{ signal = "start" } | Out-Null
        return $true
    }
    catch {
        Write-Error-Status "Failed to start server: $_. Start it from the Bisect panel."
        return $false
    }
}

function New-ScheduledUpdateTask {
    <#
    .SYNOPSIS
    Creates a scheduled task for automatic server updates
    
    .PARAMETER TaskName
    Name of the scheduled task
    
    .PARAMETER ServerUuid
    UUID of server to update
    
    .PARAMETER Schedule
    Schedule type: Weekly or Daily (Windows has no monthly trigger for New-ScheduledTaskTrigger)
    
    .PARAMETER Day
    Day of week (for Weekly); ignored for Daily
    
    .PARAMETER Time
    Time to run in HH:MM format
    
    .OUTPUTS
    $true if successful, $false otherwise
    #>
    
    param(
        [string]$TaskName,
        [string]$ServerUuid,
        [string]$Schedule,
        [string]$Day,
        [string]$Time,
        [int]$LogRetention = 5,
        # Optional: run another script in this folder (e.g. deploy.ps1) with these arguments instead of update.ps1 -ServerUuid
        [string]$ScriptName = "update.ps1",
        [string]$Arguments
    )
    
    try {
        # Remove existing task if present
        $existingTask = Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
        if ($existingTask) {
            Write-Status "Removing existing task: $taskName"
            Unregister-ScheduledTask -TaskName $taskName -Confirm:$false | Out-Null
        }
        
        # Create appropriate trigger based on schedule
        if ($Schedule -eq "Weekly") {
            $validDays = @("Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday")
            if ($Day -notin $validDays) {
                Write-Error-Status "Invalid day for scheduled task: $Day"
                return $false
            }
            $trigger = New-ScheduledTaskTrigger -Weekly -DaysOfWeek $Day -At $Time
        }
        elseif ($Schedule -eq "Daily") {
            $trigger = New-ScheduledTaskTrigger -Daily -At $Time
        }
        else {
            Write-Error-Status "Unknown schedule type: $Schedule"
            return $false
        }
        
        # Create task action
        $scriptPath = Join-Path $PSScriptRoot $ScriptName
        if (-not $Arguments) { $Arguments = "-ServerUuid `"$ServerUuid`" -LogRetention $LogRetention" }
        $action = New-ScheduledTaskAction -Execute "powershell.exe" `
            -Argument "-NoProfile -ExecutionPolicy Bypass -File `"$scriptPath`" $Arguments"
        
        # Task settings
        $settings = New-ScheduledTaskSettingsSet -RunOnlyIfNetworkAvailable `
            -StartWhenAvailable -DontStopIfGoingOnBatteries
        
        # Register task
        Register-ScheduledTask -TaskName $taskName -Trigger $trigger -Action $action `
            -Settings $settings -Description "CS2 server auto-update for $taskName" `
            -Force | Out-Null
        
        Write-Success "Created task: $taskName"
        Write-Success "Schedule: $Schedule $Day at $Time"
        return $true
    }
    catch {
        Write-Error-Status "Failed to create scheduled task: $_"
        return $false
    }
}

# Remote file listing the overrides the last deploy uploaded, relative to /game
$script:DeployedOverridesList = "/.cs2-custom-files"

function Test-RemovableOverride {
    <#
    .SYNOPSIS
    True for an override that can't be one of CS2's own files, so it can be deleted once it's gone from custom_files
    #>
    param([string]$Path)

    return $Path -match '^csgo/(addons/.+|cfg/[^/]+/.+|cfg/custom_[^/]+\.cfg|cfg/[^/]+_settings\.cfg|sv_server_graphic[^/]*)$' -and
           $Path -notmatch '(^|/)\.\.(/|$)'
}

function Get-OverridePaths {
    param([Parameter(Mandatory)] [string]$Folder)

    $root = (Resolve-Path -LiteralPath $Folder).Path.TrimEnd('\')
    Get-ChildItem -LiteralPath $root -Recurse -File -Force | ForEach-Object { $_.FullName.Substring($root.Length + 1) -replace '\\', '/' }
}

function Read-DeployedOverrides {
    <#
    .SYNOPSIS
    Reads the paths of the overrides the last deploy uploaded (none before the first deploy that records them)
    #>
    param([Parameter(Mandatory)] $Session)

    if (-not $Session.FileExists($script:DeployedOverridesList)) { return @() }
    $tmp = Join-Path ([System.IO.Path]::GetTempPath()) ("cs2-overrides-" + [Guid]::NewGuid().ToString("N"))
    New-Item -ItemType Directory -Path $tmp | Out-Null
    try {
        $Session.GetFiles($Session.EscapeFileMask($script:DeployedOverridesList), "$tmp\").Check()
        $file = Join-Path $tmp (Split-Path $script:DeployedOverridesList -Leaf)
        return @([System.IO.File]::ReadAllLines($file) | Where-Object { $_ })
    }
    finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
}

function Write-DeployedOverrides {
    param([Parameter(Mandatory)] $Session, [string[]]$Paths)

    $tmp = Join-Path ([System.IO.Path]::GetTempPath()) ("cs2-overrides-" + [Guid]::NewGuid().ToString("N"))
    New-Item -ItemType Directory -Path $tmp | Out-Null
    try {
        $file = Join-Path $tmp (Split-Path $script:DeployedOverridesList -Leaf)
        [System.IO.File]::WriteAllText($file, (($Paths | Sort-Object -Unique) -join "`n") + "`n")
        $Session.PutFiles($Session.EscapeFileMask($file), $script:DeployedOverridesList).Check()
    }
    finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
}

function Remove-OldOverrides {
    <#
    .SYNOPSIS
    Undoes overrides that were uploaded before and are no longer in custom_files/game: this repo's own version goes back,
    or the file is deleted when the repo has none. Only ever touches files from the list the last deploy left on the server.

    .OUTPUTS
    The paths to keep in the list, so the next deploy tries them again
    #>
    param(
        [Parameter(Mandatory)] $Session,
        [string[]]$Previous,
        [string[]]$Current,
        [Parameter(Mandatory)] [string]$RepoGame,
        [switch]$AllowLargeDelete,
        [switch]$PlanOnly
    )

    # Case-sensitive, like the server
    $now = New-Object 'System.Collections.Generic.HashSet[string]' (,[string[]]@($Current))
    $old = @($Previous | Where-Object { $_ -and -not $now.Contains($_) })
    if ($old.Count -eq 0) { return }

    # An unsynced or half-copied custom_files looks like everything was removed
    if (-not $AllowLargeDelete -and $old.Count -gt 20 -and ($old.Count / @($Previous).Count) -gt 0.25) {
        Write-Log "$($old.Count) of $(@($Previous).Count) overrides are gone from custom_files/game (over 25%), so none were removed from the server. Check the folder, then use -AllowLargeDelete." -Level Warning
        return $old
    }

    $restored = 0; $deleted = 0
    foreach ($path in $old) {
        $repoFile = Join-Path $RepoGame ($path -replace '/', '\')
        $restore = Test-Path -LiteralPath $repoFile -PathType Leaf
        if (-not $restore -and -not (Test-RemovableOverride $path)) {
            Write-Log "Override '$path' is gone from custom_files, but it could be one of CS2's own files: it stays on the server. Delete it there by hand if it isn't." -Level Warning
            continue
        }
        if ($PlanOnly) {
            Write-Host "  $(if ($restore) { "restore the repo's" } else { 'delete' }) /game/$path (override removed)"
            continue
        }
        try {
            if ($restore) {
                $Session.PutFiles($Session.EscapeFileMask($repoFile), "/game/$path").Check()
                $restored++
            }
            elseif ($Session.FileExists("/game/$path")) {
                $Session.RemoveFiles($Session.EscapeFileMask("/game/$path")).Check()
                $deleted++
            }
        }
        catch {
            Write-Log "Could not undo the override '$path': $($_.Exception.Message). The next deploy tries again." -Level Warning
            $path
        }
    }
    if (-not $PlanOnly) { Write-Log "Overrides removed from custom_files: $deleted deleted on the server, $restored back to this repo's version" -Level Info }
}

function Sync-CustomFiles {
    <#
    .SYNOPSIS
    Uploads custom_files/game from this repo, and copies remote custom_files into /home/container
    
    .DESCRIPTION
    Uploads the repo's custom_files/game over /home/container/game: the overrides for every server, such as server names.
    Then checks /home/container/custom_files on the server and copies its contents
    into /home/container using a remote command, for overrides kept only on one server.
    
    .PARAMETER SftpHost
    SFTP server hostname
    
    .PARAMETER SftpPort
    SFTP server port (default: 22)
    
    .PARAMETER SftpUsername
    SFTP username
    
    .PARAMETER SftpPassword
    SFTP password (SecureString)

    .PARAMETER ServerUuid
    Server UUID used for local backup path

    .PARAMETER AllowLargeDelete
    Undo removed overrides even when that's more than 25% of them

    .PARAMETER NoDeletions
    Leave removed overrides on the server (they stay in its list)

    .PARAMETER PlanDeletions
    Only list the removed overrides; change nothing
    
    .OUTPUTS
    $true if successful or no custom files, $false on error
    #>
    
    param(
        [string]$SftpHost,
        [string]$SftpPort = "22",
        [string]$SftpUsername,
        [System.Security.SecureString]$SftpPassword,
        [string]$ServerUuid,
        [switch]$AllowLargeDelete,
        [switch]$NoDeletions,
        [switch]$PlanDeletions
    )

    $winscp_path = Get-ChildItem -Path "C:\Program Files*" -Filter "WinSCPnet.dll" -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1 | ForEach-Object { $_.FullName }
    if (-not $winscp_path) {
        Write-Error-Status "WinSCP not found: it's needed to upload custom_files. Install it from https://winscp.net"
        return $false
    }

    try {
        Add-Type -Path $winscp_path

        $plainPassword = [System.Runtime.InteropServices.Marshal]::PtrToStringAuto(
            [System.Runtime.InteropServices.Marshal]::SecureStringToCoTaskMemUnicode($SftpPassword)
        )

        $session = New-Object WinSCP.Session
        $sessionOptions = New-Object WinSCP.SessionOptions
        $sessionOptions.Protocol = [WinSCP.Protocol]::Sftp
        $sessionOptions.HostName = $SftpHost
        $sessionOptions.UserName = $SftpUsername
        $sessionOptions.Password = $plainPassword
        $sessionOptions.PortNumber = [int]$SftpPort

        $storedFingerprint = Get-SshHostKeyFingerprint -SftpHost $SftpHost -SftpPort $SftpPort
        if ($storedFingerprint) {
            $sessionOptions.SshHostKeyFingerprint = $storedFingerprint
        }

        $session.Open($sessionOptions)

        $repoGame = Join-Path (Split-Path -Parent $PSScriptRoot) "game"
        $repoOverrides = Join-Path (Split-Path -Parent $PSScriptRoot) "custom_files\game"
        if ($PlanDeletions) {
            if (Test-Path $repoOverrides) {
                Remove-OldOverrides -Session $session -Previous (Read-DeployedOverrides $session) -Current (Get-OverridePaths $repoOverrides) `
                                    -RepoGame $repoGame -AllowLargeDelete:$AllowLargeDelete -PlanOnly | Out-Null
            }
            $session.Close()
            return $true
        }

        # Overrides kept only on the server, in its own custom_files folder. Optional, and most servers have none: this repo's
        # custom_files/game is uploaded below. Backed up to this PC first (outside the repo) when there are any.
        $remoteFolder = "/custom_files" # From the SFTP root (/home/container), like the main sync and the overrides
        $hasRemoteFiles = $session.FileExists($remoteFolder)
        if ($hasRemoteFiles) {
            if ([string]::IsNullOrWhiteSpace($ServerUuid)) {
                $ServerUuid = "unknown-server"
            }
            $backupPath = Join-Path $env:USERPROFILE "Documents\CS2\$ServerUuid\custom_files\$(Get-Date -Format 'yyyy-MM-dd_HH-mm-ss')"
            try {
                New-Item -ItemType Directory -Path $backupPath -Force -ErrorAction Stop | Out-Null
                $transferOptions = New-Object WinSCP.TransferOptions
                $transferOptions.TransferMode = [WinSCP.TransferMode]::Binary
                $backupResult = $session.SynchronizeDirectories(
                    [WinSCP.SynchronizationMode]::Local,
                    $backupPath,
                    $remoteFolder,
                    $false,
                    $false,
                    [WinSCP.SynchronizationCriteria]::Time,
                    $transferOptions
                )
                $backupResult.Check()
                Write-Status "Backed up the server's custom_files to: $backupPath"
            }
            catch {
                Write-Status "Warning: Couldn't back up the server's custom_files (continuing): $($_.Exception.Message)"
                # Not an empty folder for every failed backup
                if ((Test-Path $backupPath) -and -not (Get-ChildItem $backupPath -Force)) { Remove-Item $backupPath }
            }
        }

        # Remakes the overrides that are copies of game\ with the server's own chat tag, so they match this version
        $serverTag = Join-Path (Split-Path -Parent $PSScriptRoot) "custom_files\tools\server-tag.ps1"
        if (Test-Path $serverTag) { & $serverTag }

        # Straight into game: not every host's SFTP runs the remote command below. Always overwrites, because the main sync
        # goes by date and leaves the repo's older copy of these files alone.
        if (Test-Path $repoOverrides) {
            $overrideOptions = New-Object WinSCP.TransferOptions
            $overrideOptions.TransferMode = [WinSCP.TransferMode]::Binary
            # "/game/" from the SFTP root (/home/container): "/home/container/game/" landed in /home/container/home/container/game
            $overrideResult = $session.PutFiles((Join-Path $repoOverrides "*"), "/game/", $false, $overrideOptions)
            $overrideResult.Check()
            Write-Status "Uploaded $($overrideResult.Transfers.Count) override(s) from custom_files/game"

            # Then the ones that are gone from custom_files, which would otherwise stay on the server for good. A problem here
            # only warns: the overrides themselves are uploaded.
            try {
                $current = @(Get-OverridePaths $repoOverrides)
                $previous = @(Read-DeployedOverrides $session)
                $keep = if ($NoDeletions) { $previous }
                        else { @(Remove-OldOverrides -Session $session -Previous $previous -Current $current -RepoGame $repoGame -AllowLargeDelete:$AllowLargeDelete) }
                Write-DeployedOverrides -Session $session -Paths ($current + $keep)
            }
            catch { Write-Log "Could not check for removed overrides: $($_.Exception.Message)" -Level Warning }
        }

        if (-not $hasRemoteFiles) {
            Write-Success "Custom files applied"
            $session.Close()
            return $true
        }

        Write-Status "Applying remote custom_files into /home/container..."
        $command = "if [ -d /home/container/custom_files ]; then cp -r /home/container/custom_files/. /home/container/; else echo 'custom_files missing'; fi"
        $exec = $session.ExecuteCommand($command)
        if ($exec.ExitCode -ne 0) {
            Write-Error-Status "Remote custom_files copy failed: $($exec.ErrorOutput)"
            $session.Close()
            return $false
        }
        if ($exec.Output -match "custom_files missing") {
            Write-Status "Remote custom_files not found (skipping)"
            $session.Close()
            return $true
        }

        Write-Success "Custom files applied"
        $session.Close()
        return $true
    }
    catch {
        Write-Error-Status "Failed to apply remote custom_files: $_"
        return $false
    }
}
