# kemenbud-monitoring

Pemantauan untuk tiga layanan Kemenbud yang sudah berjalan di VM:

| Layanan | Alamat |
|---|---|
| fe-kebudayaan | `http://<vm>:3000/` |
| be-content | `http://<vm>:8001/api/content/health/` |
| be-events | `http://<vm>:8002/api/events/health/` |

Aplikasi tidak diubah. Prometheus memeriksa ketiganya dari luar memakai
blackbox-exporter, ditambah metrik host dan container.

## Isi stack

| Service | Port | Fungsi |
|---|---|---|
| `prometheus` | 9090 | Menyimpan metrik, menjalankan aturan alert |
| `grafana` | 3001 | Dasbor, sudah ter-provision otomatis |
| `blackbox-exporter` | 9115 | Probe HTTP ke tiga layanan |
| `node-exporter` | 9100 | CPU, memori, disk, jaringan host + metrik container (profil `host`) |
| `docker-stats` | - | Menulis CPU/memori per container lewat Docker CLI (profil `host`) |

Metrik per container sengaja tidak memakai cAdvisor: Docker di VM ini menyimpan
image dengan containerd snapshotter, dan cAdvisor tidak bisa memetakan layer itu
ke nama container (metriknya muncul tanpa label `name`). `docker-stats`
mengambil angka dari `docker stats` setiap 15 detik dan menuliskannya sebagai
textfile yang dibaca `node-exporter` (`--collector.textfile.directory`).

Grafana: `http://<vm>:3001` — dasbor **Kemenbud - Kesehatan Layanan** hanya bisa
dibuka setelah login (`admin`). Akses anonim dimatikan
(`GF_AUTH_ANONYMOUS_ENABLED=false`), dan pendaftaran akun sendiri juga ditutup.
Kata sandi admin dibuat otomatis saat deploy pertama dan disimpan di
`/home/train/monitoring/.env` pada VM, tidak pernah masuk git; baca dengan
`sudo grep GRAFANA_ADMIN_PASSWORD /home/train/monitoring/.env` atau
`grep GRAFANA_ADMIN_PASSWORD /home/train/monitoring/.env` sesuai izin file.

## Deploy

Push ke `main` pada repo ini memicu `.github/workflows/deploy.yml` pada runner
self-hosted di VM. Workflow menyalin stack ke `/home/train/monitoring`,
menarik image, menyalakan ulang, lalu memastikan Prometheus dan Grafana sehat
dan ketiga target terprobe `200`. Deploy gagal bila salah satu target mati.

Menambah layanan yang dipantau: tambahkan satu entri `targets` beserta label
`service` pada job `kebudayaan-http` di `prometheus/prometheus.yml`, lalu push.

## Menjalankan di mesin sendiri

Stack ini bisa dinyalakan tanpa VM, untuk mencoba dasbor atau mengubah aturan
alert. Yang portable hanya Prometheus, Grafana, dan blackbox-exporter; metrik
host dan metrik per container butuh Docker Linux (lihat profil `host`).

Linux (Docker Engine biasa) — sama persis dengan yang dipakai di VM:

```bash
cp .env.example .env      # isi GRAFANA_ADMIN_PASSWORD
docker compose --profile host up -d
```

Windows atau macOS dengan Docker Desktop — tanpa profil `host`, karena
node-exporter memasang `/proc`, `/sys`, dan `/` yang tidak ada di sana:

```powershell
Copy-Item .env.example .env
docker compose up -d
```

Catatan untuk keduanya:

- Bila port bawaan sudah dipakai, ubah `GRAFANA_PORT`, `PROMETHEUS_PORT`,
  `NODE_EXPORTER_PORT`, atau `BLACKBOX_PORT` di `.env`.
- Tanpa tiga aplikasi Kemenbud di `localhost:3000`, `8001`, dan `8002`, panel
  probe akan berstatus DOWN. Itu wajar; stack-nya sendiri tetap sehat.
- Tanpa profil `host`, target `node-exporter` ikut DOWN dan panel CPU/memori
  host serta container kosong. Prometheus menandainya sebagai target mati,
  bukan error.
- Start pertama Grafana di volume kosong tidak langsung siap: ia menjalankan
  ratusan migrasi database dan mengunduh plugin bawaan. Di VM ini butuh
  belasan menit sebelum `/api/health` menjawab; start berikutnya cepat.
- Metrik per container di Docker Desktop butuh `DOCKER_SOCK=//var/run/docker.sock`
  di `.env`, karena socket-nya bukan `/var/run/docker.sock`. Tambahkan juga
  `--profile host` bila ingin metrik host dari VM Linux internal Docker Desktop.
- Dasbor dan aturan alert tidak perlu diimpor manual: keduanya dibaca dari
  folder `grafana/` dan `prometheus/` saat container start.

## Alert

Aturan di `prometheus/alerts.yml`: layanan mati (2 menit), respons di atas
2 detik (5 menit), HTTP 5xx (3 menit), 4xx berulang, CPU/memori/disk host
tinggi, dan container yang sering restart. Alert tampil di Prometheus pada
`/alerts` dan bisa ditampilkan di dasbor Grafana.

Tidak ada Alertmanager, jadi notifikasi belum dikirim ke email/chat. Bila
dibutuhkan, tambahkan service Alertmanager dan aturan penerima di stack ini.