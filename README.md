# Codex Docker Sandbox

这是一个用于运行 Codex CLI 的 Docker 隔离环境。默认不挂载宿主机目录，不使用 `-v` / `--mount`，配置和项目文件只通过 `docker cp` 做一次性复制。项目文件复制由 `copy.ps1` 负责。

## 文件结构

```text
Dockerfile
start.ps1
remove.ps1
data\auth.json
data\config.toml
backups\
```

常用脚本：

- `start.ps1`：构建镜像、创建/启动容器、同步 Codex 配置，并进入容器。它不负责复制项目文件。
- `copy.ps1`：在宿主机和容器之间复制文件，按“源路径、目标路径”的顺序传参。容器路径使用 `container:` 前缀。
- `remove.ps1`：先备份容器内 `/root/.codex`，再删除容器。

## 启动

```powershell
.\start.ps1
```

`start.ps1` 会自动处理：

- 如果没有 `codex-sandbox` 镜像，就根据 `Dockerfile` 构建。
- 如果没有 `codexbox` 容器，就创建一个没有宿主机挂载的容器。
- 如果 `data\auth.json` 和 `data\config.toml` 都存在，就复制到容器的 `/root/.codex/`。
- 最后进入容器 Bash。

进入容器后运行：

```bash
codex
```

## 同步 Codex 配置

把你自己的配置文件放在：

```text
data\auth.json
data\config.toml
```

之后运行 `start.ps1` 时会自动复制到：

```text
/root/.codex/auth.json
/root/.codex/config.toml
```

只覆盖这两个文件，不删除 `/root/.codex` 里的其他文件，也不会复制 `data` 目录里的其他文件。

`auth.json` 通常包含敏感信息，建议不要提交到 Git。根目录 `.gitignore` 默认忽略整个 `data/` 和 `backups/` 目录。

## 复制项目进容器

```powershell
.\copy.ps1 "C:\path\to\project" "container:/work/project"
```

这是 `docker cp` 的一次性复制，不是挂载。容器内修改不会实时影响宿主机原目录。

## 复制结果出容器

```powershell
.\copy.ps1 "container:/work/project" "C:\path\to\project-result"
```

如果宿主机输出路径已经存在，脚本会报错并拒绝覆盖。

## 删除容器

```powershell
.\remove.ps1
```

删除前会先备份：

```text
codexbox:/root/.codex
```

备份到：

```text
backups\时间戳\.codex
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
- `remove.ps1` 只删除 `codexbox` 容器，不执行全局 prune，不删除镜像、卷或其他容器。





