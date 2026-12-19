# RUNBOOK — Server Tiga Tier (Nginx · Backend · MariaDB)

**Proyek:** UK5 Team-Based Project, Praktikum Sistem Operasi (21163120217)
**Kelompok:** 2, TI-B 2026
**Repositori:** https://github.com/nadyaarifatus28-ui/uk5-multitier-deploy
**Versi dokumen:** 1.0.0-draft · **Tanggal:** 19 Desember 2026

> Petunjuk: bagian bertanda `[ISI: ...]` harus dilengkapi tim sebelum dokumen diserahkan. Hapus petunjuk ini pada versi final.

---

## Bab 1. Ikhtisar Arsitektur

### 1.1 Topologi

```
Internet / klien
      │  TCP 80 (HTTP), TCP 22 (SSH, administrasi)
      ▼
┌───────────────────────────────┐
│ Firewall (firewalld / ufw)    │  default deny; hanya 22, 80 (+443 di ufw)
└───────────────┬───────────────┘
                ▼
        ┌──────────────┐   reverse proxy
        │    Nginx     │   :80
        └──────┬───────┘
               ▼  127.0.0.1:8000 (loopback saja)
        ┌──────────────┐
        │ Backend app  │   webapp.service (systemd, Restart otomatis)
        │  (app.py)    │
        └──────┬───────┘
               ▼  127.0.0.1:3306 (loopback saja)
        ┌──────────────┐
        │   MariaDB    │   bind-address = 127.0.0.1
        └──────────────┘
```

### 1.2 Matriks port

| Port | Layanan | Dapat dijangkau dari luar? | Keterangan |
|---|---|---|---|
| 22/tcp | OpenSSH 9.9 | Ya | Administrasi |
| 80/tcp | nginx 1.26.3 | Ya | Satu-satunya pintu masuk aplikasi |
| 8000/tcp | Backend | Tidak (loopback) | Hanya diakses Nginx |
| 3306/tcp | MariaDB | Tidak (loopback) | `bind-address = 127.0.0.1` |

Bukti: pemindaian Nmap penuh (65.535 port) dari luar VM pada 19 Des 2026 hanya menemukan port 22 dan 80 terbuka (lihat Bab 6).

### 1.3 Model pertahanan berlapis

1. **Jaringan:** firewall default deny; hanya layanan yang diperlukan dibuka. Layanan `cockpit` (9090) telah dihapus dari firewall.
2. **Isolasi tier:** backend dan database hanya mendengarkan di loopback.
3. **Sistem:** SELinux Enforcing (keluarga RHEL); sandboxing pada unit systemd `[ISI: opsi yang dipakai, mis. NoNewPrivileges, ProtectSystem, PrivateTmp, jika ada di webapp.service]`.
4. **Integritas:** FIM berbasis SHA-256 (`scripts/04_file_integrity.sh`), dicek tiap jam lewat cron.
5. **Ketahanan:** `webapp.service` dan MariaDB pulih otomatis setelah proses dimatikan paksa.

### 1.4 Struktur repositori

| Jalur | Fungsi |
|---|---|
| `scripts/03_configure_sec.sh` | Hardening otomatis (firewall, dan SELinux bila tersedia) |
| `scripts/04_file_integrity.sh` | FIM: mode `init` dan `check` |
| `tests/health_check.sh` | Pemeriksaan kesehatan terpadu |
| `docs/evidence/` | Bukti pengujian (screenshot) |
| `docs/audit/` | Kerangka laporan audit |
| `[ISI: skrip deploy utama]` | `[ISI: nama skrip deploy, mis. deploy.sh atau scripts/deploy_all.sh]` |
| `.env.example` | Template variabel lingkungan (tanpa nilai rahasia) |

---

## Bab 2. Prasyarat Sistem

| Item | Spesifikasi |
|---|---|
| Sistem operasi | AlmaLinux (keluarga RHEL) atau Ubuntu 24.04 LTS |
| vCPU | `[ISI: minimum, mis. 2]` |
| RAM | `[ISI: minimum, mis. 2 GB]` |
| Disk / partisi LVM | `[ISI: ukuran dan skema partisi dari Milestone 1]` |
| Paket | nginx, MariaDB 10.11, Python 3.12, firewalld (RHEL) atau ufw (Ubuntu), cron, ApacheBench dan Nmap (untuk pengujian) |
| Jaringan | Akses internet untuk mengunduh paket; port 22 dan 80 diizinkan |
| Hak akses | Pengguna dengan `sudo` |

