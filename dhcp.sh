#!/usr/bin/env bash
set -euo pipefail

SUBNET="10.0.0.0"
NETMASK="255.0.0.0"
GATEWAY="10.0.0.254"
DNS="10.0.0.2"
DOMAIN="dhcnhn.com"

to_seconds() {
    local val="$1"
    if [[ "$val" =~ ^([0-9]+(\.[0-9]+)?)([smhdSMHD]?)$ ]]; then
        local num="${BASH_REMATCH[1]}"
        local unit="${BASH_REMATCH[3],,}"
        case "$unit" in
            ""|s) LC_ALL=C awk "BEGIN { printf \"%.0f\", $num }" ;;
            m)    LC_ALL=C awk "BEGIN { printf \"%.0f\", $num * 60 }" ;;
            h)    LC_ALL=C awk "BEGIN { printf \"%.0f\", $num * 3600 }" ;;
            d)    LC_ALL=C awk "BEGIN { printf \"%.0f\", $num * 86400 }" ;;
        esac
    else
        echo ""
    fi
}

valid_ip() {
    local ip="$1"
    [[ "$ip" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]] || return 1
    IFS='.' read -r o1 o2 o3 o4 <<< "$ip"
    for o in "$o1" "$o2" "$o3" "$o4"; do
        (( 10#$o >= 0 && 10#$o <= 255 )) || return 1
    done
}

ip_to_int() {
    IFS='.' read -r o1 o2 o3 o4 <<< "$1"
    echo $(( (10#$o1 << 24) + (10#$o2 << 16) + (10#$o3 << 8) + 10#$o4 ))
}

valid_mac() {
    [[ "$1" =~ ^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$ ]]
}

ip -o link show | awk -F': ' '{print "  " $2}'
read -r -p "Interface [ens33]: " IFACE
IFACE="${IFACE:-ens33}"
ip link show "$IFACE" >/dev/null 2>&1 || { echo "[ERR] invalid iface: $IFACE"; exit 1; }

read -r -p "Default lease (ex 900, 15m, 5m) [900]: " DEF_IN
DEF_LEASE="$(to_seconds "${DEF_IN:-900}")"
[[ "$DEF_LEASE" =~ ^[1-9][0-9]*$ ]] || { echo "[ERR] invalid default lease"; exit 1; }

read -r -p "Max lease (ex 95040, 1.1d, 1.5d) [95040]: " MAX_IN
MAX_LEASE="$(to_seconds "${MAX_IN:-95040}")"
[[ "$MAX_LEASE" =~ ^[1-9][0-9]*$ ]] || { echo "[ERR] invalid max lease"; exit 1; }
(( MAX_LEASE >= DEF_LEASE )) || { echo "[ERR] max lease ($MAX_LEASE) < default lease ($DEF_LEASE)"; exit 1; }

read -r -p "Range start [10.0.0.100]: " RANGE_START
RANGE_START="${RANGE_START:-10.0.0.100}"
valid_ip "$RANGE_START" || { echo "[ERR] invalid IP: $RANGE_START"; exit 1; }

read -r -p "Range end [10.0.0.200]: " RANGE_END
RANGE_END="${RANGE_END:-10.0.0.200}"
valid_ip "$RANGE_END" || { echo "[ERR] invalid IP: $RANGE_END"; exit 1; }

(( $(ip_to_int "$RANGE_START") <= $(ip_to_int "$RANGE_END") )) || { echo "[ERR] range start > range end"; exit 1; }
[[ "${RANGE_START%%.*}" = "10" && "${RANGE_END%%.*}" = "10" ]] || { echo "[ERR] range must be inside 10.0.0.0/8"; exit 1; }

read -r -p "Fixed MAC (Enter to skip): " FIXED_MAC
FIXED_IP=""
if [ -n "$FIXED_MAC" ]; then
    valid_mac "$FIXED_MAC" || { echo "[ERR] invalid MAC: $FIXED_MAC"; exit 1; }
    read -r -p "Fixed IP (ex 10.0.0.5): " FIXED_IP
    valid_ip "$FIXED_IP" || { echo "[ERR] invalid IP: $FIXED_IP"; exit 1; }
fi

read -r -p "Deny MAC (Enter to skip): " DENY_MAC
if [ -n "$DENY_MAC" ]; then
    valid_mac "$DENY_MAC" || { echo "[ERR] invalid MAC: $DENY_MAC"; exit 1; }
    if [ -n "$FIXED_MAC" ] && [ "${DENY_MAC,,}" = "${FIXED_MAC,,}" ]; then
        echo "[ERR] Deny MAC equals Fixed MAC: $DENY_MAC"
        exit 1
    fi
fi

echo ""
echo "--- [DC01] ---"
if ! dpkg -s isc-dhcp-server >/dev/null 2>&1; then
    echo "sudo apt update && sudo apt install -y isc-dhcp-server"
    sudo apt update
    sudo apt install -y isc-dhcp-server
else
    echo "[SKIP] isc-dhcp-server installed"
fi

echo "set INTERFACESv4=\"$IFACE\" in /etc/default/isc-dhcp-server"
if grep -q '^INTERFACESv4=' /etc/default/isc-dhcp-server 2>/dev/null; then
    sudo sed -i "s/^INTERFACESv4=.*/INTERFACESv4=\"${IFACE}\"/" /etc/default/isc-dhcp-server
else
    echo "INTERFACESv4=\"${IFACE}\"" | sudo tee -a /etc/default/isc-dhcp-server >/dev/null
fi

HOST_BLOCKS=""
if [ -n "$FIXED_MAC" ]; then
    HOST_BLOCKS+="
host may-co-dinh {
    hardware ethernet ${FIXED_MAC};
    fixed-address ${FIXED_IP};
}
"
fi
if [ -n "$DENY_MAC" ]; then
    HOST_BLOCKS+="
host may-bi-chan {
    hardware ethernet ${DENY_MAC};
    deny booting;
}
"
fi

echo "write /etc/dhcp/dhcpd.conf"
sudo tee /etc/dhcp/dhcpd.conf >/dev/null <<EOF
default-lease-time ${DEF_LEASE};
max-lease-time ${MAX_LEASE};
authoritative;

subnet ${SUBNET} netmask ${NETMASK} {
    option routers ${GATEWAY};
    option subnet-mask ${NETMASK};
    option domain-name "${DOMAIN}";
    option domain-name-servers ${DNS};
    range ${RANGE_START} ${RANGE_END};
}
${HOST_BLOCKS}
EOF

echo "sudo dhcpd -t -cf /etc/dhcp/dhcpd.conf"
sudo dhcpd -t -cf /etc/dhcp/dhcpd.conf
echo "sudo systemctl restart isc-dhcp-server"
sudo systemctl restart isc-dhcp-server

echo ""
echo "--- [CHECK - DC01] ---"
echo "grep '^INTERFACESv4=' /etc/default/isc-dhcp-server"
grep '^INTERFACESv4=' /etc/default/isc-dhcp-server
echo "cat /etc/dhcp/dhcpd.conf"
cat /etc/dhcp/dhcpd.conf
echo "systemctl is-active isc-dhcp-server"
systemctl is-active isc-dhcp-server

echo ""
echo "--- [CHECK - CLIENT2] ---"
echo "sudo dhclient -r && sudo dhclient && ip -4 a"
