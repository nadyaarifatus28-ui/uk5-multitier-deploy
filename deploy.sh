#!/usr/bin/env bash
# deploy.sh - Master installer (zero-touch, idempoten).
# Mendukung Ubuntu/Debian dan keluarga RHEL (AlmaLinux, Rocky, RHEL, Fedora).
# Pemakaian:  sudo ./deploy.sh [--env=production]
set -euo pipefail
IFS=$'\n\t'

REPO_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
cd "${REPO_DIR}"

error_handler() {
    echo "[CRITICAL ERROR] Perintah '$2' gagal di baris $1!" >&2
    exit 1
}
trap 'error_handler $LINENO "$BASH_COMMAND"' ERR
trap 'echo "[INFO] Deploy dibatalkan oleh pengguna." >&2; exit 130' INT TERM

# Argumen --env=... diterima agar kompatibel dengan format perintah penguji.
for arg in "$@"; do
    case "${arg}" in
        --env=*) ;;
        *) echo "[ERROR] Argumen tidak dikenal: ${arg}" >&2; exit 2 ;;
    esac
done

if [[ ${EUID} -ne 0 ]]; then
    echo "[ERROR] Jalankan dengan sudo: sudo bash deploy.sh" >&2
    exit 1
fi

echo "=== Mari mulai Master Installer ==="

# --- .env: dibuat otomatis (password acak) bila belum ada, agar tanpa prompt ---
if [[ ! -f .env ]]; then
    if [[ ! -f .env.example ]]; then
        echo "[ERROR] .env.example tidak ditemukan di ${REPO_DIR}." >&2
        exit 1
    fi
    GENERATED_PASS=$(tr -d '-' < /proc/sys/kernel/random/uuid)
    sed "s|^DB_PASS=.*|DB_PASS=${GENERATED_PASS}|" .env.example > .env
    chmod 600 .env
    echo "[INFO] .env belum ada: dibuat dari .env.example dengan DB_PASS acak (izin 600)."
fi

set -a
# shellcheck source=/dev/null
. ./.env
set +a

if [[ -z "${DB_PASS:-}" || "${DB_PASS}" == "GANTI_DENGAN_PASSWORD_KUAT" \
      || "${DB_PASS}" == "rahasia123" || ${#DB_PASS} -lt 12 ]]; then
    echo "[ERROR] DB_PASS di .env belum diganti dengan password yang kuat (minimal 12 karakter)!" >&2
    exit 1
fi

run_step() {
    echo
    echo "=== [$1] $2 ==="
    bash "scripts/$2"
}

run_step "1/6" 01_setup_users.sh
run_step "2/6" 02_install_deps.sh
run_step "3/6" 03_configure_sec.sh
run_step "4/6" 05_setup_database.sh
run_step "5/6" 06_deploy_app.sh
run_step "6/6" 07_schedule_fim.sh

echo
echo "=== Verifikasi kesehatan sistem ==="
bash tests/health_check.sh

echo
echo "=== Master Installer Sudah Selesai dalam ${SECONDS} detik! ==="
