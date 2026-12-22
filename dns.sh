#!/usr/bin/env bash
set -euo pipefail

DC_SERVER="dc01.dhcnhn.com"
ADMIN_USER="administrator"
REV_ZONE="10.in-addr.arpa"

valid_ip() {
    local ip="$1"
    [[ "$ip" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]] || return 1
    IFS='.' read -r o1 o2 o3 o4 <<< "$ip"
    for o in "$o1" "$o2" "$o3" "$o4"; do
        (( o >= 0 && o <= 255 )) || return 1
    done
}

missing=0
command -v samba-tool >/dev/null 2>&1 || { echo "[ERR] missing: samba-tool"; missing=1; }
systemctl is-active --quiet samba-ad-dc 2>/dev/null || { echo "[ERR] inactive: samba-ad-dc"; missing=1; }
[ "$missing" -eq 0 ] || exit 1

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
    valid_ip "$ip" || { echo "[ERR] invalid IP: $ip"; exit 1; }
    ZONES+=("$z")
    RECORDS+=("$r")
    IPS+=("$ip")
done

echo ""
echo "--- [DC01] ---"
EXISTING_ZONES="$(sudo samba-tool dns zonelist "$DC_SERVER" -U "$ADMIN_USER" 2>/dev/null || true)"

for (( i=0; i<COUNT; i++ )); do
    z="${ZONES[$i]}"
    r="${RECORDS[$i]}"
    ip="${IPS[$i]}"

    if echo "$EXISTING_ZONES" | grep -qi "pszZoneName[[:space:]]*:[[:space:]]*${z}$"; then
        echo "[SKIP] zone $z"
    else
        echo "sudo samba-tool dns zonecreate $DC_SERVER $z -U $ADMIN_USER"
        sudo samba-tool dns zonecreate "$DC_SERVER" "$z" -U "$ADMIN_USER"
        EXISTING_ZONES+=$'\n'"pszZoneName : ${z}"
    fi

    echo "sudo samba-tool dns add $DC_SERVER $z $r A $ip -U $ADMIN_USER"
    sudo samba-tool dns add "$DC_SERVER" "$z" "$r" A "$ip" -U "$ADMIN_USER" || echo "[WARN] record $r A $ip may already exist"

    if [ "$r" = "www" ]; then
        echo "sudo samba-tool dns add $DC_SERVER $z @ A $ip -U $ADMIN_USER"
        sudo samba-tool dns add "$DC_SERVER" "$z" @ A "$ip" -U "$ADMIN_USER" || echo "[WARN] record @ A $ip may already exist"
    fi
done

if echo "$EXISTING_ZONES" | grep -qi "pszZoneName[[:space:]]*:[[:space:]]*${REV_ZONE}$"; then
    echo "[SKIP] reverse zone $REV_ZONE"
else
    echo "sudo samba-tool dns zonecreate $DC_SERVER $REV_ZONE -U $ADMIN_USER"
    sudo samba-tool dns zonecreate "$DC_SERVER" "$REV_ZONE" -U "$ADMIN_USER"
fi

for (( i=0; i<COUNT; i++ )); do
    z="${ZONES[$i]}"
    r="${RECORDS[$i]}"
    ip="${IPS[$i]}"
    IFS='.' read -r o1 o2 o3 o4 <<< "$ip"
    ptr_name="${o4}.${o3}.${o2}"
    fqdn="${r}.${z}"
    [ "$r" = "@" ] && fqdn="$z"

    echo "sudo samba-tool dns add $DC_SERVER $REV_ZONE $ptr_name PTR $fqdn -U $ADMIN_USER"
    sudo samba-tool dns add "$DC_SERVER" "$REV_ZONE" "$ptr_name" PTR "$fqdn" -U "$ADMIN_USER" || echo "[WARN] PTR $ptr_name -> $fqdn may already exist"
done

echo ""
echo "--- [CHECK - DC01] ---"
QUERIED=""
for z in "${ZONES[@]}"; do
    if [[ " $QUERIED " != *" $z "* ]]; then
        echo "sudo samba-tool dns query $DC_SERVER $z @ ALL -U $ADMIN_USER"
        sudo samba-tool dns query "$DC_SERVER" "$z" @ ALL -U "$ADMIN_USER"
        QUERIED+=" $z"
    fi
done
echo "sudo samba-tool dns query $DC_SERVER $REV_ZONE @ ALL -U $ADMIN_USER"
sudo samba-tool dns query "$DC_SERVER" "$REV_ZONE" @ ALL -U "$ADMIN_USER"

for (( i=0; i<COUNT; i++ )); do
    fqdn="${RECORDS[$i]}.${ZONES[$i]}"
    [ "${RECORDS[$i]}" = "@" ] && fqdn="${ZONES[$i]}"
    echo "nslookup $fqdn"
    nslookup "$fqdn" || true
    echo "dig +short $fqdn"
    dig +short "$fqdn" || true
done

echo ""
echo "--- [CHECK - CLIENT2] ---"
for (( i=0; i<COUNT; i++ )); do
    fqdn="${RECORDS[$i]}.${ZONES[$i]}"
    [ "${RECORDS[$i]}" = "@" ] && fqdn="${ZONES[$i]}"
    echo "nslookup $fqdn"
done
