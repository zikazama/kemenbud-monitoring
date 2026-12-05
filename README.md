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
| `node-exporter` | 9100 | CPU, memori, disk, jaringan host + metrik container |
| `docker-stats` | - | Menulis CPU/memori per container lewat Docker CLI |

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

## Alert

Aturan di `prometheus/alerts.yml`: layanan mati (2 menit), respons di atas
2 detik (5 menit), HTTP 5xx (3 menit), 4xx berulang, CPU/memori/disk host
tinggi, dan container yang sering restart. Alert tampil di Prometheus pada
`/alerts` dan bisa ditampilkan di dasbor Grafana.

Tidak ada Alertmanager, jadi notifikasi belum dikirim ke email/chat. Bila
dibutuhkan, tambahkan service Alertmanager dan aturan penerima di stack ini.