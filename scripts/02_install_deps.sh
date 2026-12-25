#!/usr/bin/env bash
# 02_install_deps.sh - Instalasi dependensi sistem (idempoten, multi-distro).
set -euo pipefail
IFS=$'\n\t'

error_handler() {
    echo "[CRITICAL ERROR] Perintah '$2' gagal di baris $1!" >&2
    exit 1
}
trap 'error_handler $LINENO "$BASH_COMMAND"' ERR

if [[ ${EUID} -ne 0 ]]; then
    echo "[ERROR] Jalankan sebagai root (sudo)." >&2
    exit 1
fi

if [[ -f /etc/os-release ]]; then
    # shellcheck source=/dev/null
    . /etc/os-release
else
    echo "[ERROR] OS tidak dikenali!" >&2
    exit 1
fi

echo "================================"
echo "Installing System Dependencies (${ID})"
echo "================================"

case "${ID}" in
    ubuntu|debian)
        export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a
        apt-get update -y
        apt-get install -y nginx mariadb-server python3 python3-pip gettext-base cron curl
        CRON_SERVICE=cron
        ;;
    rhel|rocky|almalinux|fedora)
        dnf install -y nginx mariadb-server python3 python3-pip gettext cronie curl
        # Pada RHEL 10, envsubst bisa berada di paket terpisah.
        command -v envsubst >/dev/null 2>&1 || dnf install -y gettext-envsubst
        CRON_SERVICE=crond
        ;;
    *)
        echo "[ERROR] Distro ${ID} belum didukung!" >&2
        exit 1
        ;;
esac

systemctl enable --now "${CRON_SERVICE}"

echo "================================"
echo "Installation Completed"
echo "================================"
nginx -v
mariadb --version
python3 --version
pip3 --version
