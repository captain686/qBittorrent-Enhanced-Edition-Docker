#!/bin/sh
set -eu

config_dir="${QBITTORRENT_CONFIG_DIR:-/home/qbittorrent}"
download_dir="${QBITTORRENT_DOWNLOAD_DIR:-/opt/download}"
umask_value="${UMASK:-000}"
puid="${PUID:-0}"
pgid="${PGID:-0}"
legacy_config_file="/root/.config/qBittorrent/qBittorrent.conf"

# Older images mounted the host config directory at /root. If the new location
# has no config yet and a legacy config or /root bind mount is present, keep
# using /root so existing users can upgrade in place without losing data.
if [ "$config_dir" = "/home/qbittorrent" ] \
    && [ ! -f "$config_dir/.config/qBittorrent/qBittorrent.conf" ] \
    && { [ -f "$legacy_config_file" ] || grep -q ' /root ' /proc/mounts 2>/dev/null; }; then
    config_dir="/root"
fi

cache_dir="${XDG_CACHE_HOME:-$config_dir/.cache}"
xdg_config_dir="${XDG_CONFIG_HOME:-$config_dir/.config}"
default_config_file="${QBITTORRENT_DEFAULT_CONFIG_FILE:-/usr/local/share/qbittorrent/qBittorrent.conf}"
qbittorrent_config_dir="$xdg_config_dir/qBittorrent"
qbittorrent_config_file="$qbittorrent_config_dir/qBittorrent.conf"

case "$puid" in
    ''|*[!0-9]*)
        echo "start.sh: PUID must be a numeric uid: ${puid}" >&2
        exit 1
        ;;
esac
case "$pgid" in
    ''|*[!0-9]*)
        echo "start.sh: PGID must be a numeric gid: ${pgid}" >&2
        exit 1
        ;;
esac
case "$umask_value" in
    [0-7][0-7][0-7]|[0-7][0-7][0-7][0-7]) ;;
    *)
        echo "start.sh: invalid UMASK: ${umask_value}" >&2
        exit 1
        ;;
esac

mkdir -p "$config_dir" "$download_dir" "$cache_dir" "$xdg_config_dir" "$qbittorrent_config_dir"
if [ ! -f "$qbittorrent_config_file" ] && [ -f "$default_config_file" ]; then
    cp "$default_config_file" "$qbittorrent_config_file"
fi
umask "$umask_value"

export HOME="$config_dir"
export XDG_CONFIG_HOME="$xdg_config_dir"
export XDG_CACHE_HOME="$cache_dir"

if [ "$puid" = "0" ] && [ "$pgid" = "0" ]; then
    exec "$@"
fi
if [ "$puid" = "0" ] || [ "$pgid" = "0" ]; then
    echo "start.sh: PUID and PGID must both be non-zero to drop privileges; running as root" >&2
    exec "$@"
fi

chown -R "$puid:$pgid" "$config_dir" "$cache_dir" "$xdg_config_dir" 2>/dev/null || true
download_owner="$(stat -c '%u:%g' "$download_dir" 2>/dev/null || true)"
if [ "$download_owner" != "$puid:$pgid" ]; then
    chown -R "$puid:$pgid" "$download_dir" 2>/dev/null || true
fi

# su-exec may reset HOME to "/" when the target UID has no /etc/passwd entry
# (for example an arbitrary PUID on a CI runner), so restore the environment
# after dropping privileges.
# shellcheck disable=SC2016 # variables are expanded by the child shell
exec /sbin/su-exec "$puid:$pgid" /bin/sh -c \
    'export HOME="$1" XDG_CONFIG_HOME="$2" XDG_CACHE_HOME="$3"; shift 3; exec "$@"' \
    sh "$config_dir" "$xdg_config_dir" "$cache_dir" "$@"
