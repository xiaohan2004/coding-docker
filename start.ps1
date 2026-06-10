param(
  # Container name. Keep this stable so configuration stays in the same container.
  [string]$Container = "codexbox",

  # Docker image name. The script builds it automatically when it is missing.
  [string]$Image = "codex-sandbox"
)

$ErrorActionPreference = "Stop"

function Assert-DockerReady {
  # Fail early with a clear message if Docker Desktop is not running.
  & { $ErrorActionPreference = 'Continue'; docker info *> $null }
  if ($LASTEXITCODE -ne 0) {
    Write-Error "Docker is not ready. Start Docker Desktop first, then run .\start.ps1 again."
  }
}

function Ensure-Image {
  param([string]$Name)

  # Build the image only when it is missing. This keeps the common startup path fast.
  $imageId = docker image ls $Name --format "{{.ID}}"
  if (-not $imageId) {
    Write-Host "Image '$Name' not found. Building it from Dockerfile..."
    docker build -t $Name $PSScriptRoot
  }
}

function Ensure-Container {
  param([string]$Name, [string]$ImageName)

  # Create the container once, without host bind mounts. Later runs reuse it so
  # /root/.codex and other container-local state survive between sessions.
  $existing = docker ps -a --filter "name=^/$Name$" --format "{{.Names}}"
  if ($existing -eq $Name) {
    return
  }

  Write-Host "Creating container '$Name' without host mounts..."
  docker create -it `
    --name $Name `
    --cpus=2 `
    --memory=2g `
    --pids-limit=512 `
    --security-opt=no-new-privileges `
    --cap-drop=ALL `
    $ImageName `
    bash
}

function Sync-CodexConfig {
  param([string]$Name)

  # Only these two files are copied, and only if they exist in .\data.
  # This does not mount the host directory and does not touch other files in /root/.codex.
  $dataDir = Join-Path $PSScriptRoot "data"
  $authFile = Join-Path $dataDir "auth.json"
  $configFile = Join-Path $dataDir "config.toml"

  if ((Test-Path -LiteralPath $authFile -PathType Leaf) -and (Test-Path -LiteralPath $configFile -PathType Leaf)) {
    Write-Host "Syncing data\auth.json and data\config.toml to $Name`:/root/.codex/..."
    docker start $Name *> $null
    docker exec $Name sh -lc "mkdir -p /root/.codex"
    docker cp $authFile "$Name`:/root/.codex/auth.json"
    docker cp $configFile "$Name`:/root/.codex/config.toml"
  } else {
    Write-Host "No complete data\auth.json + data\config.toml pair found. Skipping Codex config sync."
  }
}

Assert-DockerReady
Ensure-Image -Name $Image
Ensure-Container -Name $Container -ImageName $Image
Sync-CodexConfig -Name $Container

Write-Host "Entering container '$Container'. Run 'codex' inside the shell when ready."
docker start -ai $Container
