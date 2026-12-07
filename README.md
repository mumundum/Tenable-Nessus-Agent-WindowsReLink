# Intune Remediation: Tenable Nessus Agent Re-Link

These Windows PowerShell 5.1 scripts detect and remediate a Tenable Nessus Agent that is not running or is not connected to the expected Tenable controller. Deploy `Detect-NessusAgent.ps1` as the Intune detection script and `Remediate-NessusAgent.ps1` as its remediation script. Run both scripts in the 64-bit PowerShell host as SYSTEM.

## Detection

The detection script uses `nessuscli.exe agent status` to verify that:

- The Nessus Agent CLI is installed.
- The agent is running.
- The agent is connected to `sensor.cloud.tenable.com:443`.

- Exit code `0` indicates a compliant agent.
- Exit code `1` indicates that the agent is unhealthy or that detection failed.

## Remediation

Before deployment, configure these values in `Remediate-NessusAgent.ps1`:

- `$EncodedLinkKey`: the Base64-encoded Tenable agent linking key. For example, encode a key with PowerShell using `[Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes('YOUR_LINK_KEY'))`.
- `$ProxyHost`: the proxy hostname or IP address.
- `$ProxyPort`: the proxy port.
- `$ExpectedController`: the controller and port expected in the agent status output.

The remediation script checks the current status before attempting a relink. It also verifies proxy TCP connectivity, then runs `nessuscli.exe agent link` with the configured link key and proxy settings.

- Base64 is reversible encoding, not encryption. It does not protect the link key from someone who can read the script; do not treat it as secret storage.
- Exit code `0` indicates that the agent is already compliant or the relink command completed successfully.
- Exit code `1` indicates that the CLI or proxy is unavailable, configuration is incomplete, status verification failed, or relinking failed.

The link key is replaced with `[REDACTED]` in script output and error messages.

## Intune configuration

- Detection script: `Detect-NessusAgent.ps1`
- Remediation script: `Remediate-NessusAgent.ps1`
- Run scripts in 64-bit PowerShell: Enabled
- Run this script using the logged-on credentials: No