Versi yang telah diuji:

| Lingkungan | Versi |
|---|---|
| VM Kelompok 2 (VirtualBox) | AlmaLinux; nginx 1.26.3; MariaDB 10.11.19; OpenSSH 9.9; firewalld; SELinux |
| VM Ubuntu | Ubuntu 24.04; nginx 1.24.0; MariaDB 10.11.14; Python 3.12.3 |

---

## Bab 3. Prosedur Deployment

### 3.1 Persiapan

```bash
git clone https://github.com/nadyaarifatus28-ui/uk5-multitier-deploy.git /tmp/tbp-deploy
cd /tmp/tbp-deploy
cp .env.example .env
# Isi nilai rahasia (mis. DB_PASS) di .env. JANGAN commit file .env.
```

Variabel lingkungan:

| Variabel | Fungsi | Contoh |
|---|---|---|
| `DB_PASS` | Password database | `[ISI: dari .env.example]` |
| `[ISI: variabel lain]` | | |

### 3.2 Eksekusi

```bash
sudo ./[ISI: skrip deploy utama]
```

Kriteria keberhasilan: tanpa prompt interaktif, exit code `0`, selesai kurang dari 5 menit.

### 3.3 Hardening dan FIM

```bash
sudo ./scripts/03_configure_sec.sh
sudo ./scripts/04_file_integrity.sh init     # buat baseline SHA-256
sudo ./scripts/04_file_integrity.sh check    # verifikasi
```

Pemeriksaan FIM dijadwalkan di `/etc/cron.d/fim-check` (`0 * * * *`, root); keluaran ke `/var/log/fim-check.log`.

### 3.4 Verifikasi

```bash
./tests/health_check.sh
sudo ss -tulpn | grep -E ':(80|8000|3306)\b'   # 3306 dan 8000 harus di 127.0.0.1
sudo firewall-cmd --list-all                   # RHEL: hanya http, ssh (+dhcpv6-client)
getenforce                                     # RHEL: Enforcing
curl -sI http://127.0.0.1/health | head -1     # HTTP/1.1 200 OK
```

---

## Bab 4. SOP Pemeliharaan Berkala

> Catatan jujur: prosedur di bawah menjelaskan praktik yang direkomendasikan. Item yang sudah diotomasi ditandai **[Otomatis]**, sisanya **[Manual]** atau **[Rencana]**.

| Frekuensi | Tugas | Perintah / lokasi | Status |
|---|---|---|---|
| Setiap jam | Pemeriksaan integritas file | `/etc/cron.d/fim-check` → `/var/log/fim-check.log` | **[Otomatis]** |
| Harian | Jalankan health check dan tinjau log | `./tests/health_check.sh`; `journalctl -u webapp.service --since "24 hours ago"` | [Manual] |
| Mingguan | Tinjau log Nginx | `/var/log/nginx/access.log`, `error.log` | [Manual] |
| Mingguan | Cek kapasitas disk | `df -h`; `journalctl --disk-usage` | [Manual] |
| Mingguan | Cek firewall tidak menambah layanan tak terduga | `sudo firewall-cmd --list-all` | [Manual] |
| Bulanan | Patch OS | RHEL: `sudo dnf upgrade -y`; Ubuntu: `sudo apt update && sudo apt upgrade -y`, lalu jalankan health check | [Manual] |
| Bulanan | Rotasi dan pembersihan log | `sudo logrotate -f /etc/logrotate.conf`; `sudo journalctl --vacuum-time=30d` | `[ISI: apakah sudah dikonfigurasi?]` |
| Harian | Backup database | `[ISI: skrip backup]` | [Rencana] |

### 4.1 Backup database (rencana)

Contoh prosedur (sesuaikan dan uji sebelum dicantumkan sebagai "Otomatis"):

```bash
sudo mkdir -p /var/backups/db
sudo mysqldump -u root -p webapp_db | gzip > /var/backups/db/webapp_db_$(date +%F).sql.gz
sudo chmod 600 /var/backups/db/*.gz
```

`[ISI: nama database sebenarnya, enkripsi (mis. gpg) bila diterapkan, dan jadwal cron]`

### 4.2 Setelah mengubah file yang dipantau FIM

