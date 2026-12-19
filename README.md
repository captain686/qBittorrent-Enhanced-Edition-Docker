# [qBittorrent-Enhanced-Edition](https://github.com/c0re100/qBittorrent-Enhanced-Edition) Docker Image

基于上游 `qBittorrent-Enhanced-Edition` 发布的预编译 `qbittorrent-nox` 静态包构建的 Docker 镜像，支持 `linux/amd64` 与 `linux/arm64`。

> 本仓库不编译 qBittorrent 源码，而是在构建镜像时直接下载上游最新 release。

## 快速开始

先准备持久化目录和配置文件：

```bash
mkdir -p root downloads
cp .env.example .env
```

按需修改 `.env`（`PUID` / `PGID` / `UMASK` / `TZ` / 宿主机目录 / 端口等），`docker compose` 会自动加载同目录下的 `.env`。可从 `.env.example` 查看全部变量及默认值。

示例 `docker-compose.yml`（已支持 `.env` 插值，以下为默认值）：

```yml
services:
  qbittorrent:
    container_name: qBittorrent
    image: ghcr.io/captain686/qbittorrent:latest
    environment:
      - PUID=1000
      - PGID=1000
      - UMASK=000
      - TZ=UTC
    volumes:
      - ./root:/home/qbittorrent
      - ./downloads:/opt/download
    ports:
      - 8080:8080
      - 55320:55320/tcp
      - 55320:55320/udp
    restart: unless-stopped
    stop_grace_period: 30s
    security_opt:
      - no-new-privileges:true
    logging:
      driver: json-file
      options:
        max-size: "10m"
        max-file: "3"
    networks:
      - qbittorrent

networks:
  qbittorrent:
    driver: bridge
```

> 当前 GitHub Actions 自动发布到 `ghcr.io/captain686/qbittorrent:latest`。  
> 如果你仍使用 Docker Hub 版本，可将 `image` 改为 `captain686/qbittorrent`。

启动：

```bash
docker compose up -d
# 或
# docker-compose up -d
```

首次启动后，在容器日志中获取 `admin` 临时密码：

```bash
docker logs -f qBittorrent
```

WebUI 默认访问地址：

```text
http://<主机IP>:8080
```

默认端口映射：

- `8080/tcp` → qBittorrent WebUI
- `55320/tcp` → BitTorrent 传输端口
- `55320/udp` → BitTorrent DHT / UDP 传输端口

## 目录说明

- `./root` → 容器 `/home/qbittorrent`，用于持久化 qBittorrent 配置、缓存与用户家目录内容
- `./downloads` → 容器 `/opt/download`，用于存放下载内容
- `PUID` / `PGID` → 可选，用于让容器以指定宿主机用户身份运行，减少挂载目录权限问题；两者都不设置时以 root 运行，只设置其中一个时会给出警告并以 root 运行
- `UMASK` → 可选，默认 `000`，仅接受 3~4 位八进制数
- `TZ` → 可选，默认 `UTC`，镜像内置 tzdata，可设置为 `Asia/Shanghai` 等时区
- `.env.example` → Docker Compose 环境变量示例；复制为 `.env` 后生效，`.env` 已被 `.gitignore` 与 `.dockerignore` 忽略

镜像内置 `qBittorrent.conf` 作为首次启动预配置。容器创建时如果挂载目录中还不存在 `/home/qbittorrent/.config/qBittorrent/qBittorrent.conf`，启动脚本会自动复制预配置；如果该文件已经存在，则不会覆盖用户已有配置。

## 无损升级说明

- 旧版本镜像把宿主机配置目录挂载到容器 `/root`，配置位于 `/root/.config/qBittorrent/qBittorrent.conf`；当前版本默认使用 `/home/qbittorrent`。
- **旧 compose 保持不动、只换新镜像也可无损升级**：如果 `/home/qbittorrent` 下还没有配置，且检测到 `/root` 挂载或旧配置存在，启动脚本会自动回退使用 `/root` 作为配置/家目录，原有配置、`BT_backup`、缓存与下载都会保留。
- **推荐迁移方式**：保持宿主机 `./root`、`./downloads` 目录不变，将 compose 的配置卷改为 `./root:/home/qbittorrent`（新 `docker-compose.yml` / `.env.example` 已如此配置），下载目录继续映射到 `/opt/download`。
- 升级前建议备份 `./root/.config/qBittorrent` 与 `./root/.local/share/qBittorrent`。qBittorrent 首次启动会把配置迁移到新的 `MigrationVersion`，降级回旧版可能无法识别新配置。
- 如果旧配置中手写了 `/root/...` 绝对路径（如额外保存路径、监视目录），迁移到 `/home/qbittorrent` 后需要同步修改为对应新路径。

## 本地构建与验证

