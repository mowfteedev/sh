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

if [ "$MODE" = "2" ]; then
    read -r -p "chmod /srv/share [765]: " M_SHARE
    M_SHARE="${M_SHARE:-765}"
    read -r -p "chmod /srv/share/${GV_DIR} [750]: " M_GV
    M_GV="${M_GV:-750}"
    read -r -p "chmod /srv/share/${GV_DIR}/gv.txt [755]: " M_GVTXT
    M_GVTXT="${M_GVTXT:-755}"
    read -r -p "chmod /srv/share/${SV_DIR} [671]: " M_SV
    M_SV="${M_SV:-671}"
    read -r -p "Recursive -R for /srv/share/${SV_DIR}? [Y/n]: " SV_REC
    SV_REC="${SV_REC:-Y}"
    M_SVTXT=""
    if [[ ! "$SV_REC" =~ ^[Yy]$ ]]; then
        read -r -p "chmod /srv/share/${SV_DIR}/sv.txt (Enter=default): " M_SVTXT
    fi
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
        echo "sudo chmod $M_SV /srv/share/${SV_DIR}"
        [ -n "$M_SVTXT" ] && echo "sudo chmod $M_SVTXT /srv/share/${SV_DIR}/sv.txt"
    fi
fi

echo ""
echo "--- [CHECK - DC01] ---"
if [ "$MODE" = "1" ]; then
    echo "getent group gv sv"
fi
echo "ls -ld /srv/share /srv/share/${GV_DIR} /srv/share/${SV_DIR}"
echo "ls -l /srv/share/${GV_DIR}/gv.txt /srv/share/${SV_DIR}/sv.txt"
