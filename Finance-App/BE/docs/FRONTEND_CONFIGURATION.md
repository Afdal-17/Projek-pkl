# Dokumentasi Konfigurasi Frontend (Mobile & Web)

Panduan konfigurasi koneksi dan aturan integrasi frontend (Flutter & Vue.js) dengan backend Laravel Finance App.

---

## 1. Konfigurasi Base URL & Header Wajib

Setiap request dari frontend **wajib** mengarah ke base URL yang benar dan menyertakan header standar.

### 🌐 Base URL
* **Production / Remote (via ngrok HTTPS):** 
  `https://sinuous-fame-jazz.ngrok-free.dev/api`
* **Local Development (Backend di port 8003):** 
  `http://127.0.0.1:8003/api`

> ⚠️ **Catatan Penting untuk ngrok:** Jangan gunakan IP lokal (seperti `192.168.x.x` atau `10.x.x.x`) saat menghubungkan Google OAuth atau membagikan akses ke tim, karena Google OAuth dan kebijakan browser modern menolak *mixed content* / IP HTTP mentah. Selalu gunakan domain statis ngrok `https://sinuous-fame-jazz.ngrok-free.dev`.

### 📋 Header Wajib di Setiap Request
```http
Accept: application/json
Content-Type: application/json
Authorization: Bearer <sanctum_token>
```
*(Header `Authorization` hanya dikosongkan untuk endpoint publik seperti `/login`, `/register`, `/register/verify-otp`, `/register/resend-otp`, dan `/auth/google`).*
Semua endpoint forgot/reset password juga publik: jangan kirim Bearer token.
Untuk endpoint API JSON, tetap kirim `Accept: application/json` dan
`Content-Type: application/json`.

---

## 2. Aturan Penting Konversi Mata Currency (Penting untuk Tim Mobile/Web)

Backend Finance App **menyimpan seluruh data keuangan dalam USD** sebagai *base currency*. Default akun baru adalah USD; preferensi tampilan akun yang sudah ada tetap mengikuti pengaturan masing-masing.

1. **Backend Menangani Konversi Otomatis:**
   * Nilai uang yang dikirim ke endpoint penulisan dinyatakan dalam preferensi akun (`mata_uang` di tabel `user`, pilihannya: `IDR`, `USD`, `EUR`); backend mengonversinya ke USD sebelum menyimpan.
   * Field nominal API yang sudah ada tetap berisi angka dasar USD demi kompatibilitas. Response keuangan menambahkan objek seperti `amount_money`, `saldo_money`, `target_money`, atau `*_money`, dengan `base_amount`, `base_currency`, `display_amount`, `display_currency`, dan `rate`.
   * Gunakan `*_money.display_amount` dan `display_currency` untuk tampilan sesuai preferensi akun. Nilai display dibulatkan ke digit minor mata uang (IDR 0 desimal; USD/EUR 2 desimal).
2. **Aturan untuk Frontend (Flutter/Vue):**
   * Nilai dasar uang tersimpan dalam USD dengan presisi hingga 8 angka desimal.
   * Jangan menganggap field nominal lama sebagai mata uang tampilan. Gunakan pasangan `*_money` jika tersedia; jangan hardcode kurs.
   * `GET /api/currency/rates` tetap tersedia untuk informasi kurs (unit mata uang per 1 USD); response `*_money.rate` menunjukkan kurs yang digunakan untuk konversi item tersebut.
   * Format angka hasil konversi menggunakan kode mata uang yang dipilih pengguna.
   * Untuk mengganti mata uang akun, frontend cukup memanggil:
     `PATCH /api/account/currency` dengan body `{ "mata_uang": "USD" }` (pilihan: `IDR`, `USD`, `EUR`).

---

## 3. Daftar Endpoint Autentikasi Frontend

