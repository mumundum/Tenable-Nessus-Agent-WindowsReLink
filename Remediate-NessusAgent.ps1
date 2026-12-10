<#
.SYNOPSIS
Relinks the Tenable Nessus Agent to the configured Tenable controller through the configured proxy.

Usage: Use this script as the "Remediation script" paired with Detect-NessusAgent.ps1 in Intune Remediations. Run in 64-bit PowerShell as SYSTEM.
Return: exits with code 0 on success and code 1 if remediation fails.
#>

$ErrorActionPreference = 'Stop'
$NessusCliPath = Join-Path $env:ProgramFiles 'Tenable\Nessus Agent\nessuscli.exe'
$EncodedLinkKey = 'REPLACE_WITH_BASE64_ENCODED_TENABLE_LINK_KEY'
$ProxyHost = 'proxy.company.com'
$ProxyPort = 8080
$ExpectedController = 'sensor.cloud.tenable.com:443'
$ProxyConnectTimeoutSeconds = 5

function Test-NessusAgentConnected {
    $previousErrorActionPreference = $ErrorActionPreference
    try {
        $ErrorActionPreference = 'Continue'
        $statusOutput = (& $NessusCliPath agent status 2>&1 | Out-String)
        $statusExitCode = $LASTEXITCODE
    }
    finally {
        $ErrorActionPreference = $previousErrorActionPreference
    }

    $hasRunningStatus = $statusOutput -match '(?im)^\s*Running:\s*(Yes|No)\s*$'
    $hasLinkStatus = $statusOutput -match '(?im)^\s*Link status:\s*.+\s*$'

    if (-not ($hasRunningStatus -and $hasLinkStatus)) {
        throw "Nessus Agent status command returned exit code $statusExitCode without recognizable Running and Link status fields."
    }

    $expectedControllerPattern = [regex]::Escape($ExpectedController)
    return (
        ($statusOutput -match '(?im)^\s*Running:\s*Yes\s*$') -and
        ($statusOutput -match "(?im)^\s*Link status:\s*Connected to\s+$expectedControllerPattern\s*$")
    )
}

function Test-TcpPort {
    param (
        [string]$ComputerName,
        [int]$Port,
        [int]$TimeoutSeconds
    )

    $client = New-Object System.Net.Sockets.TcpClient
    $asyncResult = $null

    try {
        $asyncResult = $client.BeginConnect($ComputerName, $Port, $null, $null)

        if (-not $asyncResult.AsyncWaitHandle.WaitOne([TimeSpan]::FromSeconds($TimeoutSeconds))) {
            return $false
        }

        $client.EndConnect($asyncResult)
        return $true
    }
    catch {
        return $false
    }
    finally {
        if ($null -ne $asyncResult) {
            $asyncResult.AsyncWaitHandle.Close()
        }

        $client.Close()
    }
}

if (-not (Test-Path -LiteralPath $NessusCliPath -PathType Leaf)) {
    Write-Error "Error: Nessus Agent CLI not found: $NessusCliPath"
    exit 1
}

if ([string]::IsNullOrWhiteSpace($EncodedLinkKey) -or $EncodedLinkKey -eq 'REPLACE_WITH_BASE64_ENCODED_TENABLE_LINK_KEY') {
    Write-Warning 'Warning: Configure $EncodedLinkKey in the remediation script before deployment.'
    exit 1
}

try {
    $LinkKeyBytes = [Convert]::FromBase64String($EncodedLinkKey)
    $LinkKey = [System.Text.Encoding]::UTF8.GetString($LinkKeyBytes)
}
catch {
    Write-Warning 'Warning: $EncodedLinkKey is not valid Base64.'
    exit 1
}

if ([string]::IsNullOrWhiteSpace($LinkKey)) {
    Write-Warning 'Warning: The decoded link key is empty.'
    exit 1
}

try {
    if (Test-NessusAgentConnected) {
        Write-Warning "Warning: Nessus Agent is already connected to $ExpectedController; no relink needed."
        exit 0
    }
}
catch {
    Write-Warning "Warning: Unable to verify Nessus Agent status: $($_.Exception.Message)"
    exit 1
}

if (-not (Test-TcpPort -ComputerName $ProxyHost -Port $ProxyPort -TimeoutSeconds $ProxyConnectTimeoutSeconds)) {
    Write-Warning "Warning: Proxy $ProxyHost`:$ProxyPort is not reachable; relink was not attempted."
    exit 1
}

try {
    $previousErrorActionPreference = $ErrorActionPreference
    try {
        $ErrorActionPreference = 'Continue'
        $linkOutput = (& $NessusCliPath agent link "--key=$LinkKey" --cloud "--proxy-host=$ProxyHost" "--proxy-port=$ProxyPort" 2>&1 | Out-String)
        $linkExitCode = $LASTEXITCODE
    }
    finally {
        $ErrorActionPreference = $previousErrorActionPreference
    }
}
catch {
    Write-Error "Error: Nessus Agent relink command could not be started: $($_.Exception.Message)"
    exit 1
}

$safeLinkOutput = $linkOutput.Replace($LinkKey, '[REDACTED]')
if (-not [string]::IsNullOrWhiteSpace($safeLinkOutput)) {
    Write-Error $safeLinkOutput.Trim()
}

if ($linkExitCode -ne 0) {
    Write-Error "Error: Nessus Agent relink failed with exit code $linkExitCode."
    exit 1
}

Write-Output 'Remediate: Nessus Agent relink command completed successfully.'
exit 0
