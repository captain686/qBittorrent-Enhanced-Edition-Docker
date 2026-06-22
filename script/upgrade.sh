#!/bin/sh
set -eu

target_dir="${1:-/qbittorrent}"
release="${2:-latest}"
asset_name="qbittorrent-enhanced-nox_x86_64-linux-musl_static.zip"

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
curl -fsSL "$download_url" -o "$tmp_dir/$asset_name"
unzip -o "$tmp_dir/$asset_name" -d "$target_dir" >/dev/null
chmod +x "$target_dir/qbittorrent-nox"
