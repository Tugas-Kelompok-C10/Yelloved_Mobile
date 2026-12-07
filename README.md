# Yelloved 🌱

```bash
⁠Proyek Tengah Semester — Mata Kuliah Pemrograman Berbasis Platform (PBP) 
Gasal 2026/2027
Kelas C
Tema: Sustainable Living (Slow Fashion & Conscious Shopping)
```

## Anggota Kelompok

| No. | Nama | NPM |
|:---:|---|:---:|
| 1 | Cindy Olivia Chai | 2506615753 |
| 2 | Muhammad Adib Islami | 2506657030 |
| 3 | Adyra Rachellyn Arkosand | 2506620620 |
| 4 | Baron Rashad Putrajani | 2506623351 |
| 5 | Rizky Dzaky Hamonangan Manihuruk | 2506657301 |

## Deskripsi Aplikasi

Yelloved merupakan platform jual beli dan pertukaran barang preloved yang ditujukan untuk mahasiswa Universitas Indonesia. Pengguna dapat mencari, menjual, bahkan memberikan barang yang masih layak pakai di sekitar lingkungan kampus UI. Yelloved juga menyediakan fitur wanted post untuk membantu pengguna menemukan barang yang sedang mereka butuhkan.

### Value Proposition Questions
- Siapa target pengguna aplikasi ini?
  Mahasiswa aktif Universitas Indonesia dan kampus sekitar Depok, khususnya anak kos dan mahasiswa yang baru wisuda atau pindah kos dan ingin melepas barang-barangnya, serta mahasiswa lain yang mencari barang kebutuhan kuliah/kos dengan harga terjangkau.

- Masalah apa yang mereka hadapi saat ini?
  Barang-barang kos, pakaian, dan alat kuliah yang masih layak pakai sering dibuang begitu saja saat wisuda atau pindah kos karena tidak ada wadah jual-beli yang terorganisir khusus lingkup UI. transaksi biasanya tersebar di story Instagram ataupun grup chat/Line/WhatsApp yang riwayatnya cepat tenggelam dan sulit dicari kembali.

- ⁠Bagaimana aplikasi ini menyelesaikan masalah tersebut?
  Yelloved menyediakan platform terpusat khusus mahasiswa UI dengan fitur Explore Items (pencarian & filter barang) dan Wanted Board (posting kebutuhan barang), sehingga barang preloved lebih mudah ditemukan dan dicocokkan dengan yang membutuhkan.

- Apa manfaat utama yang dirasakan pengguna?
  Penjual bisa melepas barang dengan cepat ke sesama mahasiswa UI tanpa mubazir, sedangkan pembeli hemat biaya dan tidak perlu beli barang baru — sekaligus mengurangi sampah tekstil dan barang kos yang terbuang.

- ⁠Kenapa pengguna akan memilih aplikasi ini dibanding alternatif lain?
  Yelloved fokus khusus pada komunitas UI sehingga transaksi lebih relevan dan dekat secara lokasi (mudah COD sekitar kampus/kos), serta punya fitur Wanted Board yang jarang dimiliki marketplace umum.

### Perbandingan dengan Aplikasi Serupa

| Aplikasi Pembanding | Kelebihan | Kekurangan | Perbedaan dengan Yelloved |
|---|---|---|---|
| Carousell | Basis pengguna besar & lintas kategori (fashion, gadget, perkakas, dll), ada fitur chat dan tawar-menawar harga, mendeteksi lokasi agar bisa COD dengan pengguna terdekat | Cakupan pengguna sangat luas dan umum (tidak spesifik komunitas kampus), sehingga pembeli/penjual bisa dari mana saja dan sulit dipastikan sesama mahasiswa UI | Yelloved membatasi lingkup ke mahasiswa UI saja sehingga lebih relevan, tepercaya, dan lokasinya benar-benar dekat (sekitar kampus/kos) |
| Preloved | Fokus khusus fashion secondhand, ada fitur pembayaran & pengiriman terintegrasi (QRIS, pelacakan paket) sehingga transaksi lebih aman | Hanya mencakup kategori fashion, tidak ada fitur untuk memposting kebutuhan (wanted) barang, dan tidak ada fitur untuk barang non-fashion seperti perlengkapan kos/buku kuliah | Yelloved mencakup barang preloved apa pun yang relevan untuk mahasiswa (bukan cuma fashion) dan punya fitur Wanted Board untuk mencari barang yang dibutuhkan |
| Facebook Marketplace | Basis pengguna besar, mudah diakses karena terintegrasi dengan akun Facebook | Tidak ada filter komunitas kampus, rawan penipuan karena penjual/pembeli acak dan lokasi tersebar luas | Yelloved membatasi lingkup ke mahasiswa UI saja sehingga lebih terpercaya dan lokasinya dekat |

