#!/bin/sh
set -eu

config_dir="${QBITTORRENT_CONFIG_DIR:-/root}"
download_dir="${QBITTORRENT_DOWNLOAD_DIR:-/opt/download}"
umask_value="${UMASK:-000}"
puid="${PUID:-0}"
pgid="${PGID:-0}"
cache_dir="${XDG_CACHE_HOME:-$config_dir/.cache}"
xdg_config_dir="${XDG_CONFIG_HOME:-$config_dir/.config}"
default_config_file="${QBITTORRENT_DEFAULT_CONFIG_FILE:-/usr/local/share/qbittorrent/qBittorrent.conf}"
qbittorrent_config_dir="$xdg_config_dir/qBittorrent"
qbittorrent_config_file="$qbittorrent_config_dir/qBittorrent.conf"

mkdir -p "$config_dir" "$download_dir" "$cache_dir" "$xdg_config_dir" "$qbittorrent_config_dir"
if [ ! -f "$qbittorrent_config_file" ] && [ -f "$default_config_file" ]; then
    cp "$default_config_file" "$qbittorrent_config_file"
fi
chmod 777 "$download_dir" 2>/dev/null || true
umask "$umask_value"

export HOME="$config_dir"
export XDG_CONFIG_HOME="$xdg_config_dir"
export XDG_CACHE_HOME="$cache_dir"

if [ "$puid" = "0" ] || [ "$pgid" = "0" ]; then
    exec "$@"
fi

chown -R "$puid:$pgid" "$config_dir" "$download_dir" 2>/dev/null || true
exec /sbin/su-exec "$puid:$pgid" "$@"
