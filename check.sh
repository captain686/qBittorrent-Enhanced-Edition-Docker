#!/usr/bin/env bash
set -euo pipefail

REPO="c0re100/qBittorrent-Enhanced-Edition"
API_URL="https://api.github.com/repos/${REPO}/releases/latest"
VERSION_FILE="qbittorrent-nox_version"
ASSETS=(
    "qbittorrent-enhanced-nox_x86_64-linux-musl_static.zip"
    "qbittorrent-enhanced-nox_aarch64-linux-musl_static.zip"
)

die() {
    echo "check.sh: $*" >&2
    exit 1
}

command -v curl >/dev/null 2>&1 || die "curl is required"
command -v jq >/dev/null 2>&1 || die "jq is required"

curl_args=(
    -fsSL
    --retry 3
    --retry-delay 2
    --retry-all-errors
    --connect-timeout 15
    --max-time 60
    -H "Accept: application/vnd.github+json"
    -H "X-GitHub-Api-Version: 2022-11-28"
)
if [ -n "${GITHUB_TOKEN:-}" ]; then
    curl_args+=(-H "Authorization: Bearer ${GITHUB_TOKEN}")
fi

release_json="$(curl "${curl_args[@]}" "$API_URL")" \
    || die "failed to fetch latest release from ${API_URL}"

latest_tag="$(printf '%s' "$release_json" | jq -r '.tag_name // empty')"
[ -n "$latest_tag" ] || die "latest release is missing tag_name"
[[ "$latest_tag" =~ ^[A-Za-z0-9._-]+$ ]] || die "unexpected tag name: ${latest_tag}"

for asset in "${ASSETS[@]}"; do
    download_url="$(printf '%s' "$release_json" \
        | jq -r --arg name "$asset" \
            '[.assets[]? | select(.name == $name) | .browser_download_url][0] // empty')"
    [ -n "$download_url" ] || die "release ${latest_tag} is missing asset ${asset}"

    http_code="$(curl -sIL --retry 3 --retry-delay 2 --retry-all-errors \
        --connect-timeout 15 --max-time 60 \
        -o /dev/null -w '%{http_code}' "$download_url" || true)"
    [ "$http_code" = "200" ] \
        || die "asset ${asset} is not downloadable (HTTP ${http_code:-unknown})"
done

current_version=""
if [ -f "$VERSION_FILE" ]; then
    current_version="$(tr -d '[:space:]' < "$VERSION_FILE")"
fi

if [ "$current_version" = "$latest_tag" ]; then
    echo 'false'
else
    printf '%s\n' "$latest_tag" > "$VERSION_FILE"
    echo 'true'
fi
