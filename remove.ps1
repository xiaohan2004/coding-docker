param(
  # Container name to remove.
  [string]$Container = "codexbox",

  # Host directory where /root/.codex backups are stored.
  [string]$BackupRoot = (Join-Path $PSScriptRoot "backups")
)

$ErrorActionPreference = "Stop"

# Only remove the named container. This script never prunes Docker globally and
# never deletes images, volumes, or unrelated containers.
$exists = docker ps -a --filter "name=^/$Container$" --format "{{.Names}}"
if ($exists -ne $Container) {
  Write-Host "Container '$Container' does not exist. Nothing to remove."
  exit 0
}

# Back up the full Codex config directory before removing the container. docker cp
# can copy from stopped containers, so the container does not need to be running.
$timestamp = Get-Date -Format "yyyyMMdd-HHmmss"
$backupDir = Join-Path $BackupRoot $timestamp
$backupCodexDir = Join-Path $backupDir ".codex"
New-Item -ItemType Directory -Path $backupDir -Force | Out-Null

Write-Host "Backing up $Container`:/root/.codex to: $backupCodexDir"
docker cp "$Container`:/root/.codex" $backupCodexDir
if ($LASTEXITCODE -ne 0) {
  Write-Error "Backup failed. Container '$Container' was not removed."
}

if (-not (Test-Path -LiteralPath $backupCodexDir -PathType Container)) {
  Write-Error "Backup directory was not created. Container '$Container' was not removed."
}

# The backup succeeded, so removing the container will not lose Codex settings.
Write-Host "Backup completed. Removing container '$Container'..."
docker rm -f $Container
