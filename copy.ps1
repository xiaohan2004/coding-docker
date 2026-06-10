param(
  # Source path. Use a normal host path, or prefix a container path with "container:".
  # Example host path: C:\path\to\project
  # Example container path: container:/work/project
  [Parameter(Mandatory = $true, Position = 0)]
  [string]$Source,

  # Destination path. Exactly one of Source or Destination must use "container:".
  [Parameter(Mandatory = $true, Position = 1)]
  [string]$Destination,

  # Target container name.
  [string]$Container = "codexbox"
)

$ErrorActionPreference = "Stop"

function Test-ContainerPath {
  param([string]$Path)
  return $Path.StartsWith("container:")
}

function Convert-ContainerPath {
  param([string]$Path)
  return $Path.Substring("container:".Length)
}

$sourceIsContainer = Test-ContainerPath $Source
$destinationIsContainer = Test-ContainerPath $Destination

if ($sourceIsContainer -eq $destinationIsContainer) {
  Write-Error "Use exactly one container path. Prefix the container side with 'container:', for example: container:/work/project"
}

$exists = docker ps -a --filter "name=^/$Container$" --format "{{.Names}}"
if ($exists -ne $Container) {
  Write-Error "Container '$Container' does not exist. Run .\start.ps1 first."
}

if ($sourceIsContainer) {
  $containerSource = Convert-ContainerPath $Source

  # Refuse to overwrite host output paths.
  if (Test-Path -LiteralPath $Destination) {
    Write-Error "Destination already exists: $Destination. Choose a new output path to avoid overwriting files."
  }

  $parent = Split-Path -Parent $Destination
  if ($parent) {
    New-Item -ItemType Directory -Path $parent -Force | Out-Null
  }

  docker cp "$Container`:$containerSource" $Destination
  exit $LASTEXITCODE
}

$resolvedSource = Resolve-Path -LiteralPath $Source
$containerDestination = Convert-ContainerPath $Destination

docker cp $resolvedSource.Path "$Container`:$containerDestination"
