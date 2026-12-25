#!/usr/bin/env bash
# 07_schedule_fim.sh - Pasang FIM ke lokasi tetap, buat baseline, dan jadwalkan pengecekan tiap jam.
# Path absolut (tidak bergantung pada lokasi repo), sehingga aman walau repo dihapus.
set -euo pipefail
IFS=$'\n\t'

error_handler() {
    echo "[CRITICAL ERROR] Perintah '$2' gagal di baris $1!" >&2
    exit 1
}
trap 'error_handler $LINENO "$BASH_COMMAND"' ERR

REPO_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
FIM_BIN=/usr/local/sbin/fim-check.sh
FIM_DIR=/var/lib/fim
FIM_BASELINE_PATH="${FIM_DIR}/sys_baseline.sha256"
FIM_LOG=/var/log/fim-check.log

if [[ ${EUID} -ne 0 ]]; then
    echo "[ERROR] Jalankan sebagai root (sudo)." >&2
    exit 1
fi

install -D -m 750 "${REPO_DIR}/scripts/04_file_integrity.sh" "${FIM_BIN}"
install -d -m 700 "${FIM_DIR}"
touch "${FIM_LOG}"
chmod 600 "${FIM_LOG}"

echo "[INFO] Membuat baseline FIM..."
FIM_BASELINE="${FIM_BASELINE_PATH}" "${FIM_BIN}" init

cat > /etc/cron.d/fim-check <<CRON
FIM_BASELINE=${FIM_BASELINE_PATH}
0 * * * * root ${FIM_BIN} check >> ${FIM_LOG} 2>&1
CRON
chmod 644 /etc/cron.d/fim-check

echo "[INFO] Pemeriksaan awal..."
FIM_BASELINE="${FIM_BASELINE_PATH}" "${FIM_BIN}" check

echo "[SUCCESS] FIM aktif; dijadwalkan setiap jam lewat /etc/cron.d/fim-check."
