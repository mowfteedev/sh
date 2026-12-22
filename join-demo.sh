#!/usr/bin/env bash
set -euo pipefail

USERS=(
    "gv1:Giangvien1"
    "gv2:Giangvien2"
    "sv1:Sinhvien1"
    "sv2:Sinhvien2"
)

echo "[DRY] join (DC01)"

echo ""
echo "--- [DC01] ---"
echo "command -v samba-tool && systemctl is-active samba-ad-dc"
for entry in "${USERS[@]}"; do
    user="${entry%%:*}"
    pass="${entry#*:}"
    echo "sudo samba-tool user create $user $pass"
done
for grp in gv sv; do
    echo "sudo samba-tool group add $grp"
done
for u in gv1 gv2; do
    echo "sudo samba-tool group addmembers gv $u"
done
for u in sv1 sv2; do
    echo "sudo samba-tool group addmembers sv $u"
done

echo ""
echo "--- [CHECK - DC01] ---"
echo "sudo samba-tool group listmembers gv"
echo "sudo samba-tool group listmembers sv"

echo ""
echo "--- [CLIENT2] ---"
echo "sudo apt install -y sssd sssd-tools realmd adcli"
echo "echo \"session optional pam_mkhomedir.so skel=/etc/skel umask=0077\" | sudo tee -a /etc/pam.d/common-session"
echo "echo \"* ; * ; * ; Al0000-2400 ; domain users\" | sudo tee -a /etc/security/group.conf"
echo "sudo realm -v join dhcnhn.com -U administrator"

echo ""
echo "--- [CHECK - CLIENT2] ---"
echo "realm list"
echo "id gv1@dhcnhn.com"
