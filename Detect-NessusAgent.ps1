<#
.SYNOPSIS
Detects whether the Tenable Nessus Agent is running and connected to the expected controller.

Usage: Use this script as the "Detection script" paired with Remediate-NessusAgent.ps1 in Intune Remediations. Run in 64-bit PowerShell as SYSTEM.
Return: exits with code 0 when compliant, or code 1 when remediation is needed or detection fails.
#>

$ErrorActionPreference = 'Stop'
$NessusCliPath = Join-Path $env:ProgramFiles 'Tenable\Nessus Agent\nessuscli.exe'
$ExpectedController = 'sensor.cloud.tenable.com:443'

if (-not (Test-Path -LiteralPath $NessusCliPath -PathType Leaf)) {
    Write-Error "Error: Nessus Agent CLI not found: $NessusCliPath"
    exit 1
}

try {
    $previousErrorActionPreference = $ErrorActionPreference
    try {
        $ErrorActionPreference = 'Continue'
        $statusOutput = (& $NessusCliPath agent status 2>&1 | Out-String)
        $statusExitCode = $LASTEXITCODE
    }
    finally {
        $ErrorActionPreference = $previousErrorActionPreference
    }
}
catch {
    Write-Error "Error: Unable to query Nessus Agent status: $($_.Exception.Message)"
    exit 1
}

$hasRunningStatus = $statusOutput -match '(?im)^\s*Running:\s*(Yes|No)\s*$'
$hasLinkStatus = $statusOutput -match '(?im)^\s*Link status:\s*.+\s*$'

if (-not ($hasRunningStatus -and $hasLinkStatus)) {
    Write-Output "Non-compliant: Nessus Agent status command returned exit code $statusExitCode without recognizable Running and Link status fields."
    if (-not [string]::IsNullOrWhiteSpace($statusOutput)) {
        Write-Output $statusOutput.Trim()
    }
    exit 1
}

$isRunning = $statusOutput -match '(?im)^\s*Running:\s*Yes\s*$'
$expectedControllerPattern = [regex]::Escape($ExpectedController)
$isConnected = $statusOutput -match "(?im)^\s*Link status:\s*Connected to\s+$expectedControllerPattern\s*$"

if ($isRunning -and $isConnected) {
    Write-Output "Compliant: Nessus Agent is running and connected to $ExpectedController."
    exit 0
}

Write-Warning 'Non-compliant: Nessus Agent is not running or is not connected to the expected controller.'
exit 1
