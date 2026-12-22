#!/usr/bin/env bash
set -euo pipefail

USERS=(
    "gv1:Giangvien1"
    "gv2:Giangvien2"
    "sv1:Sinhvien1"
    "sv2:Sinhvien2"
)

missing=0
command -v samba-tool >/dev/null 2>&1 || { echo "[ERR] missing: samba-tool"; missing=1; }
systemctl is-active --quiet samba-ad-dc 2>/dev/null || { echo "[ERR] inactive: samba-ad-dc"; missing=1; }
[ "$missing" -eq 0 ] || exit 1

echo ""
echo "--- [DC01] ---"
existing_users="$(sudo samba-tool user list | tr -d '\r')"
for entry in "${USERS[@]}"; do
    user="${entry%%:*}"
    pass="${entry#*:}"
    if echo "$existing_users" | grep -qxF "$user"; then
        echo "[SKIP] user $user"
    else
        echo "sudo samba-tool user create $user ***"
        sudo samba-tool user create "$user" "$pass"
    fi
done

existing_groups="$(sudo samba-tool group list | tr -d '\r')"
for grp in gv sv; do
    if echo "$existing_groups" | grep -qxF "$grp"; then
        echo "[SKIP] group $grp"
    else
        echo "sudo samba-tool group add $grp"
        sudo samba-tool group add "$grp"
    fi
done

gv_members="$(sudo samba-tool group listmembers gv 2>/dev/null | tr -d '\r' || true)"
for u in gv1 gv2; do
    if echo "$gv_members" | grep -qxF "$u"; then
        echo "[SKIP] gv <- $u"
    else
        echo "sudo samba-tool group addmembers gv $u"
        sudo samba-tool group addmembers gv "$u"
    fi
done

sv_members="$(sudo samba-tool group listmembers sv 2>/dev/null | tr -d '\r' || true)"
for u in sv1 sv2; do
    if echo "$sv_members" | grep -qxF "$u"; then
        echo "[SKIP] sv <- $u"
    else
        echo "sudo samba-tool group addmembers sv $u"
        sudo samba-tool group addmembers sv "$u"
    fi
done

echo ""
echo "--- [CHECK - DC01] ---"
echo "sudo samba-tool group listmembers gv"
sudo samba-tool group listmembers gv
echo "sudo samba-tool group listmembers sv"
sudo samba-tool group listmembers sv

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
