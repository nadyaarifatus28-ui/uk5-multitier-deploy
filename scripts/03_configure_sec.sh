#!/usr/bin/env bash
# 03_configure_sec.sh - Konfigurasi firewall dan SELinux (idempoten, multi-distro)
set -euo pipefail
IFS=$'\n\t'

# shellcheck disable=SC2329
error_handler() {
    local line_no=$1
    local last_command=$2
    echo "[CRITICAL ERROR] Perintah '${last_command}' gagal di baris ${line_no}!" >&2
    exit 1
}
trap 'error_handler $LINENO "$BASH_COMMAND"' ERR
trap 'echo "[INFO] Skrip dibatalkan oleh pengguna."; exit 130' INT TERM

# Port publik yang dibuka. Port 8000 (backend) dan 3306 (database) sengaja tidak dibuka.
ALLOWED_PORTS=(22 80 443)

configure_ufw() {
    if ! command -v ufw >/dev/null 2>&1; then
        export DEBIAN_FRONTEND=noninteractive
        sudo apt-get update -y
        sudo apt-get install -y ufw
    fi

    sudo ufw default deny incoming
    sudo ufw default allow outgoing

    local port
    for port in "${ALLOWED_PORTS[@]}"; do
        sudo ufw allow "${port}/tcp"
    done

    sudo ufw --force enable
    sudo ufw status verbose
}

configure_firewalld() {
    if ! command -v firewall-cmd >/dev/null 2>&1; then
        sudo dnf install -y firewalld
    fi

    sudo systemctl enable --now firewalld

    local svc
    for svc in ssh http https; do
        sudo firewall-cmd --permanent --add-service="${svc}"
    done

    sudo firewall-cmd --reload
    sudo firewall-cmd --list-all
}

configure_selinux() {
    if ! command -v getenforce >/dev/null 2>&1; then
        echo "[INFO] SELinux tidak tersedia di sistem ini, bagian SELinux dilewati."
        return 0
    fi

    local mode
    mode=$(getenforce)

    if [ "${mode}" = "Disabled" ]; then
        echo "[WARN] SELinux berstatus Disabled. Aktifkan lewat /etc/selinux/config lalu reboot." >&2
        return 0
    fi

    if [ "${mode}" != "Enforcing" ]; then
        sudo setenforce 1
    fi

    # Mengizinkan Nginx meneruskan request ke backend di 127.0.0.1:8000
    sudo setsebool -P httpd_can_network_connect 1
    echo "[SUCCESS] SELinux mode: $(getenforce)"
}

echo "[INFO] Mulai konfigurasi keamanan..."

if [ -f /etc/os-release ]; then
    # shellcheck source=/dev/null
    . /etc/os-release
    OS_ID=${ID}
else
    echo "OS tidak dikenali!" >&2
    exit 1
fi

case "${OS_ID}" in
    rhel|rocky|almalinux|fedora)
        echo "[INFO] Terdeteksi RHEL family, memakai firewalld dan SELinux."
        configure_firewalld
        configure_selinux
        ;;
    ubuntu|debian)
        echo "[INFO] Terdeteksi Debian/Ubuntu family, memakai ufw."
        configure_ufw
        configure_selinux
        ;;
    *)
        echo "Distro ${OS_ID} belum didukung!" >&2
        exit 1
        ;;
esac

echo "[SUCCESS] Konfigurasi keamanan selesai."