Setelah perubahan sah pada file yang dipantau (mis. `webapp.service`), perbarui baseline:

```bash
sudo ./scripts/04_file_integrity.sh init
```

---

## Bab 5. Playbook Troubleshooting

### 5.0 Pohon keputusan awal

```
Situs tidak bisa diakses / error?
├─ curl http://127.0.0.1/health  →  200?
│   ├─ Ya  → masalah jaringan/firewall dari sisi klien → Playbook E
│   └─ Tidak
│       ├─ 502 / 504 dari Nginx → backend bermasalah → Playbook A / B
│       ├─ Koneksi ditolak (port 80) → Nginx mati → Playbook C
│       └─ Server lambat/hang → Playbook D (OOM / disk)
└─ Tidak yakin → jalankan ./tests/health_check.sh untuk mengisolasi layer
```

Investigasi standar (lakukan runut, jangan menebak):

```bash
systemctl status nginx webapp mariadb --no-pager     # nama unit MariaDB: mariadb
journalctl -xe --no-pager | tail -50
sudo ss -tulpn
./tests/health_check.sh
```

### Playbook A. Backend (`webapp.service`) crash

- **Prasyarat:** Nginx mengembalikan 502, atau `health_check.sh` gagal pada webapp.
- **Tindakan:**
  ```bash
  systemctl status webapp.service --no-pager
  journalctl -u webapp.service --since "10 min ago" -n 50 --no-pager
  sudo systemctl restart webapp.service
  ```
- **Verifikasi:** `curl -sI http://127.0.0.1/health | head -1` menampilkan `200`.
- **Catatan:** unit memakai restart otomatis (`RestartSec=5s`); pada uji chaos, layanan aktif kembali sekitar 5 detik setelah `kill -9`.

### Playbook B. Nginx 504 (upstream timeout) saat beban tinggi

- **Gejala:** error log Nginx berisi `upstream timed out (110: Connection timed out)` ke `127.0.0.1:8000`.
- **Diagnosa:**
  ```bash
  sudo tail -50 /var/log/nginx/error.log
  sudo awk '{print $9}' /var/log/nginx/access.log | sort | uniq -c | sort -rn
  ```
- **Mitigasi:** `[ISI: sesuai hasil perbaikan temuan T2, mis. naikkan request_queue_size / pindah ke gunicorn dengan beberapa worker]`
- **Verifikasi:** ulangi `ab -n 5000 -c 100 http://127.0.0.1/`; target 0 request gagal.

### Playbook C. Nginx mati

- **Tindakan:**
  ```bash
  sudo nginx -t                         # periksa sintaks konfigurasi
  sudo systemctl restart nginx
  journalctl -u nginx --since "10 min ago" --no-pager
  ```
- **Verifikasi:** `ss -tulpn | grep :80` dan `curl -sI http://127.0.0.1/ | head -1`.

### Playbook D. Database mati atau rusak

- **Prasyarat:** `health_check.sh` menandai mariadb gagal.
- **Restart:**
  ```bash
  systemctl status mariadb --no-pager
  sudo systemctl restart mariadb
  ss -tulpn | grep 3306        # harus 127.0.0.1:3306
  ```
- **Dugaan korupsi data:** hentikan trafik, lalu periksa dan restore.
  ```bash
  sudo systemctl stop nginx
  sudo mysqlcheck -u root -p --all-databases
  # restore dari backup terakhir (lihat Bab 4.1):
  gunzip -c /var/backups/db/webapp_db_<TANGGAL>.sql.gz | sudo mysql -u root -p webapp_db
  ./tests/health_check.sh && sudo systemctl start nginx
  ```
- **Catatan:** pada uji chaos, MariaDB pulih setelah `pkill -9 mariadbd`.

### Playbook E. Server lambat, OOM, atau disk penuh

```bash
free -h; df -h
sudo dmesg | grep -i -E "out of memory|oom" | tail
journalctl --disk-usage
sudo journalctl --vacuum-size=200M          # bebaskan ruang jurnal
```

Verifikasi: `df -h` menunjukkan ruang kosong, lalu jalankan `./tests/health_check.sh`.
`[ISI: hasil uji "disk penuh" bila sudah dijalankan]`

### Playbook F. Gangguan jaringan / port tak terduga terbuka