### Tools
- Flutter
- ⁠Dart

## Daftar Modul

| Modul | Deskripsi | PIC |
|-------|-----------|-----|
| Account & Profile | Mengelola akun pengguna mulai dari registrasi, login, logout, hingga informasi profil. Pengguna dapat melengkapi profil dan melihat aktivitas mereka di platform, seperti barang yang pernah diposting, wanted post, serta transaksi yang telah diselesaikan. | Adib |
| Payment & Transaction |  Mengelola proses checkout, pembayaran, dan transaksi barang. Pengguna dapat membuat transaksi, melihat detail dan riwayat transaksi, memperbarui status pembayaran, serta membatalkan transaksi yang masih berjalan. | Dzaky |
| Items Management | Memungkinkan pengguna menawarkan barang yang sudah tidak digunakan tetapi masih layak pakai. Pengguna dapat membuat, mengubah, dan menghapus posting dengan memasukkan informasi barang, foto, kondisi, dan sebagainya. Pemilik juga dapat memperbarui status barang ketika sudah tidak tersedia. | Adyra |
| Wanted Board | Menyediakan ruang bagi pengguna yang sedang mencari barang tertentu untuk membuat wanted post. Pengguna dapat menjelaskan barang yang dibutuhkan dan informasi tambahan lainnya. Pengguna lain yang memiliki barang yang sesuai dapat memberikan penawaran terhadap wanted post tersebut. | Cindy |
| Chat | Percakapan pribadi antar pengguna untuk membahas barang, harga, dan lokasi pertemuan. Pengguna dapat mengirim, mengedit, dan menghapus pesan, melampirkan file/gambar, serta melihat preview percakapan dan badge pesan belum dibaca pada ikon chat di bottom navigation. Modul ini juga mendukung notifikasi push untuk pesan baru. | Cindy |
| Item Matching & Exchange | Menghubungkan pengguna yang memiliki barang dengan pengguna yang sedang membutuhkannya. Pengguna dapat mengajukan request terhadap suatu barang atau menawarkan barang sebagai respons terhadap wanted post. | Baron |

Setiap modul Django memiliki app sendiri: `account_profile`, `transactions`, `items`, `wanted_board`, `item_matching`, dan `chat`. App `home` menangani halaman utama proyek. Semua app terdaftar di `INSTALLED_APPS` pada `home/settings.py`.

Mobile App & Web App Integration

Yelloved dikembangkan dalam dua bagian, yaitu Web App sebagai backend utama dan Mobile App sebagai aplikasi frontend berbasis Flutter. Kedua aplikasi dirancang untuk saling terhubung melalui REST API.

## Arsitektur Integrasi

Integrasi Web App dan Mobile App menggunakan Django REST Framework (DRF) sebagai penyedia REST API.

- Web App (Backend)
Web App dibangun menggunakan Django dan bertanggung jawab atas pengelolaan data pengguna, barang, wanted post, serta transaksi. Backend memproses permintaan dari aplikasi dan berinteraksi dengan database.

- REST API
Django REST Framework digunakan untuk menyediakan akses data dari backend dalam format JSON. API menjadi perantara komunikasi antara Web App dan Mobile App.

- Mobile App (Frontend)
Mobile App dikembangkan menggunakan Flutter dan Dart. Aplikasi ini berfungsi sebagai antarmuka bagi pengguna untuk mengakses fitur-fitur Yelloved melalui perangkat mobile.

## Alur Komunikasi Web App dan Mobile App

Alur komunikasi antara kedua aplikasi dirancang sebagai berikut:
1. Pengguna membuka aplikasi Yelloved melalui Mobile App.
2. Mobile App mengirimkan HTTP request ke REST API pada Web App.
3. Django REST Framework menerima dan memproses request.
4. Backend mengambil data yang diminta dari database sesuai dengan hak akses pengguna
5. Backend mengirimkan respons dalam format JSON kepada Mobile App.
6. Flutter menerima respons dan mengolah data JSON menjadi objek menggunakan model Dart.
7. Data yang diterima ditampilkan pada antarmuka Mobile App.

## REST API Transaksi
Salah satu endpoint yang telah disediakan pada Web App adalah endpoint untuk mengambil daftar transaksi pengguna.

Method : GET
Endpoint: /transactions/api/
Deskripsi: Mengambil daftar transaksi milik pengguna yang sedang terautentikasi.

Endpoint tersebut menggunakan permission IsAuthenticated, sehingga hanya pengguna yang telah terautentikasi yang dapat mengakses data transaksi.

## Teknologi yang Digunakan

Web App (Backend)
- Django
- Django REST Framework

Mobile App (Frontend)
- Flutter
- Dart

