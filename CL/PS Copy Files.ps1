<#
.DESCRIPTION
    Powershell script to copy the files to the mapped drive.

    For windows task scheduler.
    -> Args: -NoProfile -ExecutionPolicy Bypass -File "C:\Directory\Copy to Mapped Drive.ps1"
    
    For errors in the event viewer:
    -> Run in Powershell: New-EventLog -LogName "Application" -Source "Arthur"
#>

[CmdletBinding()]
param (
    [Parameter(Mandatory = $false)]
    [string]$SourcePath = "C:\Data\Logs",

    [Parameter(Mandatory = $false)]
    [string]$BackupPath = "Z:\Log",

    [Parameter(Mandatory = $false)]
    [string]$LogFile = "Z:\Logs\backup-new-files.log"
)

$ErrorActionPreference = "Stop" # To halt execution

try {
    if (-not (Test-Path -Path $SourcePath)) {
        throw "Source directory '$SourcePath' does not exist."
    }

    foreach ($dir in @($BackupPath, (Split-Path -Path $LogFile -Parent))) {
        if ($dir -and -not (Test-Path -Path $dir)) {
            New-Item -Path $dir -ItemType Directory -Force | Out-Null
        }
    }

    # Robocopy flags:
    # /E            = include subdirectories, including empty ones
    # /XC /XN /XO   = exclude older files (only copy newer or new files)
    # /R:2          = retry twice on locked/transient errors
    # /W:3          = wait 3 seconds between retries
    # /NP           = omit progress percentage to keep logs clean
    
    $null = & robocopy $SourcePath $BackupPath /E /XC /XN /XO /R:2 /W:3 /NP /LOG+:$LogFile

    # Robocopy exit codes 0-7 indicate success; 8 or higher indicates errors
    if ($LASTEXITCODE -ge 8) {
        throw "Robocopy reported errors (exit code $LASTEXITCODE). Check '$LogFile'."
    }

    Write-Host "Backup completed. Log written to '$LogFile'."
}
catch {
    Write-EventLog -LogName "Application" `
               -Source "Arthur" `
               -EventId 1001 `
               -EntryType Error `
               -Message "Backup failed: $($_.Exception.Message)"

    exit 1
}
