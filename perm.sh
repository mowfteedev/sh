#!/usr/bin/env bash
set -euo pipefail

read -r -p "Mode (1=chown, 2=chmod) [1]: " MODE
MODE="${MODE:-1}"
[[ "$MODE" == "1" || "$MODE" == "2" ]] || { echo "[ERR] invalid mode: $MODE"; exit 1; }

read -r -p "Dir case (1=GV/SV, 2=gv/sv) [1]: " CASE_OPT
CASE_OPT="${CASE_OPT:-1}"
if [ "$CASE_OPT" = "1" ]; then
    GV_DIR="GV"
    SV_DIR="SV"
elif [ "$CASE_OPT" = "2" ]; then
    GV_DIR="gv"
    SV_DIR="sv"
else
    echo "[ERR] invalid case option: $CASE_OPT"
    exit 1
fi

valid_octal() {
    [[ "$1" =~ ^[0-7]{3}$ ]]
}

if [ "$MODE" = "2" ]; then
    read -r -p "chmod /srv/share [765]: " M_SHARE
    M_SHARE="${M_SHARE:-765}"
    valid_octal "$M_SHARE" || { echo "[ERR] invalid octal: $M_SHARE"; exit 1; }

    read -r -p "chmod /srv/share/${GV_DIR} [750]: " M_GV
    M_GV="${M_GV:-750}"
    valid_octal "$M_GV" || { echo "[ERR] invalid octal: $M_GV"; exit 1; }

    read -r -p "chmod /srv/share/${GV_DIR}/gv.txt [755]: " M_GVTXT
    M_GVTXT="${M_GVTXT:-755}"
    valid_octal "$M_GVTXT" || { echo "[ERR] invalid octal: $M_GVTXT"; exit 1; }

    read -r -p "chmod /srv/share/${SV_DIR} [671]: " M_SV
    M_SV="${M_SV:-671}"
    valid_octal "$M_SV" || { echo "[ERR] invalid octal: $M_SV"; exit 1; }

    read -r -p "Recursive -R for /srv/share/${SV_DIR}? [Y/n]: " SV_REC
    SV_REC="${SV_REC:-Y}"
    M_SVTXT=""
    if [[ ! "$SV_REC" =~ ^[Yy]$ ]]; then
        read -r -p "chmod /srv/share/${SV_DIR}/sv.txt (Enter=default): " M_SVTXT
        if [ -n "$M_SVTXT" ]; then
            valid_octal "$M_SVTXT" || { echo "[ERR] invalid octal: $M_SVTXT"; exit 1; }
        fi
    fi
fi

read -r -p "Share /srv/share via Samba? [y/N]: " DO_SAMBA
DO_SAMBA="${DO_SAMBA:-N}"
SHARE_NAME="share"
READ_ONLY="no"
GUEST_OK="yes"
if [[ "$DO_SAMBA" =~ ^[Yy]$ ]]; then
    read -r -p "Share name [share]: " SHARE_NAME
    SHARE_NAME="${SHARE_NAME:-share}"
    read -r -p "Read only? [y/N]: " RO_IN
    [[ "${RO_IN:-N}" =~ ^[Yy]$ ]] && READ_ONLY="yes" || READ_ONLY="no"
    read -r -p "Guest ok? [Y/n]: " GO_IN
    [[ "${GO_IN:-Y}" =~ ^[Yy]$ ]] && GUEST_OK="yes" || GUEST_OK="no"
fi

echo ""
echo "--- [DC01] ---"
if [ "$MODE" = "1" ]; then
    for grp in gv sv; do
        if getent group "$grp" >/dev/null 2>&1; then
            echo "[SKIP] group $grp"
        else
            echo "sudo addgroup $grp"
            sudo addgroup "$grp"
        fi
    done

    LOCAL_USERS=(
        "gv1:gv:Giangvien1"
        "gv2:gv:Giangvien2"
        "sv1:sv:Sinhvien1"
        "sv2:sv:Sinhvien2"
    )
    for entry in "${LOCAL_USERS[@]}"; do
        IFS=':' read -r u g p <<< "$entry"
        if id "$u" >/dev/null 2>&1; then
            echo "[SKIP] user $u"
        else
            echo "sudo adduser --disabled-password --gecos \"\" --ingroup $g $u"
            sudo adduser --disabled-password --gecos "" --ingroup "$g" "$u"
            echo "echo \"$u:***\" | sudo chpasswd"
            echo "${u}:${p}" | sudo chpasswd
        fi
    done
fi