Komunikasi Data
- HTTP Client menggunakan package http
- JSON sebagai format pertukaran data

## Setup dan Menjalankan Proyek
Pastikan perangkat telah memiliki:
- Python
- Django
- Flutter SDK
- Dart SDK
- Git
- Google Chrome (untuk menjalankan Flutter Web)

### Menjalankan aplikasi mobile dengan backend DRF

Modul Account & Profile memakai route berikut sebagai default:

- `POST /account/api/mobile/register/` dengan `username`, `password1`, dan `password2`.
- `POST /account/api/mobile/login/` dengan `username` dan `password`; respons mengembalikan token.
- `GET` dan `PATCH /account/api/mobile/profile/` memakai `Authorization: Token <token>`.
- Endpoint profil, foto profil, alamat, metode pembayaran, dan ganti password memakai prefix `/account/api/mobile/`.
- `POST /account/api/mobile/logout/` menghapus token pada server.
- Token login disimpan di sesi aplikasi dan dipakai bersama oleh Account & Profile serta Transactions. Sesi hilang saat aplikasi ditutup.
- Transactions memakai `GET /transactions/api/` dan mengirim token yang sama. Override path dengan `API_TRANSACTIONS_PATH` jika backend memakai URL berbeda.
- Kartu aktivitas di profil membuka halaman Items, Wanted Board, dan Transactions. Items dan Wanted Board saat ini masih berupa UI, belum mengambil data DRF.

Alamat default API adalah `https://muhammad-adib51-yelloved.pws.cs.ui.ac.id`, sesuai proyek PWS Yelloved milik Muhammad Adib. Jalankan Flutter seperti biasa untuk memakai URL tersebut:

```bash
flutter run
```

Untuk pengembangan lokal, install dependency dan jalankan backend dari folder Django:

```bash
pip install -r requirements.txt
python manage.py migrate
python manage.py runserver 0.0.0.0:8000
```

Lalu, untuk Android Emulator, jalankan Flutter dari folder mobile dengan alamat host emulator `10.0.2.2`:

```bash
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000
```

Untuk Flutter Web di komputer yang sama dengan Django, gunakan alamat backend lokal:

```bash
flutter run -d chrome --dart-define=API_BASE_URL=http://127.0.0.1:8000
```

Path default bisa dioverride jika URL backend berbeda:

```bash
flutter run \
  --dart-define=API_BASE_URL=http://10.0.2.2:8000 \
  --dart-define=API_REGISTER_PATH=/account/api/mobile/register/ \
  --dart-define=API_LOGIN_PATH=/account/api/mobile/login/ \
  --dart-define=API_PROFILE_PATH=/account/api/mobile/profile/ \
  --dart-define=API_LOGOUT_PATH=/account/api/mobile/logout/ \
  --dart-define=API_TRANSACTIONS_PATH=/transactions/api/
```

Endpoint Account & Profile dan daftar transaksi menggunakan token DRF. Backend lokal perlu meng-install dependency dan menjalankan migrasi token. Perubahan endpoint DRF juga perlu di-deploy ke website sebelum tersedia di URL publik. Token hanya disimpan selama aplikasi berjalan. Untuk Chrome/iOS atau perangkat fisik saat memakai backend lokal, gunakan URL backend yang dapat dijangkau platform tersebut.



## Sumber Dataset / Public API

- https://dummyjson.com/docs/auth
- https://dummyjson.com/users
- https://dummyjson.com/docs/products
- https://github.com/emsifa/api-wilayah-indonesia.git

## Roles

- User: Pengguna utama yang dapat mencari dan melihat barang, membuat posting barang untuk dijual atau diberikan, serta membuat wanted post untuk mencari barang yang dibutuhkan. User juga dapat melakukan request, menyelesaikan transaksi, dan memberikan rating atau review.
- Admin: Pengelola platform yang bertanggung jawab untuk memantau aktivitas pengguna dan mengelola konten, termasuk mengelola data barang, pengguna, serta menangani laporan atau pelanggaran pada platform.

## Links

- Deployment PWS: 
- Figma: https://www.figma.com/design/vX59epB4suKi9Hn0AvAlCm/Desktop?m=auto&t=lBfJytlKiMLzHr9P-6

## AI Disclosure

Disclosure ini menjelaskan bantuan AI pada pekerjaan proyek.

### Tools dan tujuan penggunaan

| Tool | Penggunaan dalam pekerjaan ini |
|---|---|
| OpenAI Codex / asisten AI | Membantu membaca repository, menjelaskan alur Django/JavaScript, menyusun dan mengubah kode, meninjau edge case, menulis tes, dan membantu commit terarah |
| Claude Design | Membantu membuat design hi-fi berdasarkan referensi design dan konteks yang diberikan |

### Strategi prompt


