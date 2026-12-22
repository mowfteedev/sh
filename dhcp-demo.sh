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

echo "[DRY] dhcp (DC01)"
echo "  lo"
echo "  ens33"

read -r -p "Interface [ens33]: " IFACE
IFACE="${IFACE:-ens33}"

read -r -p "Default lease (ex 900, 15m, 5m) [900]: " DEF_IN
DEF_LEASE="$(to_seconds "${DEF_IN:-900}")"
[[ "$DEF_LEASE" =~ ^[1-9][0-9]*$ ]] || { echo "[ERR] invalid default lease"; exit 1; }

read -r -p "Max lease (ex 95040, 1.1d, 1.5d) [95040]: " MAX_IN
MAX_LEASE="$(to_seconds "${MAX_IN:-95040}")"
[[ "$MAX_LEASE" =~ ^[1-9][0-9]*$ ]] || { echo "[ERR] invalid max lease"; exit 1; }
(( MAX_LEASE >= DEF_LEASE )) || { echo "[ERR] max lease ($MAX_LEASE) < default lease ($DEF_LEASE)"; exit 1; }

read -r -p "Range start [10.0.0.100]: " RANGE_START
RANGE_START="${RANGE_START:-10.0.0.100}"

read -r -p "Range end [10.0.0.200]: " RANGE_END
RANGE_END="${RANGE_END:-10.0.0.200}"

read -r -p "Fixed MAC (Enter to skip): " FIXED_MAC
FIXED_IP=""
if [ -n "$FIXED_MAC" ]; then
    read -r -p "Fixed IP (ex 10.0.0.5): " FIXED_IP
fi

read -r -p "Deny MAC (Enter to skip): " DENY_MAC

echo ""
echo "--- [DC01] ---"
echo "sudo apt install -y isc-dhcp-server (if missing)"
echo "INTERFACESv4=\"${IFACE}\" -> /etc/default/isc-dhcp-server"
echo "write /etc/dhcp/dhcpd.conf"
cat <<EOF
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
EOF
[ -n "$FIXED_MAC" ] && cat <<EOF
host may-co-dinh {
    hardware ethernet ${FIXED_MAC};
    fixed-address ${FIXED_IP};
}
EOF
[ -n "$DENY_MAC" ] && cat <<EOF
host may-bi-chan {
    hardware ethernet ${DENY_MAC};
    deny booting;
}
EOF
echo "sudo dhcpd -t -cf /etc/dhcp/dhcpd.conf"
echo "sudo systemctl restart isc-dhcp-server"

echo ""
echo "--- [CHECK - DC01] ---"
echo "grep '^INTERFACESv4=' /etc/default/isc-dhcp-server"
echo "cat /etc/dhcp/dhcpd.conf"
echo "systemctl is-active isc-dhcp-server"

echo ""
echo "--- [CHECK - CLIENT2] ---"
echo "sudo dhclient -r && sudo dhclient && ip -4 a"
