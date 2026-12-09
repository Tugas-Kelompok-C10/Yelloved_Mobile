# Yelloved 🌱

Proyek Tengah Semester mata kuliah Pemrograman Berbasis Platform (PBP), kelas C,
semester gasal 2026/2027. Tema: **Sustainable Living (Slow Fashion & Conscious Shopping)**.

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
| Chat | Percakapan pribadi antar pengguna untuk membahas barang, harga, dan lokasi pertemuan. Pengguna dapat mengirim, mengedit, dan menghapus pesan, melampirkan file/gambar, serta melihat preview percakapan dan indikator pesan belum dibaca. | Cindy |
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
Prasyarat: Flutter SDK dan Android SDK/emulator untuk Android, atau Chrome
untuk Flutter Web. Periksa instalasi dan perangkat yang tersedia:

```powershell
flutter doctor
flutter devices
```

### Menjalankan dengan backend PWS

Alamat default API pada `lib/core/api_config.dart` adalah
`https://cindy-olivia-yelloved.pws.cs.ui.ac.id`. Dari folder `yelloved_mobile`:

```powershell
flutter pub get
flutter run
```

Pilih perangkat dengan `flutter run -d <device-id>` bila ada beberapa perangkat.
Koneksi internet dan deployment backend yang aktif diperlukan untuk membaca
atau mengirim data baru.

### Menjalankan dengan backend Django lokal

