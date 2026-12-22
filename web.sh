#!/usr/bin/env bash
set -euo pipefail

SERVER_IP="10.0.0.2"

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
if ! dpkg -s apache2 >/dev/null 2>&1; then
    echo "sudo apt update && sudo apt install -y apache2"
    sudo apt update
    sudo apt install -y apache2
else
    echo "[SKIP] apache2 installed"
fi

for s in "${SITES[@]}"; do
    docroot="/var/www/${s}"
    echo "sudo mkdir -p $docroot"
    sudo mkdir -p "$docroot"
    echo "<h1>Trang chu ${s}</h1>" | sudo tee "${docroot}/index.html" >/dev/null

    for d in "${SUBDIRS[@]+"${SUBDIRS[@]}"}"; do
        echo "sudo mkdir -p ${docroot}/${d}"
        sudo mkdir -p "${docroot}/${d}"
        echo "<h1>${s} - ${d}</h1>" | sudo tee "${docroot}/${d}/index.html" >/dev/null
    done

    echo "sudo chown -R www-data:www-data $docroot"
    sudo chown -R www-data:www-data "$docroot"
    echo "sudo chmod -R 755 $docroot"
    sudo chmod -R 755 "$docroot"

    vhost="/etc/apache2/sites-available/${s}.conf"
    echo "write $vhost"
    sudo tee "$vhost" >/dev/null <<EOF
<VirtualHost *:80>
    ServerName ${s}
    ServerAlias www.${s}
    DocumentRoot ${docroot}
    ErrorLog \${APACHE_LOG_DIR}/${s}_error.log
    CustomLog \${APACHE_LOG_DIR}/${s}_access.log combined
</VirtualHost>
EOF
    echo "sudo a2ensite ${s}.conf"
    sudo a2ensite "${s}.conf"
done

echo "sudo apache2ctl configtest"
sudo apache2ctl configtest
echo "sudo systemctl reload-or-restart apache2"
sudo systemctl reload-or-restart apache2

echo ""
echo "--- [CHECK - DC01] ---"
echo "systemctl is-active apache2"
systemctl is-active apache2
if command -v curl >/dev/null 2>&1; then
    for s in "${SITES[@]}"; do
        echo "curl -s -H \"Host: ${s}\" http://${SERVER_IP}"
        curl -s -H "Host: ${s}" "http://${SERVER_IP}" || true
        echo ""
        for d in "${SUBDIRS[@]+"${SUBDIRS[@]}"}"; do
            echo "curl -s -H \"Host: ${s}\" http://${SERVER_IP}/${d}/"
            curl -s -H "Host: ${s}" "http://${SERVER_IP}/${d}/" || true
            echo ""
        done
    done
else
    echo "[SKIP] curl not installed"
fi

echo ""
echo "--- [CHECK - CLIENT2] ---"
for s in "${SITES[@]}"; do
    echo "curl -s http://www.${s}"
    for d in "${SUBDIRS[@]+"${SUBDIRS[@]}"}"; do
        echo "curl -s http://www.${s}/${d}/"
    done
done
