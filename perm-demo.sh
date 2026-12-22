#!/usr/bin/env bash
set -euo pipefail

echo "[DRY] perm (DC01)"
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
    [[ "$SHARE_NAME" =~ ^[A-Za-z0-9._-]+$ ]] || { echo "[ERR] invalid share name: $SHARE_NAME"; exit 1; }
    read -r -p "Read only? [y/N]: " RO_IN
    [[ "${RO_IN:-N}" =~ ^[Yy]$ ]] && READ_ONLY="yes" || READ_ONLY="no"
    read -r -p "Guest ok? [Y/n]: " GO_IN
    [[ "${GO_IN:-Y}" =~ ^[Yy]$ ]] && GUEST_OK="yes" || GUEST_OK="no"
fi

echo ""
echo "--- [DC01] ---"
if [ "$MODE" = "1" ]; then
    echo "sudo addgroup gv"
    echo "sudo addgroup sv"
    echo "sudo adduser --disabled-password --gecos \"\" --ingroup gv gv1"
    echo "echo \"gv1:Giangvien1\" | sudo chpasswd"
    echo "sudo adduser --disabled-password --gecos \"\" --ingroup gv gv2"
    echo "echo \"gv2:Giangvien2\" | sudo chpasswd"
    echo "sudo adduser --disabled-password --gecos \"\" --ingroup sv sv1"
    echo "echo \"sv1:Sinhvien1\" | sudo chpasswd"
    echo "sudo adduser --disabled-password --gecos \"\" --ingroup sv sv2"
    echo "echo \"sv2:Sinhvien2\" | sudo chpasswd"
fi
echo "sudo mkdir -p /srv/share/${GV_DIR} /srv/share/${SV_DIR}"
echo "create /srv/share/${GV_DIR}/gv.txt /srv/share/${SV_DIR}/sv.txt"
if [ "$MODE" = "1" ]; then
    echo "sudo chown -R gv1:gv /srv/share/${GV_DIR}"
    echo "sudo chmod 770 /srv/share/${GV_DIR}"
    echo "sudo chown -R sv1:sv /srv/share/${SV_DIR}"
    echo "sudo chmod 770 /srv/share/${SV_DIR}"
else
    echo "sudo chmod $M_SHARE /srv/share"
    echo "sudo chmod $M_GV /srv/share/${GV_DIR}"
    echo "sudo chmod $M_GVTXT /srv/share/${GV_DIR}/gv.txt"
    if [[ "$SV_REC" =~ ^[Yy]$ ]]; then
        echo "sudo chmod -R $M_SV /srv/share/${SV_DIR}"
    else
        [ -n "$M_SVTXT" ] && echo "sudo chmod $M_SVTXT /srv/share/${SV_DIR}/sv.txt"
        echo "sudo chmod $M_SV /srv/share/${SV_DIR}"
    fi
fi

if [[ "$DO_SAMBA" =~ ^[Yy]$ ]]; then
    echo "append [${SHARE_NAME}] -> /etc/samba/smb.conf"
    cat <<EOF
[${SHARE_NAME}]
   comment = Thu muc chia se chung cho GV va SV
   path = /srv/share
   read only = ${READ_ONLY}
   browsable = yes
   guest ok = ${GUEST_OK}
   create mask = 0775
   directory mask = 0775
EOF
    echo "sudo systemctl restart samba-ad-dc"
fi

echo ""
echo "--- [CHECK - DC01] ---"
if [ "$MODE" = "1" ]; then
    echo "grep -E '^(gv|sv):' /etc/group"
    echo "grep -E '^(gv1|gv2|sv1|sv2):' /etc/passwd"
fi
echo "sudo ls -ld /srv/share /srv/share/${GV_DIR} /srv/share/${SV_DIR}"
echo "sudo ls -l /srv/share/${GV_DIR}/gv.txt /srv/share/${SV_DIR}/sv.txt"
if [[ "$DO_SAMBA" =~ ^[Yy]$ ]]; then
    echo "systemctl is-active samba-ad-dc"
    echo "sudo grep -A 7 '^\\[${SHARE_NAME}\\]' /etc/samba/smb.conf"

    echo ""
    echo "--- [CLIENT2] ---"
    echo "sudo mkdir -p /mnt/${SHARE_NAME}"
    echo "sudo mount //10.0.0.2/${SHARE_NAME} /mnt/${SHARE_NAME} -o user=administrator,pass=Dhcnhn1"

    echo ""
    echo "--- [CHECK - CLIENT2] ---"
    echo "ls -la /mnt/${SHARE_NAME}"
    echo "df -h | grep ${SHARE_NAME}"
fi
