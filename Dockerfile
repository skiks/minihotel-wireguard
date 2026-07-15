FROM alpine:3.20

RUN apk add --no-cache \
    wireguard-tools \
    iptables \
    dante-server \
    tzdata

RUN mkdir -p /etc/wireguard /etc/dante

COPY entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh

EXPOSE 51820/udp

ENTRYPOINT ["/entrypoint.sh"]
