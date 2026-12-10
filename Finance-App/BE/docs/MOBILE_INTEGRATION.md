# 📱 Dokumentasi Integrasi Mobile (Flutter) → Backend Laravel

> **Untuk:** Developer Mobile
> **Versi dokumen:** 2026-11-18
> **Jumlah endpoint API:** 51 route (`php artisan route:list --path=api`)
> **Autentikasi:** Laravel Sanctum (Bearer Token)

---

## Daftar Isi

1. [Ringkasan & Base URL](#1-ringkasan--base-url)
2. [Header Wajib](#2-header-wajib)
3. [Autentikasi](#3-autentikasi)
4. [Troubleshooting 401](#4-troubleshooting-401--baca-ini-dulu)
5. [Daftar Seluruh Endpoint](#5-daftar-seluruh-endpoint)
6. [Detail Endpoint per Modul](#6-detail-endpoint-per-modul)
7. [Aturan Validasi Penting](#7-aturan-validasi-penting)
8. [Kode Contoh Flutter](#8-kode-contoh-flutter)
9. [Akun Demo](#9-akun-demo)
10. [Checklist Integrasi](#10-checklist-integrasi)

---

## 1. Ringkasan & Base URL

### Base URL

| Kondisi | Base URL |
|---|---|
| **Development lokal (server di mesin sendiri)** | `http://127.0.0.1:8003/api` |
| **Development lokal (dari emulator Android)** | `http://10.0.2.2:8003/api` |
| **Diakses dari HP/PC lain (LAN)** | `http://<IP-PEMILIK-PC>:8003/api` |
| **Jarak jauh via ngrok (REKOMENDASI)** | `https://sinuous-fame-jazz.ngrok-free.dev/api` |

> ⚠️ **Base URL HARUS diakhiri `/api`.** Tanpa `/api`, request jatuh ke route web dan mengembalikan HTML / redirect / error **419**.

> 💡 **Gunakan ngrok** untuk pengembangan. Domain ngrok statis (tidak berubah tiap restart) dan sudah HTTPS sehingga aman untuk Google Sign-In.

### Cara Menjalankan Backend

```bash
cd BE
php artisan serve --port=8003
```

> ⚠️ **JANGAN jalankan `npm run dev` di folder `BE`** selama mobile terhubung. Perintah itu membuat file `public/hot`, sehingga asset diarahkan ke Vite dev server loopback (`[::1]:5173`) dan halaman web jadi rusak. Gunakan `npm run build` bila perlu rebuild aset.

---

## 2. Header Wajib

### Untuk SEMUA request

```http
Accept: application/json
Content-Type: application/json
```

`Accept: application/json` **wajib**. Tanpa header ini, endpoint auth akan mengembalikan redirect HTML (bukan JSON), dan parsing response di Flutter gagal.

### Untuk endpoint yang dilindungi

```http
Authorization: Bearer <token>
```

Format **harus persis**: kata `Bearer`, **satu spasi**, lalu token.
Jangan kirim header ini pada endpoint publik autentikasi dan pemulihan password,
termasuk `/api/login`, `/api/register`, `/api/auth/google`,
`/api/forgot-password*`, dan `/api/reset-password*`.

`GOOGLE_CLIENT_SECRET` dan `FONNTE_TOKEN` hanya digunakan oleh backend; jangan
menanamnya di aplikasi mobile. Jika kredensial pernah dibagikan, cabut/ganti di
dashboard provider dan perbarui `.env` backend. Jangan bagikan nilai pengganti.
Panduan rotasi ada di `docs/DEPLOYMENT.md`.

| ❌ Salah | ✅ Benar |
|---|---|
| `Token: <token>` | `Bearer <token>` |
| `token: <token>` | `Bearer <token>` |
| `X-Auth-Token: <token>` | `Bearer <token>` |
| `Bearer<token>` (tanpa spasi) | `Bearer <token>` |

---

## 3. Autentikasi & Registrasi

Ada **3 jalur autentikasi**, semuanya menghasilkan Sanctum token.

### 3a. Registrasi Akun Baru via Email (dengan OTP)

```http
POST /api/register
Content-Type: application/json
Accept: application/json

{
  "nama": "Afdal",
  "email": "afdal@example.com",
  "password": "password123",
  "password_confirmation": "password123"
}
```

**Sukses → 201 Created** (Kode OTP dikirim ke email)

```json
{
  "message": "Registrasi berhasil. Kode OTP telah dikirim ke email Anda.",
  "user_id": 12,
  "email": "afdal@example.com"
}
```

---

### 3b. Registrasi Akun Baru via Nomor Telepon (dengan OTP WhatsApp)

```http
POST /api/register
Content-Type: application/json
Accept: application/json

{
  "nama": "Sari",
  "phone": "081234567890",
  "email": "sari@example.com",
  "password": "password123"
}
```

`email` bersifat opsional. Jika `phone` dikirim, BE mengirim OTP verifikasi
melalui WhatsApp/Fonnte, termasuk ketika email opsional juga diberikan.
Nomor perlu dapat menerima WhatsApp dan `FONNTE_TOKEN` backend harus valid.
Respons → `201 Created` berisi `user_id` dan `nomor_telepon`; pengguna kemudian
memasukkan OTP enam digit pada endpoint verifikasi berikut. Jika Fonnte belum
dikonfigurasi atau pengiriman WhatsApp gagal, API membalas `503` dan akun tidak
dibuat. Pesan OTP WhatsApp dikirim dalam bahasa Inggris.

---

### 3c. Verifikasi Kode OTP Registrasi

```http
POST /api/register/verify-otp
Content-Type: application/json
Accept: application/json

{
  "user_id": 12,
  "kode": "481926"
}
```

**Sukses → 200 OK** (Akun aktif & langsung mendapat token login)

```json
{
  "message": "Verifikasi OTP berhasil. Akun Anda aktif.",
  "token": "26|abcdef...",
  "user": {
    "id_user": 12,
    "nama": "Afdal",
    "email": "afdal@example.com",
    "email_verified_at": "2026-11-09T05:00:00.000000Z"
  }
}
```

Jika kode belum diterima, kirim ulang menggunakan `POST /api/register/resend-otp`
dengan body `{ "user_id": 12 }`. Endpoint dibatasi per akun dan per IP. Jika
provider email/WhatsApp gagal atau WhatsApp belum dikonfigurasi, registrasi atau
pengiriman ulang mengembalikan `503`; klien tidak boleh menganggap OTP terkirim.
Registrasi email/password yang gagal mengirim OTP tidak menyimpan akun. Pada
registrasi Google, akun pending tetap tersimpan; respons `503` menyertakan
`user_id` agar OTP dapat diminta ulang. OTP berlaku 10 menit dan maksimal 5 percobaan;
endpoint verifikasi maksimal 10 request/menit per IP, sementara kirim ulang maksimal 10
request/menit per IP dan 6 kali/15 menit per akun. Jangan menyimpan token sampai
endpoint verifikasi membalas `200`.

---

### 3d. Login Email & Password

```http
POST /api/login
Content-Type: application/json
Accept: application/json

{
  "email": "user@finance.test",
  "password": "password"
}
```

**Sukses → 200**

```json
{
  "message": "Login berhasil",
  "token": "25|IMGn73KN3y67ap1t4U1NqCFMKaPGG4lIvbIcw81Beecf5d5e",
  "user": {
    "id_user": 3,
    "nama": "User",
    "email": "user@finance.test",
    "role": "user",
    "mata_uang": "IDR",
    "...": "field lain"
  }
}
```

**Gagal → 422**

```json
{
  "message": "These credentials do not match our records.",
  "errors": { "email": ["These credentials do not match our records."] }
}
```

**Akun belum diverifikasi OTP / Admin → 422**

```json
{
  "message": "Akun Anda belum diverifikasi. Silakan masukkan kode OTP yang dikirim ke email Anda.",
  "errors": { "email": ["Akun Anda belum diverifikasi..."] }
}
```

**Akun dibanned → 422**

```json
{
  "message": "Akun Anda ditangguhkan: <alasan>",
  "errors": { "email": ["Akun Anda ditangguhkan: <alasan>"] }
}
```

---

### 3e. Login / Register Google (untuk tombol *Sign in with Google* native)

Atur `serverClientId` Flutter menggunakan **Web Client ID** dari Google Cloud
Project yang sama dengan OAuth Client Android. Web Client ID tersebut juga menjadi
nilai `GOOGLE_CLIENT_ID` backend. Jangan mengirim Android Client ID sebagai
`serverClientId`.

Google ID token hanya bukti untuk request login ke backend, bukan token aplikasi.
Setelah response login `200`, simpan `token` Sanctum dari backend dan gunakan
token itu sebagai `Authorization: Bearer` untuk API privat. Jangan memakai Google
ID token atau fallback offline sebagai sesi backend.

```http
POST /api/auth/google
Content-Type: application/json
Accept: application/json

{
  "id_token": "<Google ID token>",
  "mode": "login"
}
```

**Field:**

| Field | Wajib | Keterangan |
|---|---|---|
| `id_token` | ✅ | ID token Google yang diperoleh dari proses Sign-In Flutter |
| `mode` | ✅ | `login` (halaman Login) atau `register` (halaman Sign Up) |

Backend memverifikasi tanda tangan token, issuer, audience, masa berlaku, dan
status verifikasi email. Identitas dan profil diambil dari klaim token; field
`email`, `google_id`, `nama`, atau `avatar_path` yang dikirim terpisah tidak
dipakai sebagai bukti identitas.

**Perilaku `mode`:**

| `mode` | Akun belum ada di DB | Akun sudah ada |
|---|---|---|
| `login` | **404** jika Google ID belum terdaftar, meskipun email token sama dengan akun lokal | Google ID yang sama dan akun aktif → 200 + token |
| `register` | Jika Google ID belum terdaftar dan email belum dipakai, akun dibuat pending; OTP → 201 (`user_id`, `email`) | Google ID yang sama → 200 + token |

Backend tidak mencari atau menautkan akun berdasarkan kesamaan email saat login.
Jika email Google sudah digunakan akun Finance lain, `mode: "register"`
membalas **409** tanpa membuat akun atau mengirim OTP. Pengguna harus login
dengan metode akun yang sudah ada. Penautan dan penggantian akun Google
dinonaktifkan; akun Google mandiri yang sudah terdaftar tetap dapat login.
Akun yang belum
menyelesaikan OTP registrasi membalas **409** dengan `user_id` dan `email`;
lanjutkan melalui endpoint verifikasi atau kirim ulang OTP.

Jika email akun Finance yang memiliki `google_id` diganti, sertakan Google ID
token akun baru saat memverifikasi OTP. Backend mensyaratkan email pada token
Google terverifikasi sama dengan email tujuan OTP dan mengganti `google_id`
secara atomik. Google lama kemudian membalas `404`; Google baru dapat login
langsung tanpa Lupa Password. Response sukses memuat
`google_sign_in_replaced: true`. Untuk akun lokal yang tidak memiliki
`google_id`, token Google tidak diperlukan. Perubahan nomor telepon atau
verifikasi ulang email yang sama tidak mengganti Google ID.

```json
POST /api/account/contact-verifications/verify
{
  "type": "email",
  "code": "481926",
  "google_id_token": "<ID token Google baru>"
}
```

Jangan memakai `google_id_token` sebagai token sesi; gunakan token Sanctum yang
sudah dimiliki klien untuk request terproteksi.

#### Status implementasi Flutter di repository

Dokumentasi ini menjelaskan kontrak backend yang harus dipakai. Implementasi
[`AuthService`](../../Mobile/lib/services/auth_service.dart) saat ini masih
menyimpan Google ID token secara lokal dan belum menukarnya melalui
`POST /api/auth/google`. Karena itu, penolakan backend (termasuk setelah email
Finance diganti) belum ditegakkan oleh alur login Google mobile. Sebelum
mengandalkan alur tersebut untuk autentikasi, integrasikan request backend dan
simpan hanya token Sanctum yang dikembalikan. Jangan anggap fallback token
offline sebagai login backend.

**Sukses → 200**

```json
{
  "message": "Login Google berhasil",
  "token": "20|Lz1kq3MG7ZFZPXygyeEM5OvrVTh1V9lcE6jOpZ793cef5c10",
  "user": {
    "id_user": 8,
    "nama": "Nama User",
    "email": "user@gmail.com",
    "google_id": "1029384756...",
    "role": "user",
    "status": true,
    "email_verified_at": "2026-11-09T03:44:06.000000Z",
    "avatar_path": "https://lh3.googleusercontent.com/...",
    "mata_uang": "IDR"
  }
}
```

**Registrasi baru → 201**

```json
{
  "message": "Registrasi berhasil. Kode verifikasi telah dikirim ke email Anda.",
  "user_id": 8,
  "email": "user@gmail.com"
}
```

Setelah OTP terverifikasi melalui `POST /api/register/verify-otp`, pengguna dapat
masuk kembali dengan `mode: "login"`. Jika pengiriman OTP gagal, API membalas
**503** dengan `user_id`; akun pending tetap tersimpan dan kode dapat diminta
kembali melalui `POST /api/register/resend-otp`.

**Respons lain:**

| Status | Arti |
|---|---|
| 401 | ID token tidak valid atau kedaluwarsa |
| 403 | Akun diblokir atau tidak aktif |
| 404 | Google ID belum terdaftar dalam mode `login`, termasuk jika emailnya cocok dengan akun lokal |
| 409 | Email sudah dipakai akun lain saat `register`, atau verifikasi OTP belum selesai |
| 422 | Request tidak valid, termasuk `id_token` atau `mode` yang hilang |
| 503 | Kunci Google atau layanan verifikasi/OTP sementara tidak tersedia |
| 429 | Batas request tercapai (maksimal 10 request per menit per IP) |

**Akun dibanned → 403**

```json
{ "message": "Akun Anda ditangguhkan: <alasan>" }
```

**Akun non-aktif → 403**

```json
{ "message": "Akun Anda sedang tidak aktif. Silakan hubungi admin." }
```

---

### 3f. Simpan & Pakai Token

```
Login sukses
   │
   ├──► simpan token (SharedPreferences / flutter_secure_storage)
   │
   └──► setiap request berikutnya:
          Authorization: Bearer <token>
   │
   ├── 200       → login sukses, simpan token
   ├── 201       → registrasi pending, lanjut OTP; jangan simpan token
   ├── 401       → token hilang/kedaluwarsa → HAPUS token → paksa login ulang
   ├── 403       → akun dibanned / tidak aktif → tampilkan pesan
   └── 422       → validasi gagal → tampilkan errors
```

### 3g. Logout

```http
POST /api/logout
Authorization: Bearer <token>
Accept: application/json
```

**→ 200**

```json
{ "message": "Logout berhasil" }
```

> ⚠️ Token **langsung dihapus permanen** dari database setelah logout. Token lama tidak bisa dipakai lagi.

### Pemulihan Password Email (OTP)

Akun lokal menerima kode OTP enam digit melalui email. Kirim:

```http
POST /api/forgot-password
Content-Type: application/json
Accept: application/json

{ "email": "user@example.com" }
```

Jika email terhubung ke akun lokal, kode dikirim melalui email dan berlaku
10 menit dengan maksimal 5 percobaan. Respons `200` dibuat generik untuk
alamat yang tidak terdaftar. Jika email terhubung ke akun Google, respons
`409` dengan `login_method: "google"` mengarahkan pengguna untuk masuk melalui
Google; akun Google tidak menerima OTP reset password.

Email yang tidak ditemukan menerima response `200` yang sama, tetapi tidak ada
kode yang dikirim. Karena itu, response sukses hanya berarti request diterima,
bukan bukti email akun tersedia atau pengiriman berhasil. Jika email service
gagal, API membalas `503`. Untuk akun Google, `409` menyertakan
`login_method: "google"`; arahkan pengguna ke flow Google Sign-In, jangan
meminta OTP atau password lokal. Semua request berikut bersifat publik dan
memerlukan `Accept: application/json` serta `Content-Type: application/json`,
tanpa `Authorization` Bearer.

Setelah kode diterima, kirim:

```http
POST /api/reset-password
Content-Type: application/json
Accept: application/json

{
  "email": "user@example.com",
  "code": "481926",
  "password": "passwordBaru123",
  "password_confirmation": "passwordBaru123"
}
```

Kode salah/kedaluwarsa atau batas percobaan habis menghasilkan `422`.
Request/reset dibatasi 6 request per menit per IP, dan permintaan kode dibatasi
satu kali per email per 60 detik.

Contoh Flutter untuk request email OTP dan reset:

```dart
Future<void> requestEmailPasswordReset(String email) async {
  final response = await api.post('/forgot-password', {
    'email': email.trim(),
  });
  final data = jsonDecode(response.body) as Map<String, dynamic>;

  if (response.statusCode == 409 && data['login_method'] == 'google') {
    throw GoogleAccountRequiresSignIn(data['message'] as String);
  }
  if (response.statusCode != 200) {
    throw Exception(data['message'] ?? 'Gagal meminta kode reset.');
  }

  // Tampilkan layar input OTP. Untuk email yang tidak terdaftar,
  // response tetap 200 tetapi email tidak menerima kode.
}

Future<void> resetPasswordWithEmailCode({
  required String email,
  required String code,
  required String password,
}) async {
  final response = await api.post('/reset-password', {
    'email': email.trim(),
    'code': code,
    'password': password,
    'password_confirmation': password,
  });
  final data = jsonDecode(response.body) as Map<String, dynamic>;

  if (response.statusCode != 200) {
    throw Exception(data['message'] ?? 'Kode tidak valid atau kedaluwarsa.');
  }
}
```

`GoogleAccountRequiresSignIn` pada contoh di atas adalah tipe exception UI
aplikasi; implementasi klien harus menangkapnya lalu memulai Google Sign-In.
Jangan mencetak OTP, password, `id_token`, atau token pemulihan ke log.

### 3e. Pemulihan Password dengan Nomor Telepon (OTP WhatsApp)

Alur ini ditujukan untuk akun password lokal yang sudah menyelesaikan verifikasi
akun, tidak memiliki `google_id`, dan dapat menerima WhatsApp. Akun yang memiliki
`google_id` harus masuk dengan Google.
Nomor lama yang belum memiliki timestamp verifikasi tetap dapat dipulihkan:
nomor akan ditandai terverifikasi setelah OTP pemulihan benar.

#### Tahap 1 — Minta kode OTP

```http
POST /api/forgot-password/phone
Content-Type: application/json
Accept: application/json

{
  "phone": "081234567890"
}
```

Nomor Indonesia boleh dikirim sebagai `0812...`, `62812...`, `+62812...`, atau
dengan pemisah spasi/tanda hubung. Respons `200` selalu generik untuk mencegah
nomor atau jenis akun ditebak:

```json
{
  "message": "Jika nomor terdaftar dan dapat dipulihkan, kode pemulihan akan dikirim melalui WhatsApp."
}
```

Kode dikirim via WhatsApp melalui Fonnte, berlaku **10 menit**, dan permintaan
dibatasi **5 kali per menit per IP** serta satu permintaan per nomor per menit.
Jika Fonnte tidak dikonfigurasi atau gagal mengirim, respons tetap generik;
server mencatat kegagalan dan kode tidak dapat digunakan. Pengiriman nyata
membutuhkan `FONNTE_TOKEN` valid dan nomor tujuan yang dapat menerima WhatsApp.

#### Tahap 2 — Verifikasi kode

`code` adalah kode enam digit dari WhatsApp. Namanya berbeda dari field `kode`
pada endpoint verifikasi registrasi.

```http
POST /api/forgot-password/phone/verify
Content-Type: application/json
Accept: application/json

{
  "phone": "081234567890",
  "code": "481926"
}
```

Berhasil → `200 OK`. Simpan `reset_token` hanya sementara untuk tahap berikutnya:

```json
{
  "message": "Nomor berhasil diverifikasi. Silakan buat password baru.",
  "reset_token": "token-rahasia-sementara"
}
```

Kode maksimal dapat dicoba **5 kali** dan hanya dapat diverifikasi sekali.
Kode salah/kedaluwarsa, nomor yang tidak eligible, atau percobaan habis →
`422` dengan `errors.code`. Verifikasi dibatasi **10 kali per menit per IP**;
jika throttle IP tercapai, server membalas `429`.

#### Tahap 3 — Simpan password baru

```http
POST /api/reset-password/phone
Content-Type: application/json
Accept: application/json

{
  "phone": "081234567890",
  "reset_token": "token-rahasia-sementara",
  "password": "passwordBaru123",
  "password_confirmation": "passwordBaru123"
}
```

Berhasil → `200 OK`:

```json
{
  "message": "Password berhasil diperbarui."
}
```

`reset_token` berlaku **10 menit** dan hanya bisa digunakan sekali. Token salah,
kedaluwarsa, atau tidak cocok dengan nomor → `422`. Validasi password juga dapat
menghasilkan `422`; baca `errors`. Endpoint ini dibatasi **5 kali per menit per IP**.

#### Integrasi klien Flutter

Gunakan helper HTTP/API publik yang sama seperti request publik lain:

```dart
Future<void> requestPhonePasswordResetOtp(String phone) async {
  final response = await api.post('/forgot-password/phone', {'phone': phone});
  if (response.statusCode != 200) {
    throw Exception(jsonDecode(response.body)['message']);
  }
  // Tampilkan instruksi memeriksa WhatsApp, lalu minta pengguna memasukkan OTP.
}

Future<String> verifyPhonePasswordResetOtp(String phone, String code) async {
  final verifiedResponse = await api.post('/forgot-password/phone/verify', {
    'phone': phone,
    'code': code,
  });
  if (verifiedResponse.statusCode != 200) {
    throw Exception(jsonDecode(verifiedResponse.body)['message']);
  }
  final verified = jsonDecode(verifiedResponse.body) as Map<String, dynamic>;
  return verified['reset_token'] as String;
}

Future<void> setPhonePassword(String phone, String resetToken, String password,
    String passwordConfirmation) async {
  final resetResponse = await api.post('/reset-password/phone', {
    'phone': phone,
    'reset_token': resetToken,
    'password': password,
    'password_confirmation': passwordConfirmation,
  });
  if (resetResponse.statusCode != 200) {
    throw Exception(jsonDecode(resetResponse.body)['message']);
  }
}
```

Jangan simpan `reset_token` di log atau penyimpanan persisten. Setelah sukses,
hapus token dari memori layar. Jika permintaan tampak sukses tetapi OTP tidak
diterima, minta pengguna menunggu sebentar lalu cek konfigurasi/koneksi Fonnte
dan `storage/logs/laravel.log` di backend.

---

## 4. Troubleshooting 401 — baca ini dulu

`401 Unauthorized` **bukan bug backend**. Artinya request **tidak membawa token yang valid**.

### Urutan cek

**1. Apakah endpoint-nya memang dipanggil tanpa token?**

`POST /api/dompet` tanpa header `Authorization` → memang sengaja dibalas **401** oleh middleware `auth:sanctum`. Itu perilaku yang benar.

**2. Apakah token sudah diambil dari hasil login?**

Pastikan `token` dari response login benar-benar **disimpan**, lalu **dibaca lagi** saat request berikutnya. Jika `token` masih `null` di state, header otomatis tidak terkirim.

**3. Apakah format header benar?**

```dart
'Authorization': 'Bearer $token'   // ✅
```

**4. Apakah token sudah kadaluarsa / dicabut?**

Token mati bila:
- memanggil `POST /api/logout`
- login ulang di jalur web (memanggil `tokens()->delete()`)
- backend menjalankan `php artisan migrate:fresh`

**Solusi:** login ulang untuk mendapat token baru.

**5. Apakah Base URL benar?**

Harus berakhiran `/api`. Kalau salah, request bisa jatuh ke server lain (mis. Apache XAMPP port 8000) yang tidak punya route ini.

### Cara membuktikan dari sisi mobile

Buka tab **Network** (Chrome DevTools remote / Charles / Http Inspector) saat menekan tombol simpan, lalu periksa:

| Baris | Lihat | Arti |
|---|---|---|
| `auth/google` | status | **200** → ada field `token` di Response |
| `dompet` | **Request Headers** | Ada `Authorization: Bearer ...`? |
| — | kalau **tidak ada** header | 🔴 Bug di FE, token belum terkirim |
| — | header **ada** tapi 401 | 🟡 Token stale → login ulang |

---

## 5. Daftar Seluruh Endpoint

### 🔓 Publik (tanpa token)

| Method | Endpoint | Keterangan |
|---|---|---|
| POST | `/api/login` | Login email + password |
| POST | `/api/register` | Registrasi email/telepon dan kirim OTP |
| POST | `/api/register/verify-otp` | Verifikasi OTP registrasi |
| POST | `/api/register/resend-otp` | Kirim ulang OTP registrasi |
| POST | `/api/auth/google` | Login / register via Google |
| POST | `/api/forgot-password` | Minta OTP reset email |
| POST | `/api/reset-password` | Reset password dengan OTP email |
| POST | `/api/forgot-password/phone` | Minta OTP reset WhatsApp |
| POST | `/api/forgot-password/phone/verify` | Verifikasi OTP WhatsApp |
| POST | `/api/reset-password/phone` | Reset password dengan token pemulihan |

### 🔒 Terproteksi (wajib `Authorization: Bearer`)

| Method | Endpoint | Keterangan |
|---|---|---|
| GET | `/api/user` | Profil user login |
| POST | `/api/logout` | Cabut token |
| GET | `/api/account` | Data profil + avatar |
| PATCH | `/api/account` | Update profil; perubahan email/telepon membalas `202` dan perlu OTP |
| GET | `/api/account/contact-verifications` | Tantangan verifikasi yang masih aktif |
| POST | `/api/account/contact-verifications` | Minta OTP `{ "type": "email|phone", "value": "..." }` |
| POST | `/api/account/contact-verifications/resend` | Kirim ulang OTP `{ "type": "email|phone" }` |
| POST | `/api/account/contact-verifications/verify` | Verifikasi OTP `{ "type": "email|phone", "code": "..." }` |
| PATCH | `/api/account/currency` | Ganti mata uang |
| POST | `/api/account/avatar` | Upload avatar |
| DELETE | `/api/account/avatar` | Hapus avatar |
| GET | `/api/dashboard/summary` | Ringkasan dashboard |
| GET | `/api/dompet` | Daftar dompet (paginasi) |
| POST | `/api/dompet` | Tambah dompet |
| GET | `/api/dompet/{id}` | Detail dompet |
| PATCH | `/api/dompet/{id}/manage` | Ubah dompet |
| DELETE | `/api/dompet/{id}` | Hapus dompet |
| PATCH | `/api/dompet/{id}/toggle-transfer` | Izin terima transfer |
| GET | `/api/transactions` | Daftar transaksi (filter + paginasi) |
| POST | `/api/transactions` | Tambah transaksi |
| PATCH | `/api/transactions/{id}` | Ubah transaksi |
| DELETE | `/api/transactions/{id}` | Hapus transaksi |
| GET | `/api/categories` | Daftar kategori |
| POST | `/api/categories` | Tambah kategori |
| PATCH | `/api/categories/{id}` | Ubah kategori |
| DELETE | `/api/categories/{id}` | Hapus kategori |
| GET | `/api/saving` | Daftar target tabungan |
| POST | `/api/saving` | Tambah target |
| PATCH | `/api/saving/{id}` | Ubah target |
| DELETE | `/api/saving/{id}` | Hapus target |
| GET | `/api/notifications` | Daftar notifikasi |
| PATCH | `/api/notifications/{id}/read` | Tandai 1 sudah dibaca |
| PATCH | `/api/notifications/read-all` | Tandai semua sudah dibaca |
| GET | `/api/transfer/recipients/search` | Cari penerima transfer |
| POST | `/api/transfer` | Eksekusi transfer |

---

## 6. Detail Endpoint per Modul

### 6.1 Profil User — `GET /api/user`

```json
{
  "id_user": 3,
  "nama": "User",
  "email": "user@finance.test",
  "google_id": null,
  "role": "user",
  "status": true,
  "email_verified_at": "2026-11-09T03:57:11.000000Z",
  "nomor_telepon": null,
  "lokasi": null,
  "avatar_path": null,
  "mata_uang": "IDR",
  "banned_at": null,
  "ban_reason": null
}
```

---

### 6.2 Dashboard — `GET /api/dashboard/summary`

```json
{
  "periode": { "mulai": "2026-11-01", "selesai": "2026-11-30" },
  "total_saldo": 100,
  "total_saldo_money": {
    "base_amount": 100, "base_currency": "USD",
    "display_amount": 91.43, "display_currency": "EUR",
    "rate": { "from": "USD", "to": "EUR", "value": 0.9142857143 }
  },
  "total_pemasukan_bulan_ini": 100,
  "total_pemasukan_bulan_ini_money": { "...": "objek uang" },
  "total_pengeluaran_bulan_ini": 25,
  "total_pengeluaran_bulan_ini_money": { "...": "objek uang" },
  "pengeluaran_per_kategori": [
    { "id_kategori": 2, "nama_kategori": "Makan", "total": 25,
      "total_money": { "...": "objek uang" } }
  ],
  "target_tabungan": [
    {
      "id_target": 1,
      "nama_target": "Beli Laptop Baru",
      "nama_dompet": "Dompet Tabungan",
      "saldo_dompet": 100,
      "saldo_dompet_money": { "...": "objek uang" },
      "jumlah_terkumpul": 100,
      "jumlah_terkumpul_money": { "...": "objek uang" },
      "nominal_target": 200,
      "nominal_target_money": { "...": "objek uang" },
      "progress": 50,
      "tercapai": false
    }
  ]
}
```

> `progress` adalah **persen 0–100** (50 = 50%).

---

### 6.3 Dompet

#### `GET /api/dompet` — paginasi

```json
{
  "current_page": 1,
  "per_page": 10,
  "total": 2,
  "data": [
    {
      "id_dompet": 3,
      "id_user": 3,
      "nama_dompet": "Dompet Utama",
      "deskripsi": "Dompet untuk kebutuhan sehari-hari",
      "saldo_awal": "50.00000000",
      "saldo_awal_money": { "...": "objek uang" },
      "saldo": "100.00000000",
      "saldo_money": { "...": "objek uang" },
      "jenis": "digital",
      "warna": "brand",
      "terima_transfer": true
    }
  ],
  "links": ["..."],
  "next_page_url": null
}
```

> 🔎 Field nominal yang sudah ada tetap berupa nilai USD dasar. Gunakan
> `saldo_money.display_amount` untuk tampilan mata uang akun.

#### `POST /api/dompet` — tambah

```json
{
  "nama_dompet": "Dompet Baru",
  "deskripsi": "Opsional",
  "jenis": "digital",
  "warna": "brand",
  "saldo_awal": 150000,
  "terima_transfer": true
}
```

**→ 201**

```json
{ "message": "Dompet berhasil ditambahkan." }
```

**Field:**

| Field | Wajib | Nilai yang diperbolehkan |
|---|---|---|
| `nama_dompet` | ✅ | string, maks 100 |
| `jenis` | ✅ | `physical` \| `digital` \| `bank` |
| `warna` | ❌ | `brand` \| `income` \| `warn` \| `expense` \| `dark` \| `#RRGGBB` |
| `deskripsi` | ❌ | string bebas |
| `saldo_awal` | ❌ | angka ≥ 0 |
| `saldo` | ❌ | angka ≥ 0 |
| `terima_transfer` | ❌ | boolean |

> ⚠️ **Hanya boleh kirim SATU dari `saldo` ATAU `saldo_awal`.** Lihat [bagian 7](#7-aturan-validasi-penting).

#### `PATCH /api/dompet/{id}/manage` — ubah
#### `DELETE /api/dompet/{id}` — hapus
#### `PATCH /api/dompet/{id}/toggle-transfer` — izin terima transfer

---

### 6.4 Transaksi

#### `GET /api/transactions` — filter + paginasi

**Query params (semua opsional):**

| Param | Contoh | Keterangan |
|---|---|---|
| `page` | `1` | Nomor halaman |
| `per_page` | `15` | 1–100, default 15 |
| `q` | `gaji` | Cari `nama_transaksi` |
| `jenis` | `pemasukan` / `pengeluaran` | Filter jenis |
| `id_dompet` | `3` | Filter dompet |
| `id_kategori` | `1` | Filter kategori |
| `tanggal_mulai` | `2026-11-01` | Dari tanggal |
| `tanggal_selesai` | `2026-11-30` | Sampai tanggal |

**Contoh:** `GET /api/transactions?page=1&per_page=10&jenis=pengeluaran&tanggal_mulai=2026-11-01`

```json
{
  "current_page": 1,
  "per_page": 1,
  "total": 4,
  "data": [
    {
      "id": 1,
      "name": "Gaji Bulan Ini",
      "type": "income",
      "category": "Gaji",
      "wallet": "Dompet Utama",
      "to": null,
      "amount": 100,
      "amount_money": {
        "base_amount": 100, "base_currency": "USD",
        "display_amount": 91.43, "display_currency": "EUR",
        "rate": { "from": "USD", "to": "EUR", "value": 0.9142857143 }
      },
      "date": "2026-11-05",
      "jenis": "pemasukan",
      "icon": "landmark"
    }
  ]
}
```

#### `POST /api/transactions` — tambah

```json
{
  "id_dompet": 3,
  "id_kategori": 1,
  "nama_transaksi": "Beli Bakso",
  "jumlah": 25000,
  "jenis": "pengeluaran",
  "tanggal": "2026-11-09"
}
```

#### `PATCH /api/transactions/{id}` / `DELETE /api/transactions/{id}`

---

### 6.5 Kategori

#### `GET /api/categories`

```json
[
  { "id": 1, "name": "Gaji",          "type": "income",  "icon": "landmark", "count": 1 },
  { "id": 2, "name": "Makan",         "type": "expense", "icon": "landmark", "count": 1 },
  { "id": 3, "name": "Transportasi",  "type": "expense", "icon": "landmark", "count": 0 }
]
```

> 🔎 `type` memakai **English** (`income`/`expense`), sedangkan field transaksi `jenis` memakai **Bahasa** (`pemasukan`/`pengeluaran`). Saat membuat transaksi, cocokkan:
> - `type: "income"` ↔ `jenis: "pemasukan"`
> - `type: "expense"` ↔ `jenis: "pengeluaran"`

> `count` = jumlah transaksi pada kategori tersebut.

#### `POST /api/categories`

```json
{ "nama_kategori": "Hiburan", "jenis": "pengeluaran", "icon": "landmark" }
```

**Field:**

| Field | Wajib | Nilai |
|---|---|---|
| `nama_kategori` | ✅ | string, maks 100 |
| `jenis` | ✅ | `pemasukan` \| `pengeluaran` |
| `icon` | ❌ | string, maks 30 |

> ⚠️ Saat **membuat kategori** pakai `nama_kategori` + `jenis` Bahasa (`pemasukan`/`pengeluaran`).
> Saat **membaca** (`GET`), field-nya berubah jadi `name` + `type` Inggris (`income`/`expense`). Jangan tertukar.

---

### 6.6 Target Tabungan

#### `GET /api/saving`

```json
[
  {
    "id": 1,
    "name": "Beli Laptop Baru",
    "note": "Upgrade",
    "wallet": "Dompet Tabungan",
    "saved": 100,
    "saved_money": { "...": "objek uang" },
    "target": 200,
    "target_money": { "...": "objek uang" },
    "progress": 50,
    "achieved": false
  }
]
```

- `progress` → persen 0–100
- `achieved` → `true` bila target tercapai

#### `POST /api/saving`

```json
{
  "nama_target": "Beli Laptop Baru",
  "nominal_target": 20000000,
  "id_dompet": 4,
  "deskripsi": "Upgrade"
}
```

**Field:**

| Field | Wajib | Keterangan |
|---|---|---|
| `nama_target` | ✅ | string, maks 150 |
| `nominal_target` | ✅ | angka > 0 |
| `id_dompet` | ✅ | harus milik user yang login |
| `deskripsi` | ❌ | string, maks 1000 |
| `initial_savings` | ❌ | angka ≥ 0 — awal tabungan terkumpul |

> 🔎 Field **request** `deskripsi` → dikembalikan sebagai **`note`** di response (bila kosong, otomatis diisi nama dompet).
> Field **request** `nama_target` → dikembalikan sebagai **`name`**.

#### ⚠️ Gotcha: `initial_savings` default = saldo dompet

Kalau `initial_savings` **tidak dikirim**, backend mengisinya **otomatis dengan saldo dompet saat itu**:

```php
// TargetTabunganController::store()
$initialSavings = $data['initial_savings'] ?? $wallet->saldo;
```

Nilai itu lalu divalidasi:

```
initial_savings  ≤  min(nominal_target, saldo_dompet)
```

Jika melanggar → **422** `"Initial savings tidak boleh melebihi saldo wallet atau target."`

**Bukti pengujian** (dompet `id=3`, saldo **1.375.000**):

| Payload | Hasil |
|---|---|
| tanpa `initial_savings`, `nominal_target: 500000` | ❌ **422** (500rb < 1.375rb) |
| tanpa `initial_savings`, `nominal_target: 5000000` | ✅ **201** (5jt > 1.375rb) |
| `initial_savings: 0`, `nominal_target: 500000` | ✅ **201** |
| `initial_savings: 1000000`, `nominal_target: 500000` | ❌ **422** (1jt > 500rb) |

**Rekomendasi untuk mobile — kirim `initial_savings` secara eksplisit:**

```json
{
  "nama_target": "Beli Laptop Baru",
  "nominal_target": 500000,
  "id_dompet": 3,
  "deskripsi": "Upgrade",
  "initial_savings": 0
}
```

Dengan begitu perilakunya deterministik dan tidak bergantung pada saldo dompet yang bisa berubah sewaktu-waktu.

#### `PATCH /api/saving/{id}` — **update target (sudah tersedia)**
#### `DELETE /api/saving/{id}`

---

### 6.7 Notifikasi

#### `GET /api/notifications`

**Filter opsional:** `?read=0` (belum dibaca) atau `?read=1` (sudah dibaca)

| Query | Keterangan |
|---|---|
| `/api/notifications` | Semua |
| `/api/notifications?read=0` | Belum dibaca saja |
| `/api/notifications?read=1` | Sudah dibaca saja |

```json
[
  {
    "id": 12,
    "type": "saving",
    "title": "Savings goal reached",
    "text": "Target tabungan Anda telah tercapai",
    "amount_money": null,
    "scope": "2 hours ago",
    "read": false
  }
]
```

> 🔎 Kosong = `[]` (array, bukan object).

#### `PATCH /api/notifications/{id}/read`

```json
{ "success": true }
```

#### `PATCH /api/notifications/read-all`

```json
{ "success": true }
```

---

### 6.8 Transfer

#### `GET /api/transfer/recipients/search?query=<kata>`

> ⚠️ Param namanya **`query`**, **bukan** `q`.

```json
[
  {
    "id_user": 5,
    "nama": "Rofi_ Ngeditz",
    "email": "rofingeditz@gmail.com",
    "is_banned": false,
    "has_any_wallet": false,
    "has_wallet": false,
    "wallets": [],
    "id_dompet_tujuan": null,
    "id_dompet_tujuan_default": null
  }
]
```

- `is_banned: true` → **tidak boleh** dipilih sebagai penerima
- `has_any_wallet: false` → user belum punya dompet, tidak bisa menerima transfer

#### `POST /api/transfer`

```json
{
  "id_dompet_asal": 3,
  "id_dompet_tujuan": 4,
  "jumlah": 50000,
  "catatan": "Bayar makan",
  "tanggal_transfer": "2026-11-09"
}
```

---

### 6.9 Profil & Akun

| Method | Endpoint | Body |
|---|---|---|
| GET | `/api/account` | — → profil, avatar, `pending_contact_verifications` |
| PATCH | `/api/account` | `{ "nama": "...", "email": "...", "nomor_telepon": "...", "lokasi": "..." }` |
| GET | `/api/account/contact-verifications` | — → `{ "pending": [...] }` |
| POST | `/api/account/contact-verifications` | `{ "type": "email|phone", "value": "..." }` |
| POST | `/api/account/contact-verifications/resend` | `{ "type": "email|phone" }` |
| POST | `/api/account/contact-verifications/verify` | `{ "type": "email|phone", "code": "123456" }` |
| PATCH | `/api/account/currency` | `{ "mata_uang": "IDR" }` |
| POST | `/api/account/avatar` | `multipart/form-data`, field **`avatar`** |
| DELETE | `/api/account/avatar` | — |

**Alur penggantian kontak:** kirim `PATCH /api/account` dengan kontak baru.
Perubahan kontak membalas **202** dan `status: "verification_required"`; respons
berisi `type`, `destination_masked`, dan `expires_in_minutes`. Tampilkan layar
OTP yang sesuai—email dikirim ke alamat baru, telepon dikirim ke WhatsApp nomor
baru. Kontak lama tetap aktif sampai kode benar. Kirim kode melalui endpoint
`verify`; respons **200** berisi kontak terbaru. Jangan menampilkan nilai baru
sebagai kontak aktif atau terverifikasi sebelum respons ini diterima.

Email dan telepon hanya dapat diganti satu per satu. Perubahan dua kontak
sekaligus menghasilkan **422**; selesaikan verifikasi pertama sebelum mengirim
perubahan berikutnya. `resend` mengirim kode baru, sementara `GET` mengembalikan
tantangan aktif tanpa membocorkan kode. OTP berlaku 10 menit dan maksimal 5
percobaan. Tangani **401** untuk token kedaluwarsa, **422** untuk validasi/kode
salah/kontak dipakai, **429** untuk rate limit, dan **503** jika pengiriman OTP
gagal. Kode OTP tidak pernah dikembalikan di response atau boleh dicatat ke log.

Contoh respons saat `PATCH /api/account` memulai verifikasi:

```json
{
  "message": "Kode verifikasi telah dikirim. Kontak lama tetap aktif sampai kode benar.",
  "status": "verification_required",
  "type": "email",
  "destination_masked": "b***@example.com",
  "expires_in_minutes": 10,
  "currency": "USD"
}
```

Setelah `POST /api/account/contact-verifications/verify` sukses, response
`200` berisi `status: "verified"` dan `contact` yang memuat email/nomor terbaru
serta timestamp verifikasinya. Perbarui state profil berdasarkan objek itu,
bukan berdasarkan nilai form sebelum verifikasi.

### Integrasi terperinci: email baru pada akun Google

1. Pastikan pengguna sudah login ke akun Finance. Request tetap membawa
   `Authorization: Bearer <SANCTUM_TOKEN>` yang aktif.
2. Kirim email baru melalui `PATCH /api/account`. Response `202` berarti OTP
   diminta; jangan mengganti email pada state aplikasi sebelum verifikasi `200`.
3. Minta pengguna memilih Google account baru dan ambil `idToken` dari Google
   Sign-In. Pastikan alamat email akun Google sama dengan email tujuan OTP.
4. Kirim `google_id_token` bersama kode OTP ke endpoint verify.
5. Setelah response `200`, update profil dari objek `contact`. Jika
   `google_sign_in_replaced` true, akun sudah menggunakan Google ID baru dan
   tidak perlu diarahkan ke Forgot Password. Sanctum token yang sedang aktif
   tetap digunakan; Google ID token jangan disimpan sebagai access token.

```http
POST /api/account/contact-verifications/verify
Authorization: Bearer <SANCTUM_TOKEN>
Accept: application/json
Content-Type: application/json

{
  "type": "email",
  "code": "481926",
  "google_id_token": "<ID token dari Google account baru>"
}
```

Backend memverifikasi signature/issuer Google, audience `GOOGLE_CLIENT_ID`,
masa berlaku, `email_verified`, email, dan `sub`. Email token wajib sama dengan
email yang menunggu OTP; kirim hanya ID token, jangan kirim `google_id` atau
email sebagai pengganti klaim token.

Response sukses untuk akun Google:

```json
{
  "message": "Email berhasil diverifikasi dan login Google diperbarui ke akun Google baru.",
  "status": "verified",
  "type": "email",
  "google_sign_in_disabled": false,
  "google_sign_in_replaced": true,
  "contact": {
    "email": "baru@gmail.com",
    "email_verified_at": "2026-12-08T09:00:00+00:00",
    "nomor_telepon": "081234567890",
    "nomor_telepon_verified_at": "2026-12-01T10:00:00+00:00"
  }
}
```

Login berikutnya dengan Google ID lama membalas `404`; Google baru dapat
digunakan melalui `POST /api/auth/google` dan mengembalikan Sanctum token baru.
Jangan logout atau menghapus Sanctum token sesi aktif hanya karena Google ID
berubah.

Jika email akun Finance lokal (`google_id` null) yang diganti, kirim hanya
`type` dan `code`; password lama tetap berlaku dengan email baru. Verifikasi
ulang email yang sama dan perubahan nomor telepon tidak mengganti Google ID.

**Penanganan kegagalan:** `422` dapat berarti kode salah/kedaluwarsa, token
Google tidak disertakan untuk akun Google, email token tidak cocok, atau Google
ID sudah dipakai akun lain. Tampilkan `errors` dan pertahankan state kontak lama;
pengguna dapat mencoba ulang selama challenge masih berlaku. `401` berarti
Sanctum/Google token invalid atau kedaluwarsa, `429` batas request, dan `503`
layanan kunci Google sementara tidak tersedia. Jangan mengubah state dari form
sebelum response sukses.

Untuk mengulang OTP, kirim `POST /api/account/contact-verifications/resend`
dengan `{ "type": "email" }` atau `{ "type": "phone" }`. OTP email dikirim ke
email baru; OTP telepon dikirim melalui WhatsApp ke nomor baru.

**Mata uang yang didukung:** `IDR`, `USD`, `EUR` (cek `ProfileController::switchCurrency`).
Default akun baru adalah `USD`. Akun yang sudah memiliki preferensi tersimpan
tidak otomatis diubah; backend menyimpan nominal keuangan dalam USD sebagai mata uang dasar.
Nilai dasar seluruh uang adalah USD (hingga 8 angka desimal). Field nominal API
yang sudah ada tetap USD; gunakan field pasangan `*_money` untuk mendapatkan
`base_amount`/`base_currency`, `display_amount`/`display_currency`, dan kurs
`rate` dalam satu objek. Input endpoint penulisan memakai preferensi mata uang
akun dan backend mengonversinya ke USD. `GET /api/currency/rates` juga tersedia
untuk melihat kurs (unit mata uang per 1 USD).

> Upload avatar pakai **multipart**, BUKAN JSON:
> ```dart
> http.MultipartRequest('POST', Uri.parse('$base/account/avatar'))
>   ..headers['Authorization'] = 'Bearer $token'
>   ..headers['Accept'] = 'application/json'
>   ..files.add(await http.MultipartFile.fromPath('avatar', path));
> ```

---

## 7. Aturan Validasi Penting

### 🔴 `saldo` vs `saldo_awal` — hanya boleh SATU

Pada `StoreDompetRequest`:

```php
'saldo'      => ['nullable', 'numeric', ..., 'prohibits:saldo_awal'],
'saldo_awal' => ['nullable', 'numeric', ..., 'prohibits:saldo'],
```

| Kirim | Hasil |
|---|---|
| `saldo_awal` saja | ✅ **201** |
| `saldo` saja | ✅ 201 |
| keduanya | ❌ 422 |
| tidak keduanya | ✅ 201 (default 0) |

> ✅ **Pendekatan mobile saat ini sudah benar** — cukup kirim `saldo_awal` saja.

### 🔴 `initial_savings` pada `/api/saving`

Jika **tidak dikirim**, nilai default-nya **bukan 0**, melainkan **saldo dompet**. Wajib berlaku:

```
initial_savings ≤ min(nominal_target, saldo_dompet)
```

Kalau tidak → **422** `"Initial savings tidak boleh melebihi saldo wallet atau target."`

**Solusi:** kirim `initial_savings` secara eksplisit (mis. `0`). Detail & tabel uji ada di [bagian 6.6](#66-target-tabungan).

### 🟡 Dua nama field berbeda antara GET dan POST

| Modul | Saat **GET** (response) | Saat **POST** (request) |
|---|---|---|
| Kategori | `name`, `type` (`income`/`expense`) | `nama_kategori`, `jenis` (`pemasukan`/`pengeluaran`) |
| Target Tabungan | `name`, `note`, `saved`, `target`, `progress` | `nama_target`, `deskripsi`, `nominal_target` |

Jangan tertukar — memakai nama GET saat POST → **422 field required**.

### Format `Content-Type`

- Endpoint biasa → `application/json`
- Upload avatar → `multipart/form-data`

### Tipe data yang sering bikin salah

| Field | Tipe di response | Catatan |
|---|---|---|
| `saldo`, `saldo_awal` | **string** | `"100.00000000"` → parse as needed |
| `amount`, `saved`, `target` | number | langsung |
| `progress` | number | persen 0–100 |
| `tanggal` / `date` | string | format `YYYY-MM-DD` |
| `email_verified_at` | string / null | ISO-8601 |

---

## 8. Kode Contoh Flutter

### 8.1 Konfigurasi dasar

```dart
// lib/core/api_config.dart
class ApiConfig {
  static const String base =
      'https://sinuous-fame-jazz.ngrok-free.dev/api';   // ngrok
  // static const String base = 'http://127.0.0.1:8003/api'; // emulator pakai 10.0.2.2
}
```

### 8.2 HTTP client dengan token otomatis

```dart
// lib/core/api_client.dart
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'api_config.dart';

class ApiClient {
  Future<Map<String, String>> _headers({bool jsonBody = false}) async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('token');
    return {
      'Accept': 'application/json',
      if (jsonBody) 'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };
  }

  Future<http.Response> get(String path) =>
      http.get(Uri.parse('${ApiConfig.base}$path'), headers: await _headers());

  Future<http.Response> post(String path, Map<String, dynamic> body) =>
      http.post(Uri.parse('${ApiConfig.base}$path'),
          headers: await _headers(jsonBody: true),
          body: jsonEncode(body));

  Future<http.Response> patch(String path, Map<String, dynamic> body) =>
      http.patch(Uri.parse('${ApiConfig.base}$path'),
          headers: await _headers(jsonBody: true),
          body: jsonEncode(body));

  Future<http.Response> delete(String path) =>
      http.delete(Uri.parse('${ApiConfig.base}$path'), headers: await _headers());
}
```

### 8.3 Registrasi & Verifikasi OTP Email

Registrasi Mobile menggunakan `POST /register`, lalu meminta kode enam digit
lewat email. Simpan `user_id` dari respons; jangan membuat sesi/token sampai
`POST /register/verify-otp` berhasil. Jika email OTP gagal dikirim, API
mengembalikan `503`. Kode dapat dikirim ulang memakai
`POST /register/resend-otp` dengan `{ 'user_id': userId }`.

```dart
// 1. Request Register
Future<int?> registerEmail({
  required String nama,
  required String email,
  required String password,
  required String passwordConfirmation,
}) async {
  final res = await api.post('/register', {
    'nama': nama,
    'email': email,
    'password': password,
    'password_confirmation': passwordConfirmation,
  });

  if (res.statusCode == 201) {
    final body = jsonDecode(res.body);
    return body['user_id'] as int; // Simpan user_id untuk verifikasi OTP
  } else {
    // 422 error validasi
    final errors = jsonDecode(res.body)['errors'];
    throw Exception(errors.toString());
  }
}

// 2. Verifikasi OTP & Ambil Token
Future<String?> verifyOtp({
  required int userId,
  required String kode,
}) async {
  final res = await api.post('/register/verify-otp', {
    'user_id': userId,
    'kode': kode,
  });

  if (res.statusCode == 200) {
    final body = jsonDecode(res.body);
    final token = body['token'] as String;

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('token', token); // Akun langsung login

    return token;
  } else {
    final msg = jsonDecode(res.body)['message'];
    throw Exception(msg);
  }
}
```

Jika pengguna tidak menerima OTP, kirim ulang dengan `POST /register/resend-otp`
dan body `{'user_id': userId}`. Tangani `503` sebagai kegagalan pengiriman (jangan
mulai countdown sukses), serta `429` sebagai batas permintaan yang tercapai.

### 8.4 Login / Register Google

```dart
Future<void> googleAuth({
  required String idToken,
  required String mode, // 'login' dari halaman Login, 'register' dari halaman Sign Up
}) async {
  final res = await api.post('/auth/google', {
    'id_token': idToken,
    'mode': mode,
  });

  if (res.statusCode == 200) {
    final body = jsonDecode(res.body);
    final token = body['token'] as String;

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('token', token);      // ← SIMPAN TOKEN
    await prefs.setString('user', jsonEncode(body['user']));

    // lanjut ke Home
  } else if (res.statusCode == 201) {
    final body = jsonDecode(res.body);
    // lanjutkan OTP dengan body['user_id']; jangan simpan token dulu
  } else if (res.statusCode == 404) {
    // mode=login & akun tidak ada (mis. sudah dihapus admin)
    // → tampilkan body['message'], arahkan user ke halaman Register
  } else if (res.statusCode == 409) {
    // email sudah dipakai akun lain atau akun perlu menyelesaikan verifikasi OTP
    // → tampilkan body['message']; bila ada user_id, lanjutkan alur OTP
  } else if (res.statusCode == 403) {
    // akun dibanned / tidak aktif → tampilkan body['message']
  } else if (res.statusCode == 401) {
    // ID token tidak valid/kedaluwarsa → minta pengguna mencoba Google Sign-In lagi
  } else if (res.statusCode == 503) {
    // layanan verifikasi Google atau pengiriman OTP sementara tidak tersedia
  } else {
    // 422 → validasi request; 429 → tunggu sebelum mencoba kembali
  }
}
```

### 8.4 Tambah Dompet (kasus yang sempat 401)

```dart
Future<void> addWallet(String nama, double saldoAwal) async {
  final res = await api.post('/dompet', {
    'nama_dompet': nama,
    'jenis': 'digital',
    'warna': 'brand',
    'saldo_awal': saldoAwal,     // ← hanya ini, JANGAN kirim 'saldo'
  });

  switch (res.statusCode) {
    case 201:                     // sukses
      break;
    case 401:                     // token hilang → paksa login ulang
      await SharedPreferences.getInstance()
          .then((p) => p.remove('token'));
      goToLogin();
      break;
    case 422:                     // validasi
      final errors = jsonDecode(res.body)['errors'];
      showMessage(errors.toString());
      break;
    default:
      showMessage(jsonDecode(res.body)['message'] ?? 'Gagal');
  }
}
```

### 8.5 Interceptor penanganan 401 (pakai `dio`)

```dart
// tambahkan SEBELUM request dikirim
dio.interceptors.add(InterceptorsWrapper(
  onRequest: (options, handler) async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('token');
    if (token != null) {
      options.headers['Authorization'] = 'Bearer $token';
    }
    options.headers['Accept'] = 'application/json';
    handler.next(options);
  },
  onError: (e, handler) async {
    if (e.response?.statusCode == 401) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('token');
      // arahkan ke layar login
    }
    handler.next(e);
  },
));
```

---

## 9. Akun Demo

| Email | Password | Role | Verified | Status |
|---|---|---|---|---|
| `user@finance.test` | `password` | user | ✅ YA | ✅ Siap dipakai |
| `admin@finance.test` | `password` | admin | ❌ | Lewati cek verifikasi (role admin) → tetap bisa login |
| `mobiletest@finance.test` | *(berbeda)* | user | ✅ YA | ⚠️ Password bukan `password` |

> ✅ **`user@finance.test` / `password`** — akun utama untuk uji coba mobile.

**Uji cepat dengan cURL:**

```bash
# Login
curl -X POST https://sinuous-fame-jazz.ngrok-free.dev/api/login \
  -H "Accept: application/json" \
  -H "Content-Type: application/json" \
  -d '{"email":"user@finance.test","password":"password"}'

# Pakai token (ganti <TOKEN>)
curl https://sinuous-fame-jazz.ngrok-free.dev/api/dompet \
  -H "Accept: application/json" \
  -H "Authorization: Bearer <TOKEN>"
```

---

## 10. Checklist Integrasi

Sebelum laporan "sudah terhubung", pastikan semua tercentang:

### Konfigurasi
- [ ] Base URL diakhiri `/api`
- [ ] Header `Accept: application/json` pada semua request
- [ ] Header `Content-Type: application/json` pada request body
- [ ] Google OAuth memakai domain **ngrok HTTPS**, bukan IP mentah

### Autentikasi
- [ ] Flutter memakai Web Client ID yang sama dengan `GOOGLE_CLIENT_ID` backend sebagai `serverClientId`
- [ ] `POST /api/auth/google` mengirim `id_token` dan `mode`, bukan profil mentah
- [ ] Login sukses hanya menyimpan token Sanctum dari response, bukan Google ID token
- [ ] Login Google akun aktif → **200** dan ada field `token`
- [ ] Registrasi Google baru → **201**, lanjut OTP; jangan simpan token sebelum OTP tervalidasi
- [ ] ID token invalid/expired → **401**; OTP registrasi belum selesai atau konflik email saat register → **409**
- [ ] Token **disimpan** ke penyimpanan persisten
- [ ] Token **dibaca ulang** saat request berikutnya
- [ ] Header `Authorization: Bearer <token>` benar-benar terkirim
- [ ] `POST /api/logout` menghapus token dari penyimpanan lokal

### Fitur
- [ ] Registrasi meminta OTP dan token hanya disimpan setelah OTP tervalidasi.
- [ ] Pengiriman ulang memakai `/api/register/resend-otp`; tangani respons `503`/`429`.
- [ ] Reset email memanggil `/api/forgot-password`, kemudian
      `/api/reset-password` dengan `email`, `code`, `password`, dan
      `password_confirmation`.
- [ ] `409` dari `/api/forgot-password` dengan `login_method: "google"`
      mengarahkan ke Google Sign-In; jangan meminta password/OTP lokal.
- [ ] `503` saat meminta OTP email ditampilkan sebagai kegagalan pengiriman;
      `422` saat reset menampilkan kesalahan OTP/password.
- [ ] `POST /api/forgot-password` email tak dikenal tetap memberi `200` generik;
      jangan menganggap OTP sudah terkirim tanpa email yang diterima.
- [ ] Alur pemulihan telepon memanggil `/api/forgot-password/phone`, `/verify`, lalu `/api/reset-password/phone`.
- [ ] `reset_token` hanya disimpan sementara dan dibuang setelah reset selesai.
- [ ] Respons generik `200` pada permintaan OTP tidak dianggap sebagai bukti kode pasti terkirim.
- [ ] `GET /api/user` → 200
- [ ] `GET /api/dompet` → 200 (array `data`)
- [ ] `POST /api/dompet` → **201**, data masuk tabel `dompet`
- [ ] `GET /api/transactions` → 200, filter & pagination berfungsi
- [ ] `POST /api/saving` → 201, `PATCH /api/saving/{id}` → 200
- [ ] `GET /api/notifications?read=0` → 200
- [ ] `POST /api/transfer` → sukses
- [ ] `GET /api/transfer/recipients/search?query=<nama>` → 200

### Penanganan Error
- [ ] `401` pada endpoint terproteksi → hapus Sanctum token dan paksa login ulang
- [ ] `401` pada `/api/auth/google` → tampilkan kegagalan autentikasi; jangan menganggap Google ID token sebagai token Sanctum
- [ ] `403` → tampilkan pesan banned / non-aktif
- [ ] `404` pada `/api/auth/google` → jangan buat sesi. Jika sedang mengganti email, selesaikan OTP dengan `google_id_token` terlebih dahulu; jangan register akun kedua untuk memulihkan akun lama.
- [ ] `409` pada `/api/auth/google` → lanjutkan OTP jika response menyertakan `user_id`; jika email konflik, arahkan ke login metode akun lama. Jangan menawarkan link Google
- [ ] Perubahan email akun Google mengirim `google_id_token` baru saat OTP diverifikasi; setelah `google_sign_in_replaced: true`, login memakai akun Google baru tanpa reset password
- [ ] `422` → tampilkan isi `errors`
- [ ] `429` → batasi pengiriman ulang dan minta pengguna menunggu sebelum mencoba lagi
- [ ] `500` → laporkan ke backend (kemungkinan bug)

---

## 📌 Catatan Perbaikan Backend (riwayat)

| Tanggal | Masalah | Status |
|---|---|---|
| 2026-11-09 | `POST /api/login` mengembalikan **500** `Class "App\Http\Controllers\Auth\ValidationException" not found` — import `Illuminate\Validation\ValidationException` hilang di `AuthenticatedSessionController` | ✅ **Diperbaiki** |
| 2026-11-09 | Akun `user@finance.test` belum diverifikasi sehingga diblokir login | ✅ **Diverifikasi** |
| Sebelumnya | Route `POST /api/auth/google` belum ada (404) | ✅ Sudah ada & teruji (200 + token) |
| Sebelumnya | Validasi `prohibits` `saldo`/`saldo_awal` | ✅ Sesuai, mobile sudah benar |

**Hasil regresi terakhir:** `php artisan test` → **196 passed (1032 assertions)**.

---

## ❓ Kontak Troubleshooting Cepat

| Gejala | Penyebab paling mungkin | Tindakan |
|---|---|---|
| **401** pada endpoint terproteksi | Sanctum token tidak terkirim / stale | Login ulang, cek header `Authorization` |
| **419** | Base URL tanpa `/api` atau cookie session | Tambah `/api`, pakai token bukan session |
| **401** di `/api/auth/google` | ID token invalid/kedaluwarsa atau audience salah | Ulangi Google Sign-In dan pastikan `serverClientId` memakai Web Client ID dari project yang benar |
| **404** di `/api/auth/google` | `mode=login`, tetapi Google ID belum terdaftar atau Google lama sudah diganti setelah email Finance berubah | Jangan buat sesi. Selesaikan verifikasi email dengan Google ID token baru; jangan register akun kedua untuk memulihkan akun lama |
| **409** di `/api/auth/google` | Email sudah dipakai saat register Google, atau OTP belum selesai | Untuk konflik email, login dengan metode akun yang sudah ada; untuk OTP, lanjutkan verifikasi |
| **409** di `/api/forgot-password` | Email terkait akun Google | Arahkan ke Google Sign-In; tidak ada OTP reset |
| **503** di `/api/forgot-password` | Pengiriman OTP email gagal | Tampilkan gagal kirim dan minta mencoba lagi nanti |
| **422** di `/api/reset-password` | OTP salah/kedaluwarsa, batas percobaan, atau validasi password | Tampilkan `message`/`errors`, jangan retry otomatis |
| **422** `id_token` | ID token tidak dikirim | Ambil ID token dari Google Sign-In dan kirim sebagai `id_token` |
| **422** `mode` | Field `mode` tidak dikirim / salah nilai | Sertakan `mode` (`login` atau `register`) |
| **422** `prohibits` | Kirim `saldo` **dan** `saldo_awal` | Kirim salah satu saja |
| **422** `initial_savings` | Default = saldo dompet, melebihi target | Kirim `initial_savings` eksplisit |
| **422** field `nama kategori` / `id dompet` required | Pakai nama field GET saat POST | Cek [bagian 7 — dua nama field](#7-aturan-validasi-penting) |
| **403** | Akun dibanned / non-aktif | Baca `message` dari response |
| **500** | Bug backend | Laporkan ke backend developer |
| **HTML / redirect** | Header `Accept: application/json` hilang | Tambahkan header |
| **CORS gagal (web)** | Preflight | Pastikan `Accept` & `Authorization` diizinkan |