```bash
sudo ss -tulpn
sudo firewall-cmd --list-all            # RHEL; Ubuntu: sudo ufw status verbose
```

Layanan yang tidak diperlukan dihapus, mis. `sudo firewall-cmd --permanent --remove-service=cockpit && sudo firewall-cmd --reload`. Verifikasi dengan Nmap dari mesin lain: hanya 22 dan 80 yang boleh terbuka.

### Playbook G. Secret terlanjur ter-commit

1. Anggap secret bocor; **ganti password** (database) segera.
2. Hapus file dari repositori dan pastikan `.env` ada di `.gitignore`.
3. Pertimbangkan membersihkan riwayat Git (koordinasikan dengan seluruh anggota tim).

### Playbook H. Perubahan file terdeteksi FIM

1. Baca `/var/log/fim-check.log` untuk file yang berubah.
2. Tentukan apakah perubahan sah (ada tiket/jadwal perubahan).
3. Jika tidak sah: isolasi server, selidiki log (`journalctl`, `last`), pulihkan file dari sumber tepercaya.
4. Jika sah: perbarui baseline (Bab 4.2).

---

## Bab 6. Lampiran dan Audit Trail

### 6.1 Hasil pemindaian Nmap (audit silang)

Dijalankan 19 Des 2026 dari laptop auditor (WSL Ubuntu, Nmap 7.98) ke 192.168.110.228. Pemindaian penuh `nmap -Pn -p- -sV -T4 --max-retries 1 --host-timeout 30m` selesai dalam 705,32 detik.

| Port | Status | Layanan |
|---|---|---|
| 22/tcp | open | OpenSSH 9.9 (protocol 2.0) |
| 80/tcp | open | nginx 1.26.3 |
| Lainnya | 65.533 filtered (64.831 no-response, 702 host-unreach) | — |

Bukti: `docs/evidence/` `[ISI: nama file screenshot]`.

### 6.2 Uji beban ApacheBench (lokal, VM Ubuntu, sebelum perbaikan)

| Metrik | Target | 100 req, c=10 | 5.000 req, c=100 (uji 1) | 5.000 req, c=100 (uji 2) |
|---|---|---|---|---|
| Failed requests | 0 | 0 | 48 | 48 |
| Requests per second | > 500 | 98,64 | 81,91 | 81,86 |
| Time per request (mean) | < 50 ms | 101,4 ms | 1.220,9 ms | 1.221,6 ms |

Penyebab: 48 respons HTTP 504 (upstream timeout ke backend). `[ISI: hasil uji ulang setelah perbaikan]`
Uji dari luar VM: `[ISI: hasil ab ke 192.168.110.228]`

### 6.3 Hasil uji chaos

| Skenario | Hasil | Status |
|---|---|---|
| `kill -9` webapp.service | PID 13008 → 27573; aktif kembali sekitar 5 detik | Lulus |
| `pkill -9 mariadbd` | MariaDB pulih, PID baru 28768, hanya di 127.0.0.1:3306 | Lulus |
| Disk penuh | `[ISI]` | Menunggu |

### 6.4 Temuan audit

| No | Temuan | Tingkat | Status |
|---|---|---|---|
| T1 | `.env` berisi `DB_PASS` ter-commit di repositori publik | CRITICAL | `[ISI: password sudah diganti?]` |
| T2 | 48 dari 5.000 request gagal (HTTP 504) | MEDIUM | `[ISI]` |
| T3 | Firewall membuka `cockpit` (9090) | MEDIUM | Teratasi |
| T4 | FIM hanya memantau 3 dari 5 file pada WSL; path cron tidak portabel | LOW | `[ISI]` |
| T5 | Backend tidak terhubung ke database | LOW | `[ISI]` |
| T6 | Port 631 (CUPS) terlihat pada pemindaian loopback | INFO | Tidak terekspos ke jaringan |

### 6.5 Audit benchmark CIS

`[ISI: hasil audit CIS benchmark (mis. Lynis atau CIS-CAT) beserta skor. Belum ada di laporan Milestone 3; jalankan audit atau tulis bahwa audit belum dilakukan.]`

### 6.6 Riwayat revisi dokumen

| Versi | Tanggal | Penulis | Perubahan |
|---|---|---|---|
| 1.0.0-draft | 2026-12-19 | Nadya Arifatus Zahra | Draf awal dari laporan Milestone 3 |
| | | | |
