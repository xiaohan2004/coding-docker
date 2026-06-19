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

- 根据 `-Agent` 参数构建对应的 Docker 镜像（如 `coding-docker-codex` 或 `coding-docker-claude`）
- 创建对应的容器（如 `codingbox-codex` 或 `codingbox-claude`）
- 同步 `data/{agent}/` 目录下的配置文件到容器
- 进入容器 Bash

### 2. 在容器内运行 Agent

**Codex：**

```bash
codex
```

**Claude Code：**

```bash
claude
```

> **注意**：Claude Code 首次运行时需要交互式登录认证。

### 3. 自定义容器和镜像名称

```powershell
.\start.ps1 -Agent claude -Container "my-claude" -Image "my-claude-img"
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
# 自动检测（推荐）- 如果只有一个 codingbox 容器，自动选择
.\remove.ps1

# 指定 agent 类型
.\remove.ps1 -Agent codex
.\remove.ps1 -Agent claude

# 指定容器名
.\remove.ps1 -Container codingbox-claude
```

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
