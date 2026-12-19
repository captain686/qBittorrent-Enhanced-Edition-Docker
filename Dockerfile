FROM alpine:3.22@sha256:49340b346798875b5592e5d420241f2f9cfba5f47e62ebb1446a1b34734e898f AS downloader

ARG TARGETARCH
ARG QBITTORRENT_RELEASE=latest
ENV QBITTORRENT_HOME=/qbittorrent

RUN apk add --no-cache ca-certificates curl unzip

WORKDIR /tmp

COPY script/upgrade.sh /usr/local/bin/upgrade.sh

RUN chmod +x /usr/local/bin/upgrade.sh \
    && mkdir -p "${QBITTORRENT_HOME}" \
    && /usr/local/bin/upgrade.sh "${QBITTORRENT_HOME}" "${QBITTORRENT_RELEASE}" "${TARGETARCH}"

FROM alpine:3.22@sha256:49340b346798875b5592e5d420241f2f9cfba5f47e62ebb1446a1b34734e898f AS runtime-tools

RUN apk add --no-cache ca-certificates su-exec tzdata

FROM busybox:1.37.0-musl@sha256:ab3c17bffe320906cb217e1ef8d840a2c188a4a133b53216f6f10acb6360981d

LABEL org.opencontainers.image.title="qBittorrent Enhanced Edition" \
      org.opencontainers.image.description="Minimal Docker image for qBittorrent Enhanced Edition (qbittorrent-nox)" \
      org.opencontainers.image.source="https://github.com/captain686/qBittorrent-Enhanced-Edition-Docker" \
      org.opencontainers.image.url="https://github.com/c0re100/qBittorrent-Enhanced-Edition"

ENV QBITTORRENT_HOME=/qbittorrent \
    QBITTORRENT_CONFIG_DIR=/home/qbittorrent \
    QBITTORRENT_DOWNLOAD_DIR=/opt/download \
    QBITTORRENT_HEALTHCHECK_URL=http://127.0.0.1:8080 \
    PUID=0 \
    PGID=0 \
    UMASK=000 \
    TZ=UTC \
    HOME=/home/qbittorrent \
    PATH="/qbittorrent:${PATH}" \
    SSL_CERT_FILE=/etc/ssl/certs/ca-certificates.crt

COPY --from=downloader /qbittorrent /qbittorrent
COPY --from=runtime-tools /etc/ssl/certs/ca-certificates.crt /etc/ssl/certs/ca-certificates.crt
COPY --from=runtime-tools /lib/ld-musl-*.so.1 /lib/
COPY --from=runtime-tools /sbin/su-exec /sbin/su-exec
COPY --from=runtime-tools /usr/share/zoneinfo /usr/share/zoneinfo
COPY script/start.sh /usr/local/bin/start.sh

WORKDIR /root

RUN mkdir -p /opt/download /qbittorrent /root /etc/ssl/certs /home/qbittorrent /usr/local/share/qbittorrent \
    && printf 'qbittorrent:x:1000:1000:qBittorrent:/home/qbittorrent:/sbin/nologin\n' >> /etc/passwd \
    && printf 'qbittorrent:x:1000:\n' >> /etc/group \
    && chmod +x /qbittorrent/qbittorrent-nox /usr/local/bin/start.sh /sbin/su-exec

COPY qBittorrent.conf /usr/local/share/qbittorrent/qBittorrent.conf

HEALTHCHECK --interval=30s --timeout=5s --start-period=45s --retries=3 \
    CMD wget -q -T 3 -O /dev/null "${QBITTORRENT_HEALTHCHECK_URL}" || exit 1

ENTRYPOINT ["/usr/local/bin/start.sh"]

CMD ["qbittorrent-nox", "--confirm-legal-notice"]
