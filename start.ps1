param(
  # Agent type to use: codex or claude
  [ValidateSet("codex", "claude")]
  [string]$Agent = "codex",

  # Container name. Defaults to "codingbox-{agent}" to avoid conflicts.
  [string]$Container = "",

  # Docker image name. Defaults to "coding-docker-{agent}".
  [string]$Image = ""
)

# Set default names based on agent type
if (-not $Container) { $Container = "codingbox-$Agent" }
if (-not $Image) { $Image = "coding-docker-$Agent" }

$ErrorActionPreference = "Stop"

function Assert-DockerReady {
  # Fail early with a clear message if Docker Desktop is not running.
  & { $ErrorActionPreference = 'Continue'; docker info *> $null }
  if ($LASTEXITCODE -ne 0) {
    Write-Error "Docker is not ready. Start Docker Desktop first, then run .\start.ps1 again."
  }
}

function Ensure-Image {
  param([string]$Name, [string]$AgentType)

  # Build the image only when it is missing. This keeps the common startup path fast.
  $imageId = docker image ls $Name --format "{{.ID}}"
  if (-not $imageId) {
    Write-Host "Image '$Name' not found. Building it from Dockerfile with AGENT=$AgentType..."
    docker build --build-arg AGENT=$AgentType -t $Name $PSScriptRoot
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
    --label "agent-type=$AgentType" `
    --cpus=2 `
    --memory=2g `
    --pids-limit=512 `
    --security-opt=no-new-privileges `
    --cap-drop=ALL `
    $ImageName `
    bash
}

function Sync-AgentConfig {
  param([string]$Name, [string]$AgentType)

  $dataDir = Join-Path $PSScriptRoot "data" $AgentType

  if ($AgentType -eq "codex") {
    # Codex: copy auth.json and config.toml to /root/.codex/
    $authFile = Join-Path $dataDir "auth.json"
    $configFile = Join-Path $dataDir "config.toml"

    if ((Test-Path -LiteralPath $authFile -PathType Leaf) -and (Test-Path -LiteralPath $configFile -PathType Leaf)) {
      Write-Host "Syncing data\codex\auth.json and data\codex\config.toml to $Name`:/root/.codex/..."
      docker start $Name *> $null
      docker exec $Name sh -lc "mkdir -p /root/.codex"
      docker cp $authFile "$Name`:/root/.codex/auth.json"
      docker cp $configFile "$Name`:/root/.codex/config.toml"
    } else {
      Write-Host "No complete data\codex\auth.json + data\codex\config.toml pair found. Skipping Codex config sync."
    }
  }
  elseif ($AgentType -eq "claude") {
    # Claude: copy settings.json and any auth files to /root/.claude/
    $settingsFile = Join-Path $dataDir "settings.json"

    if (Test-Path -LiteralPath $settingsFile -PathType Leaf) {
      Write-Host "Syncing data\claude\settings.json to $Name`:/root/.claude/..."
      docker start $Name *> $null
      docker exec $Name sh -lc "mkdir -p /root/.claude"
      docker cp $settingsFile "$Name`:/root/.claude/settings.json"
    } else {
      Write-Host "No data\claude\settings.json found. Skipping Claude config sync."
      Write-Host "Claude Code will use interactive login on first run."
    }
  }
}

Assert-DockerReady
Ensure-Image -Name $Image -AgentType $Agent
Ensure-Container -Name $Container -ImageName $Image
Sync-AgentConfig -Name $Container -AgentType $Agent

$agentCmd = if ($Agent -eq "codex") { "codex" } else { "claude" }
Write-Host "Entering container '$Container'. Run '$agentCmd' inside the shell when ready."
docker start -ai $Container
