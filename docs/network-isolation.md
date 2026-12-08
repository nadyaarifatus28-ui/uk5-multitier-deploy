# Network Isolation – AlmaLinux

## 1. Objective
Mengamankan jaringan deployment dengan membatasi akses langsung ke database dan backend.

## 2. Database Isolation
MariaDB dikonfigurasi menggunakan:
- bind-address: 127.0.0.1
- port: 3306
- max_connections: 100

Dengan konfigurasi tersebut, MariaDB hanya menerima koneksi lokal.

## 3. Firewall Configuration
Firewall menggunakan firewalld pada AlmaLinux.

Aturan yang diterapkan:
- SSH (22): diizinkan jika diperlukan untuk administrasi.
- HTTP (80): diizinkan untuk Nginx.
- HTTPS (443): diizinkan jika HTTPS digunakan.
- Backend (8000): tidak dibuka secara publik.
- MariaDB (3306): tidak dibuka secara publik.

## 4. Verification
Pengujian dilakukan menggunakan:
- `systemctl status mariadb`
- `SHOW VARIABLES` untuk memeriksa konfigurasi MariaDB.
- `ss -lntp` untuk memeriksa alamat listening.
- `firewall-cmd --list-all` untuk memeriksa aturan firewall.
- Nmap dari perangkat lain yang dapat menjangkau VM.

## 5. Expected Result
- MariaDB listening pada 127.0.0.1:3306.
- Backend tidak diekspos langsung ke jaringan publik.
- Port 3306 tidak diizinkan oleh firewall.
- Nginx dapat diakses melalui HTTP jika service aktif.

## 6. Conclusion
Network isolation diterapkan untuk mengurangi paparan layanan internal dan membatasi akses jaringan hanya pada layanan yang diperlukan.
