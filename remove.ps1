param(
  # Agent type filter: codex or claude. Filters containers by agent type.
  [ValidateSet("codex", "claude")]
  [string]$Agent = "",

  # Container name to remove. If not specified, auto-detect from existing containers.
  [string]$Container = "",

  # Host directory where backups are stored.
  [string]$BackupRoot = (Join-Path $PSScriptRoot "backups")
)

# Find all containers with agent-type label
$allContainers = docker ps -a --format "{{.Names}}" | ForEach-Object {
  $name = $_
  $label = docker inspect --format '{{index .Config.Labels "agent-type"}}' $name 2>$null
  if ($label -in @("codex", "claude")) {
    [PSCustomObject]@{ Name = $name; Agent = $label }
  }
} | Where-Object { $_ -ne $null }

# Apply agent type filter if specified
if ($Agent) {
  $allContainers = $allContainers | Where-Object { $_.Agent -eq $Agent }
}

# Determine target container
if (-not $Container) {
  # No container specified, auto-detect
  if ($allContainers.Count -eq 0) {
    $filterMsg = if ($Agent) { " of type '$Agent'" } else { "" }
    Write-Host "No coding agent containers found$filterMsg. Nothing to remove."
    exit 0
  }
  elseif ($allContainers.Count -eq 1) {
    $Container = $allContainers[0].Name
    $Agent = $allContainers[0].Agent
    Write-Host "Auto-detected container '$Container' (agent: $Agent)"
  }
  else {
    Write-Host "Multiple coding agent containers found:"
    $allContainers | ForEach-Object { Write-Host "  - $($_.Name) ($($_.Agent))" }
    Write-Host "`nPlease specify: .\remove.ps1 -Container <name>"
    exit 1
  }
}
else {
  # Container specified, verify it exists in all labeled containers
  $target = $allContainers | Where-Object { $_.Name -eq $Container }
  if (-not $target) {
    Write-Error "Container '$Container' not found or has no valid agent-type label."
  }

  # If agent filter also specified, verify consistency
  if ($Agent -and $target.Agent -ne $Agent) {
    Write-Error "Container '$Container' is type '$($target.Agent)', not '$Agent'."
  }

  $Agent = $target.Agent
  Write-Host "Detected agent type: $Agent (from container label)"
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
