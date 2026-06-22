# [qBittorrent-Enhanced-Edition](https://github.com/c0re100/qBittorrent-Enhanced-Edition) Docker Image

基于上游 `qBittorrent-Enhanced-Edition` 发布的预编译 `qbittorrent-nox` 静态包构建的 Docker 镜像。

> 本仓库不编译 qBittorrent 源码，而是在构建镜像时直接下载上游最新 release。

## 快速开始

先准备持久化目录：

```bash
mkdir -p root downloads
```

示例 `docker-compose.yml`：

```yml
version: '3.5'

services:
  qbittorrent:
    container_name: qBittorrent
    image: ghcr.io/captain686/qbittorrent:latest
    environment:
      - PUID=1000
      - PGID=1000
      - UMASK=000
    volumes:
      - $PWD/root:/home/qbittorrent
      - $PWD/downloads:/opt/download
    ports:
      - 8080:8080
      - 55320:55320/tcp
      - 55320:55320/udp
    tty: true
    restart: always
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
- `PUID` / `PGID` → 可选，用于让容器以指定宿主机用户身份运行，减少挂载目录权限问题；默认不设置时以 root 运行
- `UMASK` → 可选，默认 `000`

镜像内置 `qBittorrent.conf` 作为首次启动预配置。容器创建时如果挂载目录中还不存在 `/home/qbittorrent/.config/qBittorrent/qBittorrent.conf`，启动脚本会自动复制预配置；如果该文件已经存在，则不会覆盖用户已有配置。

## 本地构建与验证

本地构建镜像：

```bash
docker build -t qbittorrent-ee .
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

`check.sh` 在检测到上游有新版本时会输出 `true`，并更新仓库中的 `qbittorrent-nox_version`；否则输出 `false`。

## 自动更新流程

- `check.sh` 会查询 GitHub Releases API，读取上游最新 tag 和静态包下载地址
- 只有当检测到新版本且下载地址可用时，才会更新 `qbittorrent-nox_version`
- `.github/workflows/Docker_Image_Build.yml` 每天定时运行，也支持手动触发
- 当 `check.sh` 返回 `true` 时，workflow 才会构建并推送镜像，同时提交更新后的 `qbittorrent-nox_version`

## 相关脚本

- `script/upgrade.sh`：在 `docker build` 阶段下载并解压上游静态包到 `/qbittorrent`，支持通过 `QBITTORRENT_RELEASE` 固定指定 release
- `script/start.sh`：容器启动入口，负责设置 `umask`、准备配置/下载目录、首次启动复制内置预配置，导出 `HOME` / `XDG_CONFIG_HOME` / `XDG_CACHE_HOME`，并在设置 `PUID`/`PGID` 时切换到非 root 用户后再执行 `qbittorrent-nox`
- `Dockerfile`：使用多阶段镜像，下载阶段获取上游二进制，最终运行阶段只保留二进制、证书、`su-exec` 与启动脚本，并增加了 WebUI 健康检查；镜像内预置了 `1000:1000` 的 `qbittorrent` 用户条目，便于非 root 运行时提供稳定的用户身份解析

## 注意事项

- 镜像构建依赖网络，默认会拉取上游最新 release；如需可重复构建，可通过 `QBITTORRENT_RELEASE` 固定版本
- 容器默认提供 `PUID` / `PGID` / `UMASK` 环境变量，便于在需要时切换为非 root 方式运行并控制挂载目录权限行为
- 镜像内置了针对 WebUI `http://127.0.0.1:8080` 的健康检查；如果你修改了 WebUI 端口或绑定行为，需要同步调整 `QBITTORRENT_HEALTHCHECK_URL`
- `docker-compose.yml` 默认使用自定义 bridge 网络与显式端口映射；如果你调整宿主机端口，请同步更新访问方式与防火墙规则
- `docker-compose.yml` 现已改为使用与 CI 一致的 GHCR 镜像地址
