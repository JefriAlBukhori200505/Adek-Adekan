# MOJEK

**Kelompok:** Adek Adekan

## Anggota Kelompok

| Nama | NIM |
|---|---|
| M.Imam Al Bukhori | 241401085 |
| Nabilah Putri Ayli | 241401091 |
| Jefri Al Bukhori | 241401142 |

## Tentang Aplikasi

**MOJEK** adalah aplikasi ojek online untuk mahasiswa yang dibuat dengan Flutter dan Firebase. Penumpang dapat memesan perjalanan di sekitar kampus dengan memilih titik jemput dan tujuan di peta. Driver dapat menerima pesanan dan menjalankan perjalanan. Semua data tersimpan di Firebase dan tersinkron secara realtime antar perangkat.

Aplikasi ini dirancang untuk kebutuhan mahasiswa: tarif terjangkau, diskon khusus mahasiswa, dan lokasi populer kampus yang bisa dipilih dengan cepat.

## Fitur

**Akun dan profil**
- Daftar dan masuk sebagai Penumpang atau Driver (Firebase Authentication)
- Sesi login tersimpan, dengan fitur keluar
- Edit profil: NIM, kampus, dan jurusan untuk penumpang; data motor, plat, dan SIM untuk driver
- Lokasi favorit (mis. kos, rumah)

**Penumpang**
- Pilih lokasi jemput dan tujuan lewat pencarian alamat, geser peta, GPS, lokasi kampus, atau favorit
- Tarif berdasarkan jarak, dengan dua layanan: Reguler dan Prioritas
- Diskon mahasiswa 10% bila NIM diisi
- Pilihan pembayaran tunai atau e-wallet (simulasi)
- Pantau perjalanan di peta dengan posisi driver yang bergerak menyusuri rute jalan, beserta perkiraan waktu tiba
- Chat dengan driver, batalkan pesanan sebelum dijemput, beri rating dan ulasan, riwayat perjalanan
- Tombol bantuan darurat untuk menyalin detail perjalanan

**Driver**
- Status online dan offline
- Daftar pesanan masuk secara realtime (pesanan Prioritas tampil lebih dulu)
- Terima atau tolak pesanan, lepas pesanan sebelum penumpang dijemput
- Jalankan perjalanan tahap demi tahap dengan peta dan rute
- Rekap pendapatan harian dan 7 hari terakhir

**Lainnya**
- Notifikasi di dalam aplikasi
- Asisten AI (Gemini lewat Firebase AI Logic) yang menjawab pertanyaan umum dan mengetahui status pesanan aktif pengguna. Bila AI tidak tersedia, aplikasi memakai jawaban otomatis berbasis kata kunci.

## Teknologi

| Bagian | Teknologi |
|---|---|
| Aplikasi | Flutter (Dart) |
| Autentikasi | Firebase Authentication (email dan kata sandi) |
| Database | Cloud Firestore (realtime) dengan Firestore Security Rules |
| AI | Firebase AI Logic (Gemini Developer API) dan Firebase App Check |
| Peta | `flutter_map` dengan OpenStreetMap |
| Pencarian alamat | Nominatim (OpenStreetMap) |
| Rute jalan | OSRM (berbasis OpenStreetMap) |
| Lokasi | `geolocator` |

## Struktur Data (Cloud Firestore)

| Koleksi | Isi |
|---|---|
| `users/{uid}` | Profil penumpang atau driver |
| `orders/{orderId}` | Pesanan beserta status dan progres perjalanan |
| `orders/{orderId}/messages/{id}` | Chat penumpang dan driver |
| `notifications/{id}` | Notifikasi per pengguna |

Aturan keamanan ada di file `firestore.rules`. Contohnya: hanya driver yang dapat menerima pesanan berstatus menunggu, dan penumpang hanya dapat membatalkan pesanannya sendiri sebelum dijemput.

## Struktur Kode (`lib/`)

```
core/       formatter, validator, hitung tarif, geo, lokasi kampus
models/     enum, place, user_profile, ride_order, chat_message, app_notification
services/   auth, profile, ride_order, chat, notification, location,
            geocoding, routing, trip_simulator, assistant, gemini_assistant
widgets/    komponen bersama (tombol, peta, kartu pesanan, dialog, dll.)
screens/    auth/, common/, passenger/, driver/
theme/      app_theme
```

## Cara Menjalankan

Prasyarat: Flutter SDK, perangkat Android atau emulator, dan koneksi internet.

```bash
flutter pub get
flutter run
```

Catatan:
- File konfigurasi Firebase `android/app/google-services.json` harus ada.
- Chatbot AI pada mode debug membutuhkan token debug App Check yang didaftarkan di Firebase Console (App Check, Manage debug tokens). Tanpa itu, chatbot memakai jawaban otomatis dasar.
- Pengujian: `flutter test`

## Keterbatasan

- Posisi driver di peta masih simulasi (bukan GPS driver sungguhan), tetapi tersinkron antar perangkat lewat Firestore.
- Pembayaran e-wallet hanya simulasi.
- Rute memakai server demo OSRM (profil mobil) dan pencarian alamat memakai server publik Nominatim, sehingga cocok untuk prototipe.
- Notifikasi hanya muncul di dalam aplikasi, bukan push notification di layar kunci.
- Satu email hanya dapat dipakai untuk satu peran (penumpang atau driver).
- Jawaban AI dapat keliru dan membutuhkan koneksi internet.

## Lisensi dan Atribusi

Proyek ini dibuat untuk keperluan tugas mata kuliah Pemrograman Mobile. Data peta dan pencarian alamat: © OpenStreetMap contributors.