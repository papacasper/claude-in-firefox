# scripts/setup.ps1: idempotent Windows bootstrap (counterpart of scripts/setup).
#   1. npm ci + build
#   2. write the native-messaging manifest and register it under HKCU for Firefox
#   3. register the MCP server in Claude Code (user scope) unless -NoMcp
# Re-running only rewrites the manifest, the registry value and the MCP entry.
param([switch]$NoMcp)
$ErrorActionPreference = 'Stop'

$RepoDir = Split-Path -Parent $PSScriptRoot
Set-Location $RepoDir
$HostName = 'claude_in_firefox'
$ExtensionId = 'claude-in-firefox@diegochagas.dev'
$ManifestDir = Join-Path $env:LOCALAPPDATA 'claude-in-firefox'
$ManifestPath = Join-Path $ManifestDir "$HostName.json"
$RegistryKey = "HKCU:\Software\Mozilla\NativeMessagingHosts\$HostName"

function Install-Dependencies {
    if (Test-Path node_modules) { Write-Host 'node_modules present, skipping npm ci' } else { npm ci; if ($LASTEXITCODE) { throw 'npm ci failed' } }
    npm run build --silent
    if ($LASTEXITCODE) { throw 'build failed' }
}

function Write-NativeManifest {
    New-Item -ItemType Directory -Force $ManifestDir | Out-Null
    $manifest = [ordered]@{
        name               = $HostName
        description        = 'Claude in Firefox native messaging host'
        path               = Join-Path $RepoDir 'dist\native-host.cmd'
        type               = 'stdio'
        allowed_extensions = @($ExtensionId)
    }
    # No BOM: Firefox's JSON parser rejects one. Set-Content on PS 5.1 would add it.
    $json = $manifest | ConvertTo-Json
    [IO.File]::WriteAllText($ManifestPath, $json, (New-Object Text.UTF8Encoding($false)))
    New-Item -Force -Path $RegistryKey | Out-Null
    Set-ItemProperty -Path $RegistryKey -Name '(default)' -Value $ManifestPath
    Write-Host "native host manifest: $ManifestPath"
    Write-Host "registry key: $RegistryKey"
}

function Register-McpServer {
    $claude = Get-Command claude -ErrorAction SilentlyContinue
    $node = (Get-Command node).Source
    $server = Join-Path $RepoDir 'dist\mcp-server.js'
    if (-not $claude) { Write-Host "claude CLI not found; register manually: claude mcp add --scope user claude-in-firefox -- `"$node`" `"$server`""; return }
    # PS 5.1 turns native stderr into a terminating error under 'Stop'; "no such server" is fine here.
    $ErrorActionPreference = 'Continue'
    claude mcp remove --scope user claude-in-firefox *> $null
    claude mcp add --scope user claude-in-firefox -- $node $server
    $added = $LASTEXITCODE
    $ErrorActionPreference = 'Stop'
    if ($added) { throw "claude mcp add failed (exit $added)" }
    Write-Host 'MCP server registered in Claude Code (user scope) as claude-in-firefox'
}

Install-Dependencies
Write-NativeManifest
if (-not $NoMcp) { Register-McpServer }
Write-Host @"

Next:
  - Load the extension in Firefox: about:debugging#/runtime/this-firefox -> Load Temporary Add-on -> $RepoDir\dist\extension\manifest.json
  - For a permanent install, use a signed .xpi (upstream Releases page, or npm run sign with WEB_EXT_API_KEY / WEB_EXT_API_SECRET)
  - The toolbar badge shows "on" when the native host is connected; Claude Code then sees the claude-in-firefox tools.
"@