| Method | Endpoint | Deskripsi | Auth (Token) |
|---|---|---|---|
| `POST` | `/api/register` | Mendaftarkan akun baru via email (mengirim OTP) | Publik |
| `POST` | `/api/register/verify-otp` | Verifikasi 6 digit kode OTP (mengaktifkan akun & mengembalikan token) | Publik |
| `POST` | `/api/register/resend-otp` | Kirim ulang OTP registrasi (`user_id`) | Publik |
| `POST` | `/api/login` | Login dengan email/phone + password | Publik |
| `POST` | `/api/forgot-password` | Kirim OTP reset password ke email | Publik |
| `POST` | `/api/reset-password` | Ubah password menggunakan OTP email | Publik |
| `POST` | `/api/forgot-password/phone` | Minta OTP pemulihan lewat WhatsApp | Publik |
| `POST` | `/api/forgot-password/phone/verify` | Verifikasi OTP, menerima `reset_token` | Publik |
| `POST` | `/api/reset-password/phone` | Ubah password menggunakan `reset_token` | Publik |
| `PUT` | `/api/password` | Mengganti password akun (wajib login) | **Wajib Bearer Token** |
| `POST` | `/api/logout` | Logout (menghapus token Sanctum di database) | **Wajib Bearer Token** |

### Login Google tanpa penautan akun

Google account chooser dapat menampilkan akun Google di perangkat yang belum
terdaftar di Finance. Setelah pilihan dibuat, backend memeriksa ID token dan
mencari Google ID yang sudah terdaftar. `mode: "login"` tidak masuk ke akun lokal
hanya karena email Google sama; jika Google belum terdaftar di Finance, API
membalas `404`.

Jika email Google sudah dipakai akun Finance lain, `mode: "register"` membalas
`409` tanpa mengirim OTP atau menautkan akun. Minta pengguna masuk dengan metode
akun yang sudah ada. Endpoint link/relink umum dan auto-link berdasarkan email
tetap tidak tersedia. Penggantian Google hanya dimungkinkan dalam alur perubahan
email terverifikasi yang dijelaskan berikut. Google login/register tetap tersedia
untuk akun Google yang berdiri sendiri; jangan menggabungkan akun hanya
berdasarkan email dan jangan menyimpan token sebelum registrasi Google
menyelesaikan OTP.

Jika email akun Finance yang memiliki `google_id` diubah, setelah OTP pengguna
juga harus membuktikan kepemilikan Google baru. Sertakan `google_id_token` pada
request verifikasi email; email terverifikasi di token wajib sama dengan alamat
tujuan OTP. Backend mengganti Google ID lama, sehingga Google lama ditolak dan
Google baru tetap dapat login tanpa reset password. Akun lokal (`google_id`
kosong) tidak memerlukan token Google. Web Laravel maupun klien Vue/mobile API
harus menggunakan token Sanctum dari backend sebagai token sesi, bukan Google
ID token.

#### Urutan integrasi di frontend

1. Pastikan pengguna sudah login ke akun Finance yang emailnya akan diubah.
   Request verifikasi kontak tetap harus memakai session web atau Sanctum token
   milik akun tersebut.
2. Kirim email baru ke `PATCH /api/account` (atau `PATCH /account` untuk web).
   Pada response `202`, tampilkan tujuan OTP yang dimasking dan biarkan email
   lama tetap terlihat sebagai kontak aktif sampai verifikasi sukses.
3. Jika akun Finance memiliki `google_id`, buka Google Sign-In dan minta
   pengguna memilih akun yang alamatnya sama dengan email baru. Ambil hanya
   Google ID token; jangan mengirim email atau `sub` sebagai klaim terpisah.
4. Kirim `type`, `code`, dan `google_id_token` pada request verify. Untuk akun
   lokal, kirim hanya `type` dan `code`. Jangan meminta password baru untuk akun
   Google yang berhasil mengganti identitasnya.
5. Setelah `200`, ganti state profil dari response. Jika
   `google_sign_in_replaced: true`, tampilkan keberhasilan dan izinkan login
   berikutnya dengan Google baru. Jangan menganggap token Sanctum aktif berubah.

