#!/usr/bin/env bash
# 04_file_integrity.sh - File Integrity Monitoring (FIM)

set -euo pipefail

BASELINE="${FIM_BASELINE:-logs/sys_baseline.sha256}"

# File konfigurasi yang akan dipantau
FILES_TO_MONITOR=(
    "/etc/passwd"
    "/etc/shadow"
    "/etc/ssh/sshd_config"
    "/etc/nginx/nginx.conf"
    "/etc/systemd/system/webapp.service"
)

usage() {
    echo "Penggunaan: $0 [init|check]"
    echo "  init  : Membuat baseline SHA-256"
    echo "  check : Memeriksa integritas file"
}

init_baseline() {
    local existing_files=()
    local file

    for file in "${FILES_TO_MONITOR[@]}"; do
        if [[ -f "$file" && -r "$file" ]]; then
            existing_files+=("$file")
        else
            echo "[INFO] File tidak tersedia atau tidak bisa dibaca: $file"
        fi
    done

    if [[ ${#existing_files[@]} -eq 0 ]]; then
        echo "[ERROR] Tidak ada file yang bisa dipantau." >&2
        return 1
    fi

    mkdir -p "$(dirname "$BASELINE")"
    sha256sum "${existing_files[@]}" > "$BASELINE"
    chmod 600 "$BASELINE"

    echo "[SUCCESS] Baseline dibuat: $BASELINE"
    echo "[INFO] Jumlah file dipantau: ${#existing_files[@]}"
}

check_integrity() {
    if [[ ! -f "$BASELINE" ]]; then
        echo "[ERROR] Baseline belum ada. Jalankan: $0 init" >&2
        return 1
    fi

    echo "[INFO] Memeriksa integritas file..."

    if sha256sum --check --status "$BASELINE"; then
        echo "[OK] Semua file sesuai baseline."
    else
        echo "[SECURITY ALERT] File hilang atau berubah!" >&2
        sha256sum --check "$BASELINE" || true
        return 1
    fi
}

case "${1:-}" in
    init)
        init_baseline
        ;;
    check)
        check_integrity
        ;;
    *)
        usage
        exit 1
        ;;
esac
