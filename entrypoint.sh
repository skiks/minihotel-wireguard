#!/bin/sh
set -e

WG_INTERFACE="wg0"
WG_PORT="${WG_PORT:-51820}"
WG_SUBNET="${WG_SUBNET:-10.13.13.0/24}"
SERVER_IP="${WG_SUBNET%.0/*}.1"
SERVER_PRIVATE_KEY="${WG_SERVER_PRIVATE_KEY}"
CLIENT_PUBLIC_KEY="${WG_CLIENT_PUBLIC_KEY}"
CLIENT_PSK="${WG_CLIENT_PSK}"
CLIENT_IP="${WG_SUBNET%.0/*}.2"
SOCKS5_USER="${SOCKS5_USER:-minihotel}"
SOCKS5_PASSWORD="${SOCKS5_PASSWORD:-minihotel}"

echo "=== WireGuard Egress for MiniHotel ==="
echo "Server IP: $SERVER_IP"
echo "Client IP: $CLIENT_IP"
echo "Port: $WG_PORT/udp"

# WireGuard config
cat > /etc/wireguard/${WG_INTERFACE}.conf << WGCONF
[Interface]
Address = ${SERVER_IP}/24
ListenPort = ${WG_PORT}
PrivateKey = ${SERVER_PRIVATE_KEY}

PostUp = iptables -A FORWARD -i ${WG_INTERFACE} -j ACCEPT
PostUp = iptables -A FORWARD -o ${WG_INTERFACE} -j ACCEPT
PostUp = iptables -t nat -A POSTROUTING -s ${WG_SUBNET} -o eth0 -j MASQUERADE
PostDown = iptables -D FORWARD -i ${WG_INTERFACE} -j ACCEPT
PostDown = iptables -D FORWARD -o ${WG_INTERFACE} -j ACCEPT
PostDown = iptables -t nat -D POSTROUTING -s ${WG_SUBNET} -o eth0 -j MASQUERADE

[Peer]
# toteme-mac
PublicKey = ${CLIENT_PUBLIC_KEY}
PresharedKey = ${CLIENT_PSK}
AllowedIPs = ${CLIENT_IP}/32
WGCONF

chmod 600 /etc/wireguard/${WG_INTERFACE}.conf

# Enable IP forwarding
echo 1 > /proc/sys/net/ipv4/ip_forward

# Dante SOCKS5
cat > /etc/dante/danted.conf << DANTE
logoutput: stderr
internal: ${SERVER_IP} port = 1080
external: eth0
method: username
user.privileged: root
user.unprivileged: nobody
client pass {
    from: ${WG_SUBNET} port 1-65535 to: 0.0.0.0/0
    log: connect disconnect error
}
socks pass {
    from: ${WG_SUBNET} to: 0.0.0.0/0
    log: connect disconnect error
}
DANTE

# SOCKS5 user
adduser -D -s /sbin/nologin ${SOCKS5_USER} 2>/dev/null || true
echo "${SOCKS5_USER}:${SOCKS5_PASSWORD}" | chpasswd

# Start WireGuard
echo "Starting WireGuard..."
wg-quick up ${WG_INTERFACE}
echo "WireGuard started:"
wg show ${WG_INTERFACE}

# Start dante
echo "Starting SOCKS5 proxy on ${SERVER_IP}:1080..."
danted -f /etc/dante/danted.conf -N 10
echo "SOCKS5 started"

# Keep alive
while true; do sleep 60; wg show ${WG_INTERFACE} 2>/dev/null || echo "WG check"; done
