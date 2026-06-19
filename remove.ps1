param(
  # Agent type: codex or claude. Auto-detected from container name if not specified.
  [ValidateSet("codex", "claude")]
  [string]$Agent = "",

  # Container name to remove. Defaults to "codingbox-{agent}".
  [string]$Container = "",

  # Host directory where backups are stored.
  [string]$BackupRoot = (Join-Path $PSScriptRoot "backups")
)

# Auto-detect agent type from container name or find existing container
if (-not $Agent -and -not $Container) {
  # Find any codingbox-* container
  $containers = docker ps -a --filter "name=^/codingbox-" --format "{{.Names}}"
  if ($containers.Count -eq 0) {
    Write-Host "No codingbox containers found. Nothing to remove."
    exit 0
  }
  elseif ($containers.Count -eq 1) {
    $Container = $containers
    $Agent = $Container -replace "^codingbox-", ""
    Write-Host "Auto-detected container '$Container' (agent: $Agent)"
  }
  else {
    Write-Host "Multiple codingbox containers found:"
    $containers | ForEach-Object { Write-Host "  - $_" }
    Write-Host "Please specify: .\remove.ps1 -Agent <codex|claude> or -Container <name>"
    exit 1
  }
}
elseif (-not $Container) {
  # Agent specified, derive container name
  $Container = "codingbox-$Agent"
}
elseif (-not $Agent) {
  # Container specified, derive agent type
  $Agent = $Container -replace "^codingbox-", ""
  if ($Agent -notin @("codex", "claude")) {
    Write-Error "Cannot determine agent type from container name '$Container'. Please specify -Agent."
  }
}

$ErrorActionPreference = "Stop"

# Only remove the named container. This script never prunes Docker globally and
# never deletes images, volumes, or unrelated containers.
$exists = docker ps -a --filter "name=^/$Container$" --format "{{.Names}}"
if ($exists -ne $Container) {
  Write-Host "Container '$Container' does not exist. Nothing to remove."
  exit 0
}

# Back up the agent config directory before removing the container. docker cp
# can copy from stopped containers, so the container does not need to be running.
$timestamp = Get-Date -Format "yyyyMMdd-HHmmss"
$backupDir = Join-Path $BackupRoot $timestamp
$agentConfigDir = if ($Agent -eq "codex") { ".codex" } else { ".claude" }
$backupAgentDir = Join-Path $backupDir $agentConfigDir
New-Item -ItemType Directory -Path $backupDir -Force | Out-Null

Write-Host "Backing up $Container`:/root/$agentConfigDir to: $backupAgentDir"
docker cp "$Container`:/root/$agentConfigDir" $backupAgentDir
if ($LASTEXITCODE -ne 0) {
  Write-Error "Backup failed. Container '$Container' was not removed."
}

if (-not (Test-Path -LiteralPath $backupAgentDir -PathType Container)) {
  Write-Error "Backup directory was not created. Container '$Container' was not removed."
}

# The backup succeeded, so removing the container will not lose Codex settings.
Write-Host "Backup completed. Removing container '$Container'..."
docker rm -f $Container