本地构建镜像：

```bash
docker build -t qbittorrent-ee .
```

如需构建多架构镜像（需要 Buildx 与 QEMU）：

```bash
docker buildx build --platform linux/amd64,linux/arm64 -t <registry>/<image>:tag --push .
```

如需固定上游版本而不是始终跟随最新 release：

```bash
docker build --build-arg QBITTORRENT_RELEASE=release-5.2.1.10 -t qbittorrent-ee .
```

验证二进制是否可启动：

```bash
docker run --rm qbittorrent-ee qbittorrent-nox -v
```

验证非 root 运行：

```bash
docker run --rm -e PUID=$(id -u) -e PGID=$(id -g) qbittorrent-ee qbittorrent-nox -v
```

运行与 CI 相同的上游版本检查：

```bash
bash check.sh
```

`check.sh` 依赖 `bash`、`curl`、`jq`；设置 `GITHUB_TOKEN` 可避免 GitHub API 限流。检测到上游有新版本且 `x86_64` / `aarch64` 静态包均可下载时输出 `true` 并更新 `qbittorrent-nox_version`；无更新时输出 `false`；接口或下载地址校验失败时以非零状态退出并输出错误信息。

## 自动更新流程

- `check.sh` 查询 GitHub Releases API（`curl` + `jq`），读取上游最新 tag 并校验两个架构的静态包下载地址
- 只有当检测到新版本且两个架构的静态包均可下载（HTTP 200）时，才会更新 `qbittorrent-nox_version`
- `.github/workflows/Docker_Image_Build.yml` 每天定时运行，也支持手动触发
- 当 `check.sh` 返回 `true` 时，workflow 会把检测到的 tag 作为 `QBITTORRENT_RELEASE` 传入构建，使用 Buildx 构建并推送 `linux/amd64` + `linux/arm64` 镜像（`latest` 和版本 tag），同时提交更新后的 `qbittorrent-nox_version`
- `.github/workflows/CI.yml` 在 push / pull request 时运行 `shellcheck`、固定版本构建、root/非 root 冒烟测试和 WebUI 健康检查测试

## 相关脚本

- `script/upgrade.sh <target_dir> [release] [arch]`：在 `docker build` 阶段按目标架构（`amd64`/`x86_64` 或 `arm64`/`aarch64`）下载并校验、解压上游静态包到 `/qbittorrent`，支持通过 `QBITTORRENT_RELEASE` 固定指定 release，带下载重试、超时和 zip 完整性校验
- `script/start.sh`：容器启动入口，负责校验 `PUID`/`PGID`/`UMASK`、设置 `umask`、准备配置/下载/缓存目录、首次启动复制内置预配置，导出 `HOME` / `XDG_CONFIG_HOME` / `XDG_CACHE_HOME`，并在 `PUID`/`PGID` 均为非零时切换到非 root 用户后再执行 `qbittorrent-nox`；下载目录仅在属主不匹配时才递归 `chown`，避免每次启动扫描大型下载库；同时兼容旧版 `/root` 挂载以支持无损升级
- `Dockerfile`：使用固定 digest 的多阶段镜像（`alpine:3.22` 下载/工具阶段 + `busybox:1.37.0-musl` 运行阶段），按 `TARGETARCH` 下载对应架构二进制与 musl loader，运行阶段仅保留二进制、证书、`su-exec`、时区数据、启动脚本与预置的 `qBittorrent.conf`，并增加了 WebUI 健康检查；镜像内预置了 `1000:1000` 的 `qbittorrent` 用户条目，便于非 root 运行时提供稳定的用户身份解析

## 注意事项

- 镜像构建依赖网络，默认会拉取上游最新 release；`latest` 作为 Docker 构建参数不会自动使下载层缓存失效，本地重复构建建议显式传入 `QBITTORRENT_RELEASE` 或使用 `--no-cache`
- 镜像支持 `linux/amd64` 与 `linux/arm64`（通过 Buildx 构建）；其他架构未适配
- 容器默认提供 `PUID` / `PGID` / `UMASK` / `TZ` 环境变量，便于在需要时切换为非 root 方式运行并控制挂载目录权限行为
- 镜像内置了针对 WebUI `http://127.0.0.1:8080` 的健康检查；如果 WebUI 能响应（即使返回 `401` 需要登录）即视为健康；如果你修改了 WebUI 端口或绑定行为，需要同步调整 `QBITTORRENT_HEALTHCHECK_URL`
- `docker-compose.yml` 默认使用自定义 bridge 网络与显式端口映射，并配置了日志轮转与 `no-new-privileges`；如果你调整宿主机端口，请同步更新访问方式与防火墙规则
- `docker-compose.yml` 现已改为使用与 CI 一致的 GHCR 镜像地址