echo "sudo mkdir -p /srv/share/${GV_DIR} /srv/share/${SV_DIR}"
sudo mkdir -p "/srv/share/${GV_DIR}" "/srv/share/${SV_DIR}"
echo "create /srv/share/${GV_DIR}/gv.txt /srv/share/${SV_DIR}/sv.txt"
echo "Tai lieu GV" | sudo tee "/srv/share/${GV_DIR}/gv.txt" >/dev/null
echo "Tai lieu SV" | sudo tee "/srv/share/${SV_DIR}/sv.txt" >/dev/null

if [ "$MODE" = "1" ]; then
    echo "sudo chown -R gv1:gv /srv/share/${GV_DIR}"
    sudo chown -R gv1:gv "/srv/share/${GV_DIR}"
    echo "sudo chmod 770 /srv/share/${GV_DIR}"
    sudo chmod 770 "/srv/share/${GV_DIR}"

    echo "sudo chown -R sv1:sv /srv/share/${SV_DIR}"
    sudo chown -R sv1:sv "/srv/share/${SV_DIR}"
    echo "sudo chmod 770 /srv/share/${SV_DIR}"
    sudo chmod 770 "/srv/share/${SV_DIR}"
else
    echo "sudo chmod $M_SHARE /srv/share"
    sudo chmod "$M_SHARE" /srv/share
    echo "sudo chmod $M_GV /srv/share/${GV_DIR}"
    sudo chmod "$M_GV" "/srv/share/${GV_DIR}"
    echo "sudo chmod $M_GVTXT /srv/share/${GV_DIR}/gv.txt"
    sudo chmod "$M_GVTXT" "/srv/share/${GV_DIR}/gv.txt"
    if [[ "$SV_REC" =~ ^[Yy]$ ]]; then
        echo "sudo chmod -R $M_SV /srv/share/${SV_DIR}"
        sudo chmod -R "$M_SV" "/srv/share/${SV_DIR}"
    else
        echo "sudo chmod $M_SV /srv/share/${SV_DIR}"
        sudo chmod "$M_SV" "/srv/share/${SV_DIR}"
        if [ -n "$M_SVTXT" ]; then
            echo "sudo chmod $M_SVTXT /srv/share/${SV_DIR}/sv.txt"
            sudo chmod "$M_SVTXT" "/srv/share/${SV_DIR}/sv.txt"
        fi
    fi
fi

if [[ "$DO_SAMBA" =~ ^[Yy]$ ]]; then
    SMB_CONF="/etc/samba/smb.conf"
    if grep -Eq "^\[${SHARE_NAME}\]$" "$SMB_CONF" 2>/dev/null; then
        echo "[SKIP] [${SHARE_NAME}] exists in $SMB_CONF"
    else
        echo "append [${SHARE_NAME}] -> $SMB_CONF"
        sudo tee -a "$SMB_CONF" >/dev/null <<EOF

[${SHARE_NAME}]
   comment = Thu muc chia se chung cho GV va SV
   path = /srv/share
   read only = ${READ_ONLY}
   browsable = yes
   guest ok = ${GUEST_OK}
   create mask = 0775
   directory mask = 0775
EOF
    fi
    echo "sudo systemctl restart samba-ad-dc"
    sudo systemctl restart samba-ad-dc
fi

echo ""
echo "--- [CHECK - DC01] ---"
if [ "$MODE" = "1" ]; then
    echo "getent group gv sv"
    getent group gv sv
fi
echo "ls -ld /srv/share /srv/share/${GV_DIR} /srv/share/${SV_DIR}"
ls -ld /srv/share "/srv/share/${GV_DIR}" "/srv/share/${SV_DIR}"
echo "ls -l /srv/share/${GV_DIR}/gv.txt /srv/share/${SV_DIR}/sv.txt"
ls -l "/srv/share/${GV_DIR}/gv.txt" "/srv/share/${SV_DIR}/sv.txt"
if [[ "$DO_SAMBA" =~ ^[Yy]$ ]]; then
    echo "systemctl is-active samba-ad-dc"
    systemctl is-active samba-ad-dc
    echo "grep -A 7 '^\\[${SHARE_NAME}\\]' /etc/samba/smb.conf"
    grep -A 7 "^\[${SHARE_NAME}\]" /etc/samba/smb.conf || true

    echo ""
    echo "--- [CLIENT2] ---"
    echo "sudo mkdir -p /mnt/${SHARE_NAME}"
    echo "sudo mount //10.0.0.2/${SHARE_NAME} /mnt/${SHARE_NAME} -o user=administrator,pass=Dhcnhn1"

    echo ""
    echo "--- [CHECK - CLIENT2] ---"
    echo "ls -la /mnt/${SHARE_NAME}"
    echo "df -h | grep ${SHARE_NAME}"
fi