Jika email pada Google account yang dipilih tidak sama dengan tujuan OTP,
backend mengembalikan `422` dan menyimpan kontak/Google ID lama tanpa perubahan.
Tampilkan instruksi memilih akun Google yang benar; jangan otomatis meneruskan
ke Lupa Password. Jika Google ID baru sudah dipakai akun Finance lain, tolak
pergantian dan minta pengguna menyelesaikan konflik dengan akun tersebut.

**Pengambilan token per platform:**

- **Web:** gunakan Google Identity Services dengan Web Client ID yang sama
  dengan `GOOGLE_CLIENT_ID`; properti `credential` pada callback adalah Google
  ID token yang dikirim sebagai `google_id_token`. OAuth redirect Socialite
  `/auth/google` tetap untuk login biasa, bukan untuk mengganti identitas di
  akun yang sedang login.
- **Mobile:** ambil `idToken` dari hasil Google Sign-In menggunakan Web Client
  ID sebagai `serverClientId`. Kirim token hanya dalam request verify yang
  sedang mengganti email.
- Jangan memanggil `/api/auth/google` dengan `mode: "register"` sebagai cara
  menautkan akun baru. Jangan panggil endpoint link/relink yang sudah dihapus.
  Akun Google baru baru terikat setelah verify email+OTP berhasil.

**Status web di repository:** halaman akun Blade saat ini belum menyediakan
seluruh UI OTP dan Google Sign-In untuk memperoleh token pengganti. Kontrak di
atas mendeskripsikan request/response backend yang harus diimplementasikan
frontend; banner sukses bukan pengganti modal verifikasi yang lengkap.

### Reset password melalui web

`GET /forgot-password` menampilkan pilihan email dan nomor telepon. Akun lokal
yang memakai email menerima OTP melalui email; setelah mengirim form, browser
diarahkan ke `/reset-password/otp` untuk mengisi kode dan password baru.
Submit menggunakan session web dan CSRF. Jika email masih terikat ke akun Google,
backend mengarahkan browser ke `/auth/google`; akun tersebut tidak menerima OTP
reset. Setelah email akun Google diganti melalui verifikasi OTP dan Google ID
token baru, akun tersebut tetap menggunakan Google Sign-In; pengguna tidak perlu
membuat password lokal.

Untuk pemulihan nomor, form mengirim nomor telepon ke
`POST /forgot-password/phone`; OTP dikirim via WhatsApp jika nomor memenuhi
syarat. Kode dan password baru dikirim pada form `/reset-password/otp/phone`.
Route web ini tidak menggunakan prefix `/api` atau Bearer token.

---

Untuk registrasi dengan `phone`, body `/api/register` menerima field `phone`
dan dapat menerima `email` tambahan (opsional). Jika `phone` dikirim, OTP
verifikasi dikirim lewat WhatsApp meskipun email juga disertakan. Pastikan
nomor terdaftar pada WhatsApp dan Fonnte backend aktif. Verifikasi tetap
menggunakan `POST /api/register/verify-otp` dengan `user_id` dan `kode`.
Registrasi belum menghasilkan token sampai verifikasi sukses. Pesan OTP WhatsApp
dikirim dalam bahasa Inggris. Jika provider gagal atau Fonnte belum aktif untuk
registrasi telepon, API mengembalikan `503` dan akun tidak dibuat. OTP berlaku
10 menit, maksimal 5 percobaan. Verifikasi dibatasi 10 request/menit per IP;
endpoint kirim ulang dibatasi 10 request/menit per IP dan 6 kali/15 menit per akun.
Kirim ulang dengan `POST /api/register/resend-otp`, body
`{ "user_id": 12 }`; respons `503` berarti kode tidak berhasil dikirim.

### Pemulihan password email (API)

`POST /api/forgot-password` menerima `{ "email": "user@example.com" }`.
Akun lokal menerima OTP 6 digit melalui email; OTP berlaku 10 menit dan
maksimal 5 percobaan. Respons `200` generik juga diberikan untuk email yang
tidak terdaftar. Jika email terhubung ke akun Google, API membalas `409`
dengan `login_method: "google"` dan pesan untuk masuk menggunakan Google.
Jangan menyimpan atau mengharapkan kode OTP di response; backend hanya
mengirimkannya melalui email. Jika pengiriman gagal, API membalas `503`.
Request dan reset dibatasi 6 kali/menit per IP; request email juga dibatasi
satu kali per 60 detik per alamat.

