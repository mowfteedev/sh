#!/usr/bin/env bash
set -euo pipefail

DC_SERVER="dc01.dhcnhn.com"
ADMIN_USER="administrator"

valid_ip() {
    local ip="$1"
    [[ "$ip" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]] || return 1
    IFS='.' read -r o1 o2 o3 o4 <<< "$ip"
    for o in "$o1" "$o2" "$o3" "$o4"; do
        (( 10#$o >= 0 && 10#$o <= 255 )) || return 1
    done
}

zone_exists() {
    local list="$1"
    local target="${2,,}"
    echo "$list" | tr -d '\r' | awk -F':' '
        /^[[:space:]]*pszZoneName[[:space:]]*:/ {
            v = $2
            gsub(/^[[:space:]]+|[[:space:]]+$/, "", v)
            if (tolower(v) == tgt) found = 1
        }
        END { exit(found ? 0 : 1) }
    ' tgt="$target"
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
    z="${z//[$'\r\t ']/}"
    [[ "$z" =~ ^[A-Za-z0-9.-]+$ ]] || { echo "[ERR] invalid zone: $z"; exit 1; }
    read -r -p "  Record name [www]: " r
    r="${r:-www}"
    r="${r//[$'\r\t ']/}"
    read -r -p "  IP [10.0.0.2]: " ip
    ip="${ip:-10.0.0.2}"
    ip="${ip//[$'\r\t ']/}"
    valid_ip "$ip" || { echo "[ERR] invalid IP: $ip"; exit 1; }
    ZONES+=("$z")
    RECORDS+=("$r")
    IPS+=("$ip")
done

echo ""
echo "--- [DC01] ---"
EXISTING_ZONES="$(sudo samba-tool dns zonelist "$DC_SERVER" -U "$ADMIN_USER" | tr -d '\r')"

for (( i=0; i<COUNT; i++ )); do
    z="${ZONES[$i]}"
    r="${RECORDS[$i]}"
    ip="${IPS[$i]}"

    if zone_exists "$EXISTING_ZONES" "$z"; then
        echo "[SKIP] zone $z"
    else
        echo "sudo samba-tool dns zonecreate $DC_SERVER $z -U $ADMIN_USER"
        sudo samba-tool dns zonecreate "$DC_SERVER" "$z" -U "$ADMIN_USER" || echo "[WARN] zone $z may already exist"
        EXISTING_ZONES+=$'\n'"pszZoneName : ${z}"
    fi

    echo "sudo samba-tool dns add $DC_SERVER $z $r A $ip -U $ADMIN_USER"
    sudo samba-tool dns add "$DC_SERVER" "$z" "$r" A "$ip" -U "$ADMIN_USER" || echo "[WARN] record $r A $ip may already exist"

    if [ "${r,,}" = "www" ]; then
        echo "sudo samba-tool dns add $DC_SERVER $z @ A $ip -U $ADMIN_USER"
        sudo samba-tool dns add "$DC_SERVER" "$z" @ A "$ip" -U "$ADMIN_USER" || echo "[WARN] record @ A $ip may already exist"
    fi
done

REV_ZONES=()
for (( i=0; i<COUNT; i++ )); do
    z="${ZONES[$i]}"
    r="${RECORDS[$i]}"
    ip="${IPS[$i]}"
    IFS='.' read -r o1 o2 o3 o4 <<< "$ip"
    rev_zone="$((10#$o1)).in-addr.arpa"
    ptr_name="$((10#$o4)).$((10#$o3)).$((10#$o2))"
    fqdn="${r}.${z}"
    [ "$r" = "@" ] && fqdn="$z"

    if zone_exists "$EXISTING_ZONES" "$rev_zone"; then
        echo "[SKIP] reverse zone $rev_zone"
    else
        echo "sudo samba-tool dns zonecreate $DC_SERVER $rev_zone -U $ADMIN_USER"
        sudo samba-tool dns zonecreate "$DC_SERVER" "$rev_zone" -U "$ADMIN_USER" || echo "[WARN] zone $rev_zone may already exist"
        EXISTING_ZONES+=$'\n'"pszZoneName : ${rev_zone}"
    fi

    if [[ " ${REV_ZONES[*]+"${REV_ZONES[*]}"} " != *" $rev_zone "* ]]; then
        REV_ZONES+=("$rev_zone")
    fi

    echo "sudo samba-tool dns add $DC_SERVER $rev_zone $ptr_name PTR $fqdn -U $ADMIN_USER"
    sudo samba-tool dns add "$DC_SERVER" "$rev_zone" "$ptr_name" PTR "$fqdn" -U "$ADMIN_USER" || echo "[WARN] PTR $ptr_name -> $fqdn may already exist"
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
for rz in "${REV_ZONES[@]}"; do
    echo "sudo samba-tool dns query $DC_SERVER $rz @ ALL -U $ADMIN_USER"
    sudo samba-tool dns query "$DC_SERVER" "$rz" @ ALL -U "$ADMIN_USER"
done

for (( i=0; i<COUNT; i++ )); do
    fqdn="${RECORDS[$i]}.${ZONES[$i]}"
    [ "${RECORDS[$i]}" = "@" ] && fqdn="${ZONES[$i]}"
    if command -v nslookup >/dev/null 2>&1; then
        echo "nslookup $fqdn"
        nslookup "$fqdn" || true
    else
        echo "[SKIP] nslookup not installed"
    fi
    if command -v dig >/dev/null 2>&1; then
        echo "dig +short $fqdn"
        dig +short "$fqdn" || true
    else
        echo "[SKIP] dig not installed"
    fi
done

echo ""
echo "--- [CHECK - CLIENT2] ---"
for (( i=0; i<COUNT; i++ )); do
    fqdn="${RECORDS[$i]}.${ZONES[$i]}"
    [ "${RECORDS[$i]}" = "@" ] && fqdn="${ZONES[$i]}"
    echo "nslookup $fqdn"
done