Clone [repository Django Yelloved](https://github.com/Tugas-Kelompok-C10/Yelloved)
dan ikuti instruksi `.env`, instalasi dependency, serta migrasi pada README
backend. Setelah itu, jalankan Django dari folder `Yelloved`:

```powershell
python manage.py migrate
python manage.py runserver 0.0.0.0:8000
```

Lalu, untuk Android Emulator, jalankan Flutter dari folder mobile dengan alamat host emulator `10.0.2.2`:

```powershell
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000
```

Untuk Flutter Web di komputer yang sama dengan Django, gunakan alamat backend lokal:

```powershell
flutter run -d chrome --dart-define=API_BASE_URL=http://127.0.0.1:8000
```

Perangkat fisik harus memakai alamat backend yang dapat dijangkau dari jaringan
perangkat itu. Endpoint autentikasi memerlukan migrasi `authtoken` di Django.
Flutter menggunakan `POST /account/api/login/` untuk login dan
`POST /wanted-post/api/auth/logout/` untuk logout. Endpoint profil, alamat,
metode pembayaran, dan ganti password berada di `/account/api/mobile/` serta
terdaftar pada `account_profile/urls.py`. Jika path backend berbeda, sesuaikan
`API_LOGIN_PATH`, `API_LOGOUT_PATH`, dan path lain yang didukung klien API.

### Menjalankan tes

```powershell
flutter analyze
flutter test
```

Tes Flutter berada di `test/`, termasuk tes API dan widget untuk Wanted Board,
Chat, akun, pencarian, item, dan navigasi.

## Sumber Dataset / Public API

Aplikasi Flutter membaca data pengguna, item, transaksi, chat, dan wanted post
melalui REST API Django Yelloved. Wanted post berasal dari data yang dibuat
pengguna di backend, bukan dari daftar hardcoded di aplikasi mobile.

Backend dapat mengimpor contoh item dari
[DummyJSON Products](https://dummyjson.com/docs/products) melalui perintah
`import_dummyjson_items`; aplikasi mobile tetap membacanya melalui API Django.
[DummyJSON Auth](https://dummyjson.com/docs/auth) dan
[Users](https://dummyjson.com/users) tercatat sebagai sumber data/demo pada
README backend. [API Wilayah Indonesia](https://github.com/emsifa/api-wilayah-indonesia)
digunakan pada alur wilayah checkout web. Flutter tidak memanggil layanan
publik tersebut secara langsung.

## Roles

- User: Pengguna utama yang dapat mencari dan melihat barang, membuat posting barang untuk dijual atau diberikan, serta membuat wanted post untuk mencari barang yang dibutuhkan. User juga dapat melakukan request, menyelesaikan transaksi, dan memberikan rating atau review.
- Admin: Pengelola platform yang bertanggung jawab untuk memantau aktivitas pengguna dan mengelola konten, termasuk mengelola data barang, pengguna, serta menangani laporan atau pelanggaran pada platform.

## Links

- [Deployment web dan API di PWS](https://cindy-olivia-yelloved.pws.cs.ui.ac.id/)
- [Repository backend Django](https://github.com/Tugas-Kelompok-C10/Yelloved)
- [Figma](https://www.figma.com/design/vX59epB4suKi9Hn0AvAlCm/Desktop?m=auto&t=lBfJytlKiMLzHr9P-6)

## AI Disclosure [CINDY]

Bagian ini mencatat bantuan AI pada pengembangan modul Wanted Board dan Chat
di aplikasi Flutter, termasuk desain dan dokumentasi yang dikerjakan Cindy.
Hasil AI ditinjau oleh pengembang dan diverifikasi melalui tes serta pemeriksaan UI.

### Tools dan tujuan penggunaan

| Tool | Tujuan penggunaan |
|---|---|
| OpenAI Codex | Membantu menelusuri kode Flutter dan kontrak REST API, mengubah widget dan validasi, menulis tes, serta memeriksa perubahan Git. |
| Claude Design | Membantu membuat rancangan visual hi-fi dari referensi dan kebutuhan UI yang diberikan. |
| Image generation di Codex | Membuat aset launcher icon persegi berdasarkan logo proyek; hasilnya diperiksa kembali pada ukuran ikon Android. |

### Strategi prompt Flutter

Pekerjaan dipecah menjadi perubahan kecil dengan batas modul yang eksplisit.

1. **Tetapkan konteks:** periksa model Dart, klien API, pengelolaan state, widget, dan navigasi sebelum menyimpulkan penyebab masalah; cocokkan path dengan route backend.
2. **Tetapkan batas:** hanya ubah modul yang diminta, gunakan tema dan widget bersama, pertahankan desain Wanted Board yang sudah disetujui, dan sesuaikan layout untuk layar ponsel serta tablet.
3. **Minta alur konkret:** misalnya pencarian dengan debounce, filter bersama pagination, kartu Wanted membuka halaman detail, dan tombol “I have it!” membuka form penawaran.
4. **Minta kasus negatif:** pengguna belum login, respons 401/403/404, koneksi putus dan cache offline, input tidak valid, kiriman ganda, serta form yang tertutup keyboard.
5. **Verifikasi dan koreksi:** jalankan tes yang relevan dan `flutter analyze`, baca error aktual, bandingkan hasil dengan screenshot/emulator, lalu review diff dan commit sesuai konteks perubahan.

### Keterbatasan AI pada Flutter dan koreksi manual

| Masalah yang ditemukan | Koreksi dan pemeriksaan |
|---|---|
| Layout awal Wanted Board/detail pernah tidak sesuai referensi atau menampilkan halaman kosong. | Navigasi, susunan widget, ukuran kartu, dan perilaku scroll diperiksa pada emulator/screenshot lalu direvisi. |
| Asumsi AI tentang endpoint atau status deployment dapat keliru. | Path autentikasi dan profil dibandingkan dengan route backend; kegagalan API dibedakan dari data kosong dan cache lokal. |
| Aset launcher yang dihasilkan pertama kali tampak terdistorsi dan kurang kontras. | Aset direvisi menjadi kanvas persegi, logo dipusatkan, dan ikon Android digenerate ulang serta dilihat pada ukuran kecil. |
| Perintah Flutter dapat mengubah file registrant platform secara otomatis tanpa perubahan logika. | Diff diperiksa dan hanya file yang terkait pekerjaan dimasukkan ke commit. |

## AI Disclosure [ADYRA]

Bagian ini mencatat bantuan AI pada pengembangan modul Items Managemen, Homepage & Checkout page di aplikasi Flutter, termasuk desain dan dokumentasi yang dikerjakan Adyra. Hasil AI terntunya ditinjau oleh developer dan diverifikasi melalui tes serta pemeriksaan design aplikasi.

### Tools dan tujuan penggunaan

| Tool | Tujuan penggunaan |
|---|---|
| OpenAI Codex | Membantu menelusuri kode Flutter dan kontrak REST API, mengubah widget dan validasi, menulis tes, serta memeriksa perubahan Git. |
| Claude Design | Membantu membuat rancangan visual hi-fi dari referensi dan kebutuhan UI yang diberikan. |
| Image generation di Codex | Membuat aset launcher icon persegi berdasarkan logo proyek; hasilnya diperiksa kembali pada ukuran ikon Android. |

### Strategi prompt Flutter

Pekerjaan dipecah menjadi perubahan kecil dengan batas modul yang eksplisit.

1. **Tetapkan konteks:** periksa model Dart, klien API, pengelolaan state, widget, dan navigasi sebelum menyimpulkan penyebab masalah; cocokkan path dengan route backend.
2. **Tetapkan batas:** hanya ubah modul yang diminta, gunakan tema dan widget bersama, pertahankan desain Wanted Board yang sudah disetujui, dan sesuaikan layout untuk layar ponsel serta tablet.
3. **Minta alur konkret:** misalnya pencarian dengan debounce, filter bersama pagination, kartu Wanted membuka halaman detail, dan tombol “I have it!” membuka form penawaran.
4. **Minta kasus negatif:** pengguna belum login, respons 401/403/404, koneksi putus dan cache offline, input tidak valid, kiriman ganda, serta form yang tertutup keyboard.
5. **Verifikasi dan koreksi:** jalankan tes yang relevan dan `flutter analyze`, baca error aktual, bandingkan hasil dengan screenshot/emulator, lalu review diff dan commit sesuai konteks perubahan.

### Keterbatasan AI pada Flutter dan koreksi manual

| Masalah yang ditemukan | Koreksi dan pemeriksaan |
|---|---|
| Layout awal Wanted Board/detail pernah tidak sesuai referensi atau menampilkan halaman kosong. | Navigasi, susunan widget, ukuran kartu, dan perilaku scroll diperiksa pada emulator/screenshot lalu direvisi. |
| Asumsi AI tentang endpoint atau status deployment dapat keliru. | Path autentikasi dan profil dibandingkan dengan route backend; kegagalan API dibedakan dari data kosong dan cache lokal. |
| Aset launcher yang dihasilkan pertama kali tampak terdistorsi dan kurang kontras. | Aset direvisi menjadi kanvas persegi, logo dipusatkan, dan ikon Android digenerate ulang serta dilihat pada ukuran kecil. |
| Perintah Flutter dapat mengubah file registrant platform secara otomatis tanpa perubahan logika. | Diff diperiksa dan hanya file yang terkait pekerjaan dimasukkan ke commit. |