Setelah OTP diterima, kirim:

```json
POST /api/reset-password
{
  "email": "user@example.com",
  "code": "481926",
  "password": "passwordBaru123",
  "password_confirmation": "passwordBaru123"
}
```

Kode salah/kedaluwarsa atau batas percobaan habis menghasilkan `422`.
Email tidak dikenal memberi response sukses generik tanpa mengirim kode.
Endpoint reset menerima password baru langsung saat OTP dikirim:
tidak ada endpoint verifikasi email OTP yang terpisah.

API ini publik; kirim `Accept: application/json` dan
`Content-Type: application/json`, tanpa header Sanctum.

### Pemulihan password nomor telepon (API)

Klien meminta OTP WhatsApp, memverifikasinya, lalu mengirim password baru.
Nomor Indonesia didukung dalam format `0812...`, `62812...`, atau `+62812...`.
Semua request ini publik dan memerlukan header `Accept: application/json` serta
`Content-Type: application/json`; jangan kirim token Sanctum.

1. `POST /api/forgot-password/phone` — body `{ "phone": "081234567890" }`.
   Respons `200` generik selalu sama, termasuk untuk nomor tidak terdaftar,
   akun Google, akun belum terverifikasi, atau pengiriman yang gagal. Karena itu,
   `200` bukan konfirmasi bahwa OTP benar-benar terkirim.
2. `POST /api/forgot-password/phone/verify` — body
   `{ "phone": "081234567890", "code": "481926" }`. OTP berlaku 10 menit,
   maksimal 5 percobaan. Sukses `200` mengembalikan `reset_token`; simpan hanya
   sementara dan jangan tulis ke log/penyimpanan persisten.
3. `POST /api/reset-password/phone` — body
   `{ "phone": "081234567890", "reset_token": "...", "password": "...", "password_confirmation": "..." }`.
   Token berlaku 10 menit dan hanya sekali pakai; sukses `200`.

Validasi/kode salah atau kedaluwarsa menghasilkan `422` dan detail `errors`;
rate limit IP menghasilkan `429` (minta pengguna menunggu sebelum mencoba
kembali). Pengiriman WhatsApp memerlukan `FONNTE_TOKEN` valid pada konfigurasi
BE. Jika respons request OTP `200` tetapi pesan tidak diterima, periksa log
`BE/storage/logs/laravel.log` dan koneksi/provider Fonnte.

Contoh pemanggilan terpisah dari event handler UI (OTP dan reset token hanya
disimpan sementara di state aplikasi):

```js
const BASE_URL = '<base-url-backend>/api';
const jsonHeaders = {
  Accept: 'application/json',
  'Content-Type': 'application/json',
};

async function requestPhonePasswordReset(phone) {
  const response = await fetch(`${BASE_URL}/forgot-password/phone`, {
    method: 'POST',
    headers: jsonHeaders,
    body: JSON.stringify({ phone }),
  });
  const data = await response.json();
  if (!response.ok) throw new Error(data.message);
  return data; // Pesan generik; lanjutkan UI meminta OTP dari WhatsApp.
}

async function verifyPhonePasswordReset(phone, code) {
  const response = await fetch(`${BASE_URL}/forgot-password/phone/verify`, {
    method: 'POST',
    headers: jsonHeaders,
    body: JSON.stringify({ phone, code }),
  });
  const data = await response.json();
  if (!response.ok) throw new Error(data.message);
  return data.reset_token; // Simpan sementara; jangan persist/log.
}

async function setPhonePassword(phone, resetToken, password) {
  const response = await fetch(`${BASE_URL}/reset-password/phone`, {
    method: 'POST',
    headers: jsonHeaders,
    body: JSON.stringify({
      phone,
      reset_token: resetToken,
      password,
      password_confirmation: password,
    }),
  });
  const data = await response.json();
  if (!response.ok) throw new Error(data.message);
  return data;
}
```

