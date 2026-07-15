FROM alpine:3.23 AS builder

ARG WIREGUARD_TOOLS_VERSION=1.0.20260223
ARG WIREGUARD_TOOLS_SHA256=af459827b80bfd31b83b08077f4b5843acb7d18ad9a33a2ef532d3090f291fbf

RUN apk add --no-cache bash build-base linux-headers openresolv wget xz
RUN wget -q "https://git.zx2c4.com/wireguard-tools/snapshot/wireguard-tools-${WIREGUARD_TOOLS_VERSION}.tar.xz" -O /tmp/wireguard-tools.tar.xz \
    && echo "${WIREGUARD_TOOLS_SHA256}  /tmp/wireguard-tools.tar.xz" | sha256sum -c - \
    && tar -xJf /tmp/wireguard-tools.tar.xz -C /tmp \
    && make -C "/tmp/wireguard-tools-${WIREGUARD_TOOLS_VERSION}/src" WITH_WGQUICK=yes \
    && make -C "/tmp/wireguard-tools-${WIREGUARD_TOOLS_VERSION}/src" WITH_WGQUICK=yes DESTDIR=/out PREFIX=/usr install

FROM alpine:3.23

RUN apk add --no-cache \
    bash \
    dante-server \
    iproute2 \
    iptables \
    openresolv \
    tzdata

COPY --from=builder /out/ /
COPY entrypoint.sh /entrypoint.sh
RUN chmod 0755 /entrypoint.sh && mkdir -p /etc/wireguard /etc/dante /run

EXPOSE 51820/udp

HEALTHCHECK --interval=30s --timeout=5s --start-period=15s --retries=3 \
  CMD wg show wg0 >/dev/null 2>&1 && ss -ltn | grep -q '10.13.13.1:1080'

ENTRYPOINT ["/entrypoint.sh"]
