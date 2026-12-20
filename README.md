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
- **4 Kartu KPI Utama:** *Uang Siap Pakai* / *Kekayaan Bersih* (+ tombol sembunyikan saldo & *Safe-to-Spend / Hari*), *Uang Masuk* & *Uang Keluar* lengkap dengan **Badge Tren MoM % vs bulan lalu**, serta *Total Aset* (+ saklar *Pisah Kos / Gabung Kos*).
- **Aksi Cepat + Scan Struk:** `Keluar` · `Masuk` · `Tarik ATM` · **`Scan Struk`** (OCR offline via Kamera/Galeri).
- **Lonceng Notifikasi Lokal:** peringatan tagihan rutin jatuh tempo/H-3, pos budget >= 85%, dan hutang/piutang mendekati jatuh tempo.
- **Grafik Interaktif (`fl_chart`):** Grafik Batang **Tren Arus Kas 6 Bulan** dan Grafik Donut **Proporsi Pengeluaran per Kategori**.
- **Skor Kesehatan Keuangan (0–100, Level 1–5)** beserta rincian rumus 4 pilar secara transparan.

### 2. Arus Kas, Edit/Bulk Delete & Scan Struk Offline (ML Kit OCR)
- **Scan Struk Kamera/Galeri (100% Offline):** otomatis membaca nominal total, tanggal, dan nama merchant langsung di HP tanpa internet, lalu mengisi form untuk diperiksa pengguna sebelum disimpan.
- **Kategori 1-Tap Visual Icon Grid (4 Kolom)** dengan ikon warna-warni per kategori, pencarian cepat, urutan kategori terbaru dipakai, dan indikator sisa budget.
- **Dompet 1-Tap Visual Cards (2 Kolom)** untuk Pemasukan, Pengeluaran, Transfer antar rekening, dan preset **Tarik Tunai ATM** (+ preset biaya admin).
- **Edit Transaksi, Filter Bulan/Dompet, & Hapus Massal (Bulk Delete)** dengan perhitungan ulang saldo ACID yang akurat.
- **Template Transaksi Cepat (1-Ketuk)**, tombol nominal cepat (`+10rb` s/d `+500rb`), serta tanggal cepat (`Hari ini` / `Kemarin`).
- **Standar Input Rupiah AturDana:** Prefix `Rp`, format titik ribuan real-time (`1.500.000`), dan konfirmasi skala nominal (`Rp 1.500.000 (1,5 Juta)`).

### 3. Dompet, Detail Mutasi & Opname Cepat Berjejak
- Pemisahan peran dompet: **Siap Pakai (Operasional)**, **Tabungan Dingin**, **Buku Bisnis**, dan **Kos / Titipan**.
- **Detail Mutasi per Dompet:** ketuk dompet mana pun untuk melihat statistik masuk/keluar, breakdown kategori, dan buku besar khusus dompet tersebut.
- Fitur **Saldo Ditahan (`held_balance`)** dan saklar pemisahan dana titipan dari total aset pribadi.
- **Opname Cepat Berjejak:** sesuaikan saldo aplikasi dengan saldo nyata (M-Banking/tunai) melalui transaksi penyesuaian otomatis agar riwayat tetap transparan dan akurat (ACID Ledger).

### 4. Budget Tracker Pro, Buku Bisnis Pro & Modul Perencanaan Lengkap
- **Budget Tracker Pro:** filter bulan/tahun, plafon per kategori satuan, barometer *Unallocated Real Cash*, **Kunci/Buka Kunci Saldo Virtual**, **Transfer Limit antar Pos**, **One-Click Sweep** ke Target/Dana Darurat, detektor pengeluaran di luar pos budget, serta **Kalkulator Saran Gaji 50/30/20** (tanpa budget dummy otomatis).
- **Buku Bisnis / Side Hustle Pro:** omset, biaya operasional, laba bersih, margin %, perbandingan Pribadi vs Bisnis, grafik 6 bulan & donut kategori, serta **saklar pemetaan manual 1-klik** untuk menandai dompet/transaksi ke Buku Bisnis.
- **Tabungan (Goal), Rencana Belanja & Pos Dana Darurat Pro:** profil ketahanan 3/6/9/12 bulan, setor/tarik + opsi potong/masuk dompet, riwayat mutasi per target, rekomendasi nabung bulanan, simulasi beli, dan tab Aktif/Selesai.
- **Hutang & Piutang Pro (3 Tab):** Ringkasan + **Analisis Umur Piutang (*Aging*: 0–30, 31–60, 61–90, >90 hari)**, jatuh tempo, riwayat cicilan & batal (*void*), serta opsi potong/masuk saldo dompet.
- **Master Sumber Pemasukan & Daftar Relasi/Kontak** + **Jadwal Rutin** (Edit, Jeda/Aktifkan, Catat 1-klik).
- **Laporan Keuangan 7-Bagian:** lengkap dengan tren MoM %, grafik, neraca dompet, progres target/hutang, ringkasan bisnis, daftar transaksi periode, **Ekspor PDF 7-Bagian Offline**, dan **Ekspor CSV / Excel**.

### 5. Privasi, Keamanan & Backup Lokal
- **Profil Lokal, Opsional PIN 6 Digit (SHA-256) & Reset Data Aman (2 langkah).**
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