## 4. Integrasi perubahan email dan nomor telepon

### Aplikasi Vue.js dan Flutter yang memakai API

Semua request profil memakai token Sanctum. Kirim `Accept: application/json`,
`Content-Type: application/json`, dan `Authorization: Bearer <token>`.
Minta profil awal dengan `GET /api/account`; daftar tantangan yang masih aktif
ada di `pending_contact_verifications`. Alternatifnya, panggil
`GET /api/account/contact-verifications`, yang mengembalikan `{ "pending": [...] }`.

Kirim perubahan profil lewat `PATCH /api/account`, misalnya:

```json
{
  "name": "Nama Baru",
  "email": "baru@example.com",
  "phone": "081234567890",
  "location": "Jakarta",
  "currency": "IDR"
}
```

- `200` dengan `status: "profile-updated"`: perubahan profil biasa berhasil.
- `202` dengan `status: "verification_required"`: backend mengirim OTP ke
  kontak baru dan mengembalikan `type`, `destination_masked`, serta
  `expires_in_minutes`. Tampilkan input OTP untuk email atau nomor yang sesuai.
- Pada `202`, jangan anggap kontak baru sudah tersimpan. Kontak lama tetap aktif
  sampai OTP benar; perubahan kontak tidak boleh dilakukan bersamaan.
- Jika user memilih mengganti kontak dengan metode lain sebelum menyelesaikan
  OTP, tantangan sebelumnya dibatalkan. Jangan pernah mengharapkan kode OTP
  dikirim di response atau menyimpannya di aplikasi.

Verifikasi menggunakan `POST /api/account/contact-verifications/verify`:

```json
{ "type": "email", "code": "481926" }
```

Sukses `200` mengembalikan `status: "verified"` dan objek `contact` terbaru.
Untuk email yang benar-benar berubah pada akun Google, sertakan
`google_id_token` Google baru bersama OTP. Response memuat
`google_sign_in_replaced: true`; Google ID lama berhenti berlaku, Google ID baru
menjadi metode login akun, dan pengguna tidak perlu membuat password lokal.
Email pada token harus sama dengan email yang menunggu verifikasi. Perubahan
email akun lokal tidak memerlukan token Google; verifikasi ulang email yang sama
juga tidak mengganti Google ID.

Jangan menyimpan Google ID token ke secure storage sebagai token sesi dan jangan
mengirimkannya pada `Authorization: Bearer`. Token itu hanya digunakan sekali
untuk verifikasi identitas pengganti. Gunakan Sanctum token yang sudah aktif
untuk request verify dan untuk endpoint privat berikutnya.
Untuk mengulang pengiriman, kirim `POST /api/account/contact-verifications/resend`
dengan `{ "type": "email" }` atau `{ "type": "phone" }`. Untuk meminta OTP
secara eksplisit—misalnya verifikasi ulang nomor lama—gunakan
`POST /api/account/contact-verifications` dengan
`{ "type": "phone", "value": "081234567890" }`.

Tangani respons `422` sebagai validasi/kontak sudah dipakai atau kode salah,
`429` sebagai batas permintaan, `401` sebagai sesi/token yang perlu diperbarui,
dan `503` sebagai kegagalan pengiriman OTP. OTP email dikirim ke alamat baru;
OTP nomor telepon dikirim melalui WhatsApp ke nomor baru.

### Web Laravel yang memakai session

Halaman web berbasis session menggunakan route tanpa prefix `/api` dan tanpa
Bearer token. Gunakan session login dan kirim `X-CSRF-TOKEN` serta
`Accept: application/json` untuk request AJAX:

| Method | Route | Tujuan |
|---|---|---|
| `GET` | `/account` | Muat profil dan tantangan OTP aktif |
| `PATCH` | `/account` | Simpan profil; `202` berarti perlu OTP |
| `POST` | `/account/contact-verifications` | Minta OTP `{ "type": "email|phone", "value": "..." }` |
| `POST` | `/account/contact-verifications/resend` | Kirim ulang `{ "type": "email|phone" }` |
| `POST` | `/account/contact-verifications/verify` | Verifikasi `{ "type": "email|phone", "code": "..." }` |

