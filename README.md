# Coding Docker Sandbox

🐳 基于 Docker 的多 CLI 编码代理隔离执行环境。支持按需切换 Claude Code、Codex CLI 等主流编码代理，在安全沙箱中完成开发任务，保护主机环境安全。

默认不挂载宿主机目录，不使用 `-v` / `--mount`，配置和项目文件只通过 `docker cp` 做一次性复制。

## 支持的 Agent

| Agent | CLI 命令 | 安装方式 |
|-------|----------|----------|
| **Codex** | `codex` | npm (`@openai/codex`) |
| **Claude Code** | `claude` | 原生安装脚本 |

## 文件结构

```text
Dockerfile            # 参数化 Dockerfile，通过 AGENT 参数选择安装哪个 CLI
start.ps1             # 启动脚本（构建、创建容器、同步配置、进入容器）
copy.ps1              # 文件复制脚本（宿主机 <-> 容器）
remove.ps1            # 容器删除脚本（先备份再删除）
data/
  codex/              # Codex 配置目录
    auth.json         # OpenAI API 密钥
    config.toml       # Codex CLI 运行时配置
  claude/             # Claude 配置目录
    settings.json     # Claude Code 设置
backups/              # 容器内配置的备份目录
```

常用脚本：

- `start.ps1`：构建镜像、创建/启动容器、同步 Agent 配置，并进入容器。
- `copy.ps1`：在宿主机和容器之间复制文件，按"源路径、目标路径"的顺序传参。容器路径使用 `container:` 前缀。
- `remove.ps1`：先备份容器内 Agent 配置，再删除容器。

## 快速开始

### 1. 选择并启动 Agent

**使用 Codex（默认）：**

```powershell
.\start.ps1
# 或显式指定
.\start.ps1 -Agent codex
```

**使用 Claude Code：**

```powershell
.\start.ps1 -Agent claude
```

`start.ps1` 会自动处理：

**镜像：**
- 如果对应镜像不存在（如 `coding-docker-codex`），自动从 Dockerfile 构建
- 如果已存在，跳过构建直接使用

**容器：**
- 如果对应容器不存在，自动创建（无宿主机挂载，限制 CPU/内存/进程数）
- 如果已存在，直接复用（容器内的文件和配置会保留）

**配置同步：**
- 检查 `data/{agent}/` 目录下是否有配置文件
- 有 → 复制到容器内对应目录（如 `/root/.codex/` 或 `/root/.claude/`）
- 没有 → 跳过同步，使用容器内现有配置或首次运行时交互配置

**默认命名规则：**

| 参数 | 默认值 | 示例 |
|------|--------|------|
| `-Agent` | `codex` | - |
| `-Container` | `codingbox-{agent}` | `codingbox-codex`、`codingbox-claude` |
| `-Image` | `coding-docker-{agent}` | `coding-docker-codex`、`coding-docker-claude` |

> 每个 agent 类型默认只能有一个容器。如需运行多个同类型容器，使用 `-Container` 参数指定不同名称。

### 2. 在容器内运行 Agent

**Codex：**

```bash
codex
```

**Claude Code：**

```bash
claude
```

### 3. 自定义容器和镜像名称

```powershell
.\start.ps1 -Agent claude -Container "claude-frontend" -Image "claude-img-v2"
```

## 配置同步

### Codex 配置

把配置文件放在：

```text
data\codex\auth.json      # 包含 OPENAI_API_KEY
data\codex\config.toml    # 模型、API 地址等配置
```

运行 `start.ps1 -Agent codex` 时会自动复制到容器的 `/root/.codex/`。

### Claude 配置

把配置文件放在：

```text
data\claude\settings.json  # Claude Code 设置
```

运行 `start.ps1 -Agent claude` 时会自动复制到容器的 `/root/.claude/`。

> 配置文件只覆盖指定文件，不删除目标目录里的其他文件。`data/` 目录包含敏感信息，默认不提交 Git。

## 复制项目进容器

```powershell
.\copy.ps1 "C:\path\to\project" "codingbox-codex:/work/project"
# 或
.\copy.ps1 "C:\path\to\project" "codingbox-claude:/work/project"
```

这是 `docker cp` 的一次性复制，不是挂载。容器内修改不会实时影响宿主机原目录。

## 复制结果出容器

```powershell
.\copy.ps1 "codingbox-codex:/work/project" "C:\path\to\project-result"
```

如果宿主机输出路径已经存在，脚本会报错并拒绝覆盖。

## 删除容器

```powershell
# 自动检测：只有一个容器时自动选择，多个时列出让用户选
.\remove.ps1

# 按 agent 类型过滤：只查找该类型的容器
.\remove.ps1 -Agent codex
.\remove.ps1 -Agent claude

# 指定容器名：直接删除指定容器
.\remove.ps1 -Container codingbox-claude

# 组合使用：验证容器类型后删除
.\remove.ps1 -Agent claude -Container claude-frontend
```

**自动检测逻辑：**

脚本会查找所有带 `agent-type` 标签的容器，根据数量决定行为：

| 容器数量 | 行为 |
|---------|------|
| 0 个 | 提示无容器，退出 |
| 1 个 | 自动选择并删除 |
| 多个 | 列出所有容器，提示用 `-Container` 指定 |

**按类型过滤**（`-Agent`）：在查找结果中只保留指定类型的容器，再按上述逻辑处理。

删除前会先备份容器内的 Agent 配置到：

```text
backups\时间戳\
```

如果备份失败，容器不会被删除。

## 访问宿主机 localhost

容器里的 `localhost` 是容器自己。如果容器需要访问宿主机上的服务，例如宿主机的 `http://localhost:3000`，在容器里使用：

```text
http://host.docker.internal:3000
```

## 安全边界

- 不使用 `-v` 或 `--mount`，不把宿主机目录挂进容器。
- 不挂载 Docker socket。
- 不使用 `--privileged`。
- 不使用设备直通。
- `docker cp` 是手动指定路径的一次性复制，不会给容器持续访问宿主机目录的能力。
- 每个 Agent 使用独立的容器和镜像，互不干扰。

## 添加更多 Agent

要添加新的 coding agent CLI，需要：

1. **修改 `Dockerfile`**：在 `RUN if [ "$AGENT" = ... ]` 条件中添加新的安装分支
2. **修改 `start.ps1`**：在 `[ValidateSet]` 中添加新 agent 名称
3. **创建配置目录**：在 `data/` 下创建新 agent 的配置目录
