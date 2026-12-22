#!/usr/bin/env bash
set -euo pipefail

DC_SERVER="dc01.dhcnhn.com"
ADMIN_USER="administrator"
REV_ZONE="10.in-addr.arpa"

echo "[DRY] dns (DC01)"
read -r -p "Number of records [3]: " COUNT
COUNT="${COUNT:-3}"
[[ "$COUNT" =~ ^[1-9][0-9]*$ ]] || { echo "[ERR] invalid count: $COUNT"; exit 1; }

ZONES=()
RECORDS=()
IPS=()

for (( i=1; i<=COUNT; i++ )); do
    echo "Record $i/$COUNT:"
    read -r -p "  Zone (ex googlehaui.com): " z
    [ -n "$z" ] || { echo "[ERR] empty zone"; exit 1; }
    read -r -p "  Record name [www]: " r
    r="${r:-www}"
    read -r -p "  IP [10.0.0.2]: " ip
    ip="${ip:-10.0.0.2}"
    ZONES+=("$z")
    RECORDS+=("$r")
    IPS+=("$ip")
done

echo ""
echo "--- [DC01] ---"
for (( i=0; i<COUNT; i++ )); do
    z="${ZONES[$i]}"
    r="${RECORDS[$i]}"
    ip="${IPS[$i]}"
    echo "sudo samba-tool dns zonecreate $DC_SERVER $z -U $ADMIN_USER"
    echo "sudo samba-tool dns add $DC_SERVER $z $r A $ip -U $ADMIN_USER"
    if [ "$r" = "www" ]; then
        echo "sudo samba-tool dns add $DC_SERVER $z @ A $ip -U $ADMIN_USER"
    fi
done
echo "sudo samba-tool dns zonecreate $DC_SERVER $REV_ZONE -U $ADMIN_USER"
for (( i=0; i<COUNT; i++ )); do
    z="${ZONES[$i]}"
    r="${RECORDS[$i]}"
    ip="${IPS[$i]}"
    IFS='.' read -r o1 o2 o3 o4 <<< "$ip"
    ptr_name="${o4}.${o3}.${o2}"
    fqdn="${r}.${z}"
    [ "$r" = "@" ] && fqdn="$z"
    echo "sudo samba-tool dns add $DC_SERVER $REV_ZONE $ptr_name PTR $fqdn -U $ADMIN_USER"
done

echo ""
echo "--- [CHECK - DC01] ---"
for z in "${ZONES[@]}"; do
    echo "sudo samba-tool dns query $DC_SERVER $z @ ALL -U $ADMIN_USER"
done
echo "sudo samba-tool dns query $DC_SERVER $REV_ZONE @ ALL -U $ADMIN_USER"
for (( i=0; i<COUNT; i++ )); do
    fqdn="${RECORDS[$i]}.${ZONES[$i]}"
    [ "${RECORDS[$i]}" = "@" ] && fqdn="${ZONES[$i]}"
    echo "nslookup $fqdn"
    echo "dig +short $fqdn"
done

echo ""
echo "--- [CHECK - CLIENT2] ---"
for (( i=0; i<COUNT; i++ )); do
    fqdn="${RECORDS[$i]}.${ZONES[$i]}"
    [ "${RECORDS[$i]}" = "@" ] && fqdn="${ZONES[$i]}"
    echo "nslookup $fqdn"
done