Saat menerima `202`, tampilkan formulir OTP pada halaman akun dan jangan
menampilkan kontak baru sebagai terverifikasi. Setelah `200` dari endpoint
verifikasi, muat ulang profil agar kontak dan timestamp verifikasinya diperbarui.
Form HTML non-AJAX akan mengikuti redirect dan membaca status dari session.

## 5. Contoh Implementasi di Flutter (Mobile)

### Setup Base URL & Dio / HTTP Client
```dart
class ApiConfig {
  static const String baseUrl = 'https://sinuous-fame-jazz.ngrok-free.dev/api';
}

// Contoh header otomatis dengan token
Future<Map<String, String>> getHeaders() async {
  final prefs = await SharedPreferences.getInstance();
  final token = prefs.getString('token');
  return {
    'Accept': 'application/json',
    'Content-Type': 'application/json',
    if (token != null) 'Authorization': 'Bearer $token',
  };
}
```

### Contoh Alur Registrasi & OTP
```dart
// 1. Register
Future<int?> register(String nama, String email, String password) async {
  final response = await http.post(
    Uri.parse('${ApiConfig.baseUrl}/register'),
    headers: {'Accept': 'application/json', 'Content-Type': 'application/json'},
    body: jsonEncode({
      'nama': nama,
      'email': email,
      'password': password,
      'password_confirmation': password,
    }),
  );

  if (response.statusCode == 201) {
    final data = jsonDecode(response.body);
    return data['user_id'] as int; // Simpan user_id untuk verifikasi OTP
  }
  throw Exception(jsonDecode(response.body)['message'] ?? 'Gagal registrasi');
}

// 2. Verifikasi OTP
Future<void> verifyOtp(int userId, String kode) async {
  final response = await http.post(
    Uri.parse('${ApiConfig.baseUrl}/register/verify-otp'),
    headers: {'Accept': 'application/json', 'Content-Type': 'application/json'},
    body: jsonEncode({'user_id': userId, 'kode': kode}),
  );

  if (response.statusCode == 200) {
    final data = jsonDecode(response.body);
    final token = data['token'];
    
    // Simpan token ke SharedPreferences
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('token', token);
  } else {
    throw Exception(jsonDecode(response.body)['message'] ?? 'Kode OTP salah');
  }
}
```

---

## 6. Checklist Integrasi untuk Tim Frontend
- [ ] Memastikan base URL berakhiran `/api` dan menggunakan domain ngrok HTTPS.
- [ ] Memastikan header `Authorization: Bearer <token>` disertakan pada seluruh request privat.
- [ ] Tidak melakukan kalkulasi kurs manual di sisi client (frontend).
- [ ] Menggunakan endpoint `/api/register` → `/api/register/verify-otp`; token hanya disimpan setelah verifikasi sukses.
- [ ] Menyediakan pengiriman ulang OTP melalui `/api/register/resend-otp` dan menampilkan pesan error jika API membalas `503`.
- [ ] Menggunakan Web Client ID yang sama dengan backend sebagai Flutter `serverClientId`; kirim `id_token` dan `mode` ke `/api/auth/google` (bukan profil mentah).
- [ ] Login Google menyimpan hanya token Sanctum dari response sukses, bukan Google `id_token`.
- [ ] Jika login Google membalas `404`/`409`, jangan membuat sesi lokal atau memakai fallback token.
- [ ] Registrasi Google menyelesaikan OTP sebelum token Sanctum disimpan.
- [ ] Perubahan email/telepon menangani respons `202`, menampilkan OTP, dan
      hanya memperbarui tampilan kontak setelah verifikasi `200`.
- [ ] Untuk akun Google yang mengganti email, kirim `google_id_token` Google baru
      pada verifikasi OTP; pastikan response `google_sign_in_replaced: true` tidak
      diarahkan ke Lupa Password.
- [ ] Jika email pada Google token tidak cocok, tampilkan error `422` dan biarkan
      challenge OTP tetap dapat dicoba dengan token dari akun Google yang benar.
