# AturDana Mobile (Android — Local-First)

**AturDana Mobile** adalah aplikasi pencatatan & pengelolaan keuangan pribadi untuk **Android** yang berjalan **100% lokal (offline-first)** di perangkat Anda menggunakan **Flutter + SQLite**, tanpa ketergantungan server/VPS, tanpa login Google, dan biaya **Rp 0/bulan**.

Desain visual (warna brand **Orange `#F97316`**, latar krem hangat `#FFF7ED`, **Dark Mode**, serta font **Plus Jakarta Sans**) dan seluruh modul utamanya diselaraskan dengan **Website AturDana**.

---

## Unduh & Pasang (APK Release)

- **Rilis Terbaru:** [GitHub Releases](https://github.com/AtomNano/aturdana_mobile/releases/latest)
- Setelah terpasang di HP Android Anda, pembaruan versi berikutnya dapat langsung dilakukan dari dalam aplikasi melalui **In-App Self-Updater** (**Menu → Cek Pembaruan Aplikasi**).

---

## Fitur Utama

### 1. Dashboard & Analitik Visual
- **Switcher 4 Buku Kas:** `Semua` · `Pribadi` · `Bisnis` · `Kos/Titipan` + filter **Bulan & Tahun**.
- **4 Kartu KPI Utama:** *Uang Siap Pakai* / *Kekayaan Bersih* (+ tombol sembunyikan saldo & *Safe-to-Spend / Hari*), *Uang Masuk*, *Uang Keluar + Selisih*, serta *Total Aset* (+ saklar *Pisah Kos / Gabung Kos*).
- **Grafik Interaktif (`fl_chart`):** Grafik Batang **Tren Arus Kas 6 Bulan** dan Grafik Donut **Proporsi Pengeluaran per Kategori**.
- **Skor Kesehatan Keuangan (0–100, Level 1–5)** beserta rincian rumus 4 pilar secara transparan.

### 2. Arus Kas & Catat Transaksi Cepat (1-Ketuk)
- **Kategori 1-Tap Visual Icon Grid (4 Kolom)** dengan ikon warna-warni per kategori, pencarian cepat, urutan kategori terbaru dipakai, dan indikator sisa budget.
- **Dompet 1-Tap Visual Cards (2 Kolom)** untuk Pemasukan, Pengeluaran, Transfer antar rekening, dan preset **Tarik Tunai ATM** (+ preset biaya admin).
- **Template Transaksi Cepat (1-Ketuk)**, tombol nominal cepat (`+10rb` s/d `+500rb`), serta tanggal cepat (`Hari ini` / `Kemarin`).
- **Standar Input Rupiah AturDana:** Prefix `Rp`, format titik ribuan real-time (`1.500.000`), dan konfirmasi skala nominal (`Rp 1.500.000 (1,5 Juta)`).

### 3. Dompet, Peran Fungsi & Opname Cepat Berjejak
- Pemisahan peran dompet: **Siap Pakai (Operasional)**, **Tabungan Dingin**, **Buku Bisnis**, dan **Kos / Titipan**.
- Fitur **Saldo Ditahan (`held_balance`)** dan saklar pemisahan dana titipan dari total aset pribadi.
- **Opname Cepat Berjejak:** sesuaikan saldo aplikasi dengan saldo nyata (M-Banking/tunai) melalui transaksi penyesuaian otomatis agar riwayat tetap transparan dan akurat (ACID Ledger).

### 4. Budget Tracker, Jadwal Rutin, Target & Modul Lainnya
- **Budget Tracker:** plafon per kategori satuan, barometer *Unallocated Real Cash*, dan **Kalkulator Saran Gaji 50/30/20** (tanpa budget dummy otomatis).
- **Jadwal Rutin:** pengingat tagihan bulanan H-3 di Dashboard + tombol catat 1-klik.
- **Tabungan (Goal), Rencana Belanja (+ Realisasi Beli), & Pos Dana Darurat** (Barometer ketahanan bulan + *Sweep*).
- **Buku Bisnis / Side Hustle:** omset, biaya operasional, laba bersih, margin %, grafik 6 bulan, dan transaksi khusus bisnis.
- **Hutang & Piutang:** pencatatan kewajiban & tagihan beserta progres pelunasan.
- **Laporan Keuangan 7-Bagian:** lengkap dengan grafik, neraca dompet, progres target/hutang, ringkasan bisnis, dan **Ekspor CSV / Excel**.

### 5. Privasi, Keamanan & Backup Lokal
- **Akun Lokal + Opsional PIN 6 Digit** (di-hash SHA-256).
- **Backup & Restore JSON Lokal** dengan verifikasi checksum `SUM(balance)`.
- Skema SQLite dirancang **sync-ready** (`sync_uuid`, `initial_balance`, `updated_at`, `deleted_at`) untuk integrasi sinkronisasi server di tahap mendatang.

---

## Pengembangan & Rilis (Developer)

```powershell
# 1. Pasang dependensi
flutter pub get

# 2. Jalankan unit test (ACID Ledger, RupiahFormatter, Backup/Restore, Updater)
flutter test

# 3. Build APK Release (ditandatangani Release Keystore tetap)
flutter build apk --release

# 4. Publikasikan rilis otomatis ke GitHub Releases
node scripts/publish_github_release.js "Catatan pembaruan rilis..."
```

> **Catatan Keamanan:** File `android/key.properties` dan `android/app/*.jks` di-ignore oleh `.gitignore` agar kredensial signing APK tetap aman secara lokal.
