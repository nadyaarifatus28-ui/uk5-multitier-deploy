#!/usr/bin/env bash
# 05_setup_database.sh - Konfigurasi MariaDB (loopback saja) serta database dan user aplikasi.
# Idempoten: aman dijalankan berulang. Membutuhkan DB_NAME, DB_USER, DB_PASS (dari .env).
set -euo pipefail
IFS=$'\n\t'

error_handler() {
    echo "[CRITICAL ERROR] Perintah '$2' gagal di baris $1!" >&2
    exit 1
}
trap 'error_handler $LINENO "$BASH_COMMAND"' ERR

REPO_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
CONF_DIR="${CONF_DIR:-${REPO_DIR}/config}"

if [[ ${EUID} -ne 0 ]]; then
    echo "[ERROR] Jalankan sebagai root (sudo)." >&2
    exit 1
fi

: "${DB_NAME:?DB_NAME belum diset}" "${DB_USER:?DB_USER belum diset}" "${DB_PASS:?DB_PASS belum diset}"

if [[ ! "${DB_NAME}" =~ ^[A-Za-z0-9_]+$ || ! "${DB_USER}" =~ ^[A-Za-z0-9_]+$ ]]; then
    echo "[ERROR] DB_NAME dan DB_USER hanya boleh huruf, angka, dan underscore." >&2
    exit 1
fi

# shellcheck source=/dev/null
. /etc/os-release
case "${ID}" in
    ubuntu|debian)                    CNF_DIR=/etc/mysql/mariadb.conf.d ;;
    rhel|rocky|almalinux|fedora)      CNF_DIR=/etc/my.cnf.d ;;
    *) echo "[ERROR] Distro ${ID} belum didukung!" >&2; exit 1 ;;
esac

echo "[INFO] Memasang konfigurasi database (bind-address loopback)..."
install -D -m 644 "${CONF_DIR}/database.cnf" "${CNF_DIR}/99-webapp.cnf"

systemctl enable mariadb
systemctl restart mariadb

ready=0
for _ in {1..30}; do
    if mariadb -e "SELECT 1" >/dev/null 2>&1; then ready=1; break; fi
    sleep 1
done
if [[ ${ready} -ne 1 ]]; then
    echo "[ERROR] MariaDB tidak siap setelah 30 detik." >&2
    journalctl -u mariadb -n 20 --no-pager >&2 || true
    exit 1
fi

# Escape untuk literal string SQL (backslash dan tanda kutip tunggal).
ESC_PASS=${DB_PASS//\\/\\\\}
ESC_PASS=${ESC_PASS//\'/\'\'}

echo "[INFO] Membuat database dan user aplikasi..."
mariadb <<SQL
CREATE DATABASE IF NOT EXISTS \`${DB_NAME}\` CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci;
CREATE USER IF NOT EXISTS '${DB_USER}'@'localhost' IDENTIFIED BY '${ESC_PASS}';
ALTER USER '${DB_USER}'@'localhost' IDENTIFIED BY '${ESC_PASS}';
GRANT ALL PRIVILEGES ON \`${DB_NAME}\`.* TO '${DB_USER}'@'localhost';
FLUSH PRIVILEGES;
SQL

echo "[SUCCESS] Database ${DB_NAME} dan user ${DB_USER} siap."
