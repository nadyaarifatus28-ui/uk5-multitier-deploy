#!/usr/bin/env bash
# 06_deploy_app.sh - Pasang aplikasi backend, konfigurasi Nginx, dan unit systemd, lalu jalankan layanan.
# Idempoten. Membutuhkan DOMAIN_NAME dan APP_PORT (dari .env).
set -euo pipefail
IFS=$'\n\t'

TMP_DIR=$(mktemp -d)
cleanup() { rm -rf "${TMP_DIR}"; }
error_handler() {
    echo "[CRITICAL ERROR] Perintah '$2' gagal di baris $1! Membersihkan file sementara..." >&2
    cleanup
    exit 1
}
trap 'error_handler $LINENO "$BASH_COMMAND"' ERR
trap cleanup EXIT

REPO_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
CONF_DIR="${CONF_DIR:-${REPO_DIR}/config}"
APP_DIR=/var/www/webapp
LOG_DIR=/var/log/webapp

if [[ ${EUID} -ne 0 ]]; then
    echo "[ERROR] Jalankan sebagai root (sudo)." >&2
    exit 1
fi

: "${DOMAIN_NAME:?DOMAIN_NAME belum diset}" "${APP_PORT:?APP_PORT belum diset}"
export DOMAIN_NAME APP_PORT

if ! id webapp >/dev/null 2>&1; then
    echo "[ERROR] User webapp belum ada. Jalankan scripts/01_setup_users.sh dulu." >&2
    exit 1
fi

echo "[INFO] Memasang aplikasi ke ${APP_DIR}..."
install -d -o webapp -g webapp -m 750 "${APP_DIR}" "${APP_DIR}/data" "${LOG_DIR}"
install -o webapp -g webapp -m 640 "${REPO_DIR}/app/app.py" "${APP_DIR}/app.py"
install -m 644 "${REPO_DIR}/systemd/webapp.service" /etc/systemd/system/webapp.service

echo "[INFO] Merender konfigurasi Nginx dari template..."
# Hanya variabel yang disebut yang diganti; variabel Nginx seperti $host tidak tersentuh.
# shellcheck disable=SC2016
envsubst '${DOMAIN_NAME} ${APP_PORT}' < "${CONF_DIR}/nginx.conf.template" > "${TMP_DIR}/nginx.rendered"

if grep -qE '^[[:space:]]*http[[:space:]]*\{' "${TMP_DIR}/nginx.rendered"; then
    # Template berupa nginx.conf lengkap.
    [[ -f /etc/nginx/nginx.conf.orig ]] || cp /etc/nginx/nginx.conf /etc/nginx/nginx.conf.orig
    install -m 644 "${TMP_DIR}/nginx.rendered" /etc/nginx/nginx.conf
else
    # Template berupa blok server; hapus situs bawaan Debian/Ubuntu agar tidak bentrok.
    rm -f /etc/nginx/sites-enabled/default
    install -D -m 644 "${TMP_DIR}/nginx.rendered" /etc/nginx/conf.d/webapp.conf
fi
nginx -t

systemctl daemon-reload
systemctl enable webapp nginx
systemctl restart webapp
systemctl restart nginx

echo "[INFO] Menunggu backend merespons..."
ok=0
for _ in {1..20}; do
    if curl -fsS -o /dev/null "http://127.0.0.1:${APP_PORT}/health"; then ok=1; break; fi
    sleep 1
done
if [[ ${ok} -ne 1 ]]; then
    echo "[ERROR] Backend tidak menjawab /health. Log terakhir:" >&2
    journalctl -u webapp -n 20 --no-pager >&2 || true
    exit 1
fi

echo "[SUCCESS] Aplikasi, Nginx, dan webapp.service aktif."
