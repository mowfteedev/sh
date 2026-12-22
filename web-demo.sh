#!/usr/bin/env bash
set -euo pipefail

SERVER_IP="10.0.0.2"

echo "[DRY] web (DC01)"
read -r -p "Number of sites [2]: " COUNT
COUNT="${COUNT:-2}"
[[ "$COUNT" =~ ^[1-9][0-9]*$ ]] || { echo "[ERR] invalid count: $COUNT"; exit 1; }

SITES=()
for (( i=1; i<=COUNT; i++ )); do
    read -r -p "Site $i domain (ex googlehaui.com): " s
    s="${s//[$'\r\t ']/}"
    s="${s#www.}"
    [[ "$s" =~ ^[A-Za-z0-9.-]+$ ]] || { echo "[ERR] invalid domain: $s"; exit 1; }
    SITES+=("$s")
done

read -r -p "Subdirs (ex en vn, Enter to skip): " SUBDIRS_IN
read -r -a SUBDIRS <<< "${SUBDIRS_IN:-}"
for d in "${SUBDIRS[@]+"${SUBDIRS[@]}"}"; do
    [[ "$d" =~ ^[A-Za-z0-9._-]+$ ]] || { echo "[ERR] invalid subdir: $d"; exit 1; }
done

echo ""
echo "--- [DC01] ---"
echo "sudo apt install -y apache2 (if missing)"
for s in "${SITES[@]}"; do
    docroot="/var/www/${s}"
    echo "sudo mkdir -p ${docroot}"
    echo "write ${docroot}/index.html"
    for d in "${SUBDIRS[@]+"${SUBDIRS[@]}"}"; do
        echo "sudo mkdir -p ${docroot}/${d}"
        echo "write ${docroot}/${d}/index.html"
    done
    echo "sudo chown -R www-data:www-data ${docroot}"
    echo "sudo chmod -R 755 ${docroot}"
    echo "write /etc/apache2/sites-available/${s}.conf"
    echo "sudo a2ensite ${s}.conf"
done
echo "sudo apache2ctl configtest"
echo "sudo systemctl reload-or-restart apache2"

echo ""
echo "--- [CHECK - DC01] ---"
echo "systemctl is-active apache2"
for s in "${SITES[@]}"; do
    echo "curl -s -H \"Host: ${s}\" http://${SERVER_IP}"
    for d in "${SUBDIRS[@]+"${SUBDIRS[@]}"}"; do
        echo "curl -s -H \"Host: ${s}\" http://${SERVER_IP}/${d}/"
    done
done

echo ""
echo "--- [CHECK - CLIENT2] ---"
for s in "${SITES[@]}"; do
    echo "curl -s http://www.${s}"
    for d in "${SUBDIRS[@]+"${SUBDIRS[@]}"}"; do
        echo "curl -s http://www.${s}/${d}/"
    done
done
