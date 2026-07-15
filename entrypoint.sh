#!/bin/sh
set -eu
umask 077

WG_INTERFACE="wg0"
WG_PORT="${WG_PORT:-51820}"
WG_SUBNET="${WG_SUBNET:-10.13.13.0/24}"
SERVER_IP="10.13.13.1"
CLIENT_IP="10.13.13.2"
SOCKS5_USER="${SOCKS5_USER:-minihotel}"

for required in WG_SERVER_PRIVATE_KEY WG_CLIENT_PUBLIC_KEY WG_CLIENT_PSK SOCKS5_PASSWORD; do
    eval "value=\${$required:-}"
    if [ -z "$value" ]; then
        echo "ERROR: required environment variable $required is missing" >&2
        exit 1
    fi
done

cat > "/etc/wireguard/${WG_INTERFACE}.conf" <<WGCONF
[Interface]
Address = ${SERVER_IP}/24
ListenPort = ${WG_PORT}
PrivateKey = ${WG_SERVER_PRIVATE_KEY}
PostUp = iptables -A FORWARD -i ${WG_INTERFACE} -j ACCEPT
PostUp = iptables -A FORWARD -o ${WG_INTERFACE} -j ACCEPT
PostUp = iptables -t nat -A POSTROUTING -s ${WG_SUBNET} -o eth0 -j MASQUERADE
PostDown = iptables -D FORWARD -i ${WG_INTERFACE} -j ACCEPT
PostDown = iptables -D FORWARD -o ${WG_INTERFACE} -j ACCEPT
PostDown = iptables -t nat -D POSTROUTING -s ${WG_SUBNET} -o eth0 -j MASQUERADE

[Peer]
# toteme-mac
PublicKey = ${WG_CLIENT_PUBLIC_KEY}
PresharedKey = ${WG_CLIENT_PSK}
AllowedIPs = ${CLIENT_IP}/32
WGCONF
chmod 0600 "/etc/wireguard/${WG_INTERFACE}.conf"

cat > /etc/dante/danted.conf <<DANTE
logoutput: stderr
internal: ${SERVER_IP} port = 1080
external: eth0
socksmethod: username
user.privileged: root
user.unprivileged: nobody
client pass {
    from: ${WG_SUBNET} to: 0.0.0.0/0
    log: connect disconnect error
}
socks pass {
    from: ${WG_SUBNET} to: 0.0.0.0/0
    command: connect
    log: connect disconnect error
}
DANTE
chmod 0600 /etc/dante/danted.conf

adduser -D -H -s /sbin/nologin "$SOCKS5_USER" 2>/dev/null || true
echo "${SOCKS5_USER}:${SOCKS5_PASSWORD}" | chpasswd

cleanup() {
    wg-quick down "$WG_INTERFACE" >/dev/null 2>&1 || true
}
trap cleanup EXIT INT TERM

wg-quick up "$WG_INTERFACE"
sockd -D -f /etc/dante/danted.conf

printf 'READY wireguard-tools=%s interface=%s udp=%s socks=%s:1080 peer=toteme-mac\n' \
    "$(wg --version | awk '{print $2}')" "$WG_INTERFACE" "$WG_PORT" "$SERVER_IP"

while :; do
    wg show "$WG_INTERFACE" >/dev/null
    ss -ltn | grep -q "${SERVER_IP}:1080"
    sleep 30
done
