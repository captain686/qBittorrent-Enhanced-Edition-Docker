#!/bin/sh
set -eu

target_dir="${1:-/qbittorrent}"
release="${2:-latest}"
arch_input="${3:-$(uname -m)}"

case "$arch_input" in
    amd64|x86_64) arch="x86_64" ;;
    arm64|aarch64) arch="aarch64" ;;
    *)
        echo "upgrade.sh: unsupported architecture: ${arch_input}" >&2
        exit 1
        ;;
esac

asset_name="qbittorrent-enhanced-nox_${arch}-linux-musl_static.zip"
tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

case "$release" in
    latest)
        download_url="https://github.com/c0re100/qBittorrent-Enhanced-Edition/releases/latest/download/${asset_name}"
        ;;
    *)
        download_url="https://github.com/c0re100/qBittorrent-Enhanced-Edition/releases/download/${release}/${asset_name}"
        ;;
esac

mkdir -p "$target_dir"
curl -fsSL \
    --retry 3 \
    --retry-delay 2 \
    --retry-all-errors \
    --connect-timeout 15 \
    --max-time 300 \
    --proto '=https' \
    --tlsv1.2 \
    "$download_url" -o "$tmp_dir/$asset_name"
unzip -t "$tmp_dir/$asset_name" >/dev/null
unzip -o "$tmp_dir/$asset_name" -d "$target_dir" >/dev/null
chmod +x "$target_dir/qbittorrent-nox"
