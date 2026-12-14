# Dokumentasi API — Finance App (Backend Laravel)

**Base URL (lokal):** `http://127.0.0.1:8003/api`
**Base URL (Ngrok, aktif):** `https://sinuous-fame-jazz.ngrok-free.dev/api`
**Base URL (HP di Wi-Fi sama):** `http://<IP-komputer>:8003/api`

> ### ⚠️ Tiga aturan yang WAJIB dipatuhi klien
>
> 1. **Selalu pakai prefix `/api`.** URL tanpa `/api` (mis. `POST /login`) jatuh ke route
>    web dan membalas **419 `CSRF token mismatch`** — ini bukan bug token Anda, melainkan
>    karena endpoint-nya salah alamat.
> 2. **Selalu kirim header `Accept: application/json`.** Tanpa header ini banyak endpoint
>    mengembalikan **view HTML / redirect 302**, dan error validasi jadi redirect 302
>    alih-alih JSON 422.
> 3. **Port server.** `php artisan serve` berjalan di port **8003**. Port **8000** adalah
>    Apache XAMPP dan akan membalas **403** untuk semua request — bukan Laravel.
>
> Untuk HP di jaringan Wi-Fi yang sama, jalankan:
> `php artisan serve --host=0.0.0.0 --port=8003`

### Menggunakan ngrok (untuk frontend/mobile di luar mesin ini)

ngrok **sudah terpasang dan tunnel aktif** menunjuk ke port 8003. Cek ulang URL-nya kapan
saja lewat `http://127.0.0.1:4040/api/tunnels` — **URL gratisan berubah setiap kali ngrok
di-restart**, jadi jangan hardcode di produksi.

```bash
# Jika tunnel belum jalan / URL sudah berubah:
ngrok http 8003
# Lalu ambil "public_url" dari layar ngrok atau dari API 4040 di atas
```

Sudah diverifikasi berfungsi lewat ngrok: `POST /api/login` → 200 + token,
`GET /api/dompet|dashboard/summary|transactions|transfer/recipients/search` → 200,
preflight CORS `OPTIONS` → 204 dengan `Access-Control-Allow-Origin` terpantul benar.

**Hal yang perlu diketahui saat pakai ngrok:**
- Alamat **HTTPS** otomatis — tidak perlu set `SESSION_SECURE_COOKIE` apa pun untuk API
  (API memakai Bearer token, bukan cookie).
- `TRUSTED_PROXIES` **tidak wajib** untuk API. Isi hanya bila ada perilaku aneh terkait
  skema URL (contoh: `.env` → `TRUSTED_PROXIES=127.0.0.1`).
- Halaman peringatan ngrok hanya muncul untuk **browser**; request API dengan header
  `Accept: application/json` langsung lolos.
- Untuk produksi sungguhan, ganti ke domain sendiri — jangan pakai ngrok.

Semua endpoint di bawah **mengembalikan JSON**.

## Cara Autentikasi

1. Login dulu di `POST /api/login` → simpan nilai `token`.
2. Untuk semua endpoint selanjutnya, kirim header:

```
Authorization: Bearer <token>
Accept: application/json
```

3. Logout: `POST /api/logout` (token yang dipakai dicabut).

**Contoh login:**

```json
POST /api/login
{ "email": "user@finance.test", "password": "password" }

200 OK
{
  "message": "Login berhasil",
  "token": "1|xxxxxxxxxxxx",
  "user": { "id_user": 3, "nama": "User", "name": "User", "email": "user@finance.test", "role": "user" }
}
```

Login juga menerima `phone` (pengganti `email`) dan `remember` (boolean).
Akun demo: `admin@finance.test` / `user@finance.test`, password `password`.

Login API hanya menerima **POST**; membuka `/api/login` dengan browser (GET)
akan menghasilkan **405 Method Not Allowed**. Kirim JSON dengan `email` atau
`phone`, serta `password`.

**Kegagalan login → 422** (bukan 401/429):

```json
{ "message": "These credentials do not match our records.", "errors": { "email": ["..."] } }
```

**422** juga dapat berarti field wajib tidak dikirim, kredensial salah, akun
belum diverifikasi/tidak aktif/ditangguhkan, atau rate limit 5 percobaan
per identifier tercapai. Baca isi `errors` untuk penyebabnya.

Reset password lewat email menggunakan OTP 6 digit. Kirim
`POST /api/forgot-password` dengan JSON `{ "email": "..." }`, lalu masukkan
`code` yang diterima melalui email bersama `email`, `password`, dan
`password_confirmation` ke `POST /api/reset-password`. OTP berlaku 10 menit
dan maksimal 5 percobaan. Respons permintaan selalu generik untuk email yang
tidak terdaftar. Jika alamat memiliki akun dengan `google_id`, API membalas **409**
dengan `login_method: "google"`; aplikasi harus mengarahkan pengguna ke
Google Sign-In. Akun dengan `google_id` tidak menerima OTP reset password.

Contoh respons request untuk email lokal maupun email yang tidak ditemukan:

```json
{
  "message": "If the account is eligible, we have emailed a 6-digit password reset code."
}
```

Contoh respons untuk akun Google:

```json
{
  "message": "Akun ini menggunakan Google. Silakan masuk dengan Google.",
  "login_method": "google"
}
```

Saat request berhasil untuk akun lokal, kode dikirim melalui email dan tidak
dikembalikan di response. API memakai `Accept: application/json` dan
`Content-Type: application/json`; endpoint ini publik dan tidak memerlukan
Bearer token. Jika email provider gagal, request membalas **503**. Request OTP
dan reset dibatasi **6 kali per menit per IP**, serta request email juga dibatasi
satu kali per 60 detik per alamat.

Untuk reset melalui API, `POST /api/reset-password` menerima:

```json
{
  "email": "user@example.com",
  "code": "481926",
  "password": "passwordBaru123",
  "password_confirmation": "passwordBaru123"
}
```

Berhasil → **200**. OTP salah, kedaluwarsa, atau percobaan habis → **422**.
Password harus memenuhi `Password::defaults()` dan sama dengan konfirmasinya.
Endpoint masih menerima `token` untuk menyelesaikan reset link lama yang
diterbitkan sebelum migrasi ke OTP; request baru sebaiknya menggunakan `code`.

### Integrasi web

Form `GET /forgot-password` menyediakan pemulihan lewat email atau nomor
telepon. Email lokal dikirimi OTP dan browser diarahkan ke `GET
/reset-password/otp`; form berikutnya mengirim `email`, `code`, password baru,
dan konfirmasi melalui `POST /reset-password/otp`. Akun Google diarahkan ke
`/auth/google`. Untuk nomor, web mengirim `POST /forgot-password/phone`,
kemudian memakai halaman OTP yang sama; submit dilakukan ke
`POST /reset-password/otp/phone`. Route web memakai session dan CSRF, bukan
JSON/Bearer token.

Pemulihan lewat nomor telepon menggunakan WhatsApp/Fonnte dan tiga request:

```json
POST /api/forgot-password/phone
{ "phone": "081234567890" }

POST /api/forgot-password/phone/verify
{ "phone": "081234567890", "code": "123456" }

200 OK
{ "message": "...", "reset_token": "..." }

POST /api/reset-password/phone
{
  "phone": "081234567890",
  "reset_token": "...",
  "password": "password-baru",
  "password_confirmation": "password-baru"
}
```

Kode OTP berlaku 10 menit, maksimal 5 percobaan, dan token pemulihan hanya
berlaku 10 menit serta hanya dapat digunakan sekali. Permintaan kode tersedia
untuk akun password lokal yang sudah menyelesaikan verifikasi akun dan tidak
memiliki `google_id`. Nomor akun lama yang timestamp verifikasinya kosong dapat
diverifikasi saat proses pemulihan: timestamp baru disimpan hanya setelah OTP
yang dikirim ke nomor tersebut berhasil dimasukkan.
Endpoint permintaan selalu memberi respons generik; pastikan `FONNTE_TOKEN`
telah dikonfigurasi agar WhatsApp dapat menerima pesan. Form web juga mendukung
pemulihan melalui nomor telepon/WhatsApp.

`/api/forgot-password/phone` dibatasi 5 request/menit per IP, endpoint verifikasi
10 request/menit, dan endpoint reset 5 request/menit. Jika batas IP tercapai,
Laravel membalas `429 Too Many Requests`; batas 5 percobaan kode per nomor
membalas `422`.

---

## 1. Autentikasi & Akun

| Method | Endpoint | Deskripsi |
|---|---|---|
| POST | `/api/login` | Login, mengembalikan token + data user |
| POST | `/api/register` | Registrasi via email (OTP email) atau nomor telepon (OTP WhatsApp) |
| POST | `/api/register/verify-otp` | Verifikasi 6 digit kode OTP (mengaktifkan akun & mengembalikan token) |
| POST | `/api/register/resend-otp` | Kirim ulang OTP registrasi (body: `user_id`; batas 6 per 15 menit per akun dan 10 per menit per IP) |
| POST | `/api/auth/google` | Login / Register Google (wajib `id_token` dan `mode`; Web Client ID sebagai audience) |
| POST | `/api/forgot-password` | Kirim OTP reset password ke email |
| POST | `/api/reset-password` | Ganti password menggunakan OTP email (atau token link lama yang masih berlaku) |
| POST | `/api/forgot-password/phone` | Minta kode OTP pemulihan lewat WhatsApp |
| POST | `/api/forgot-password/phone/verify` | Verifikasi OTP dan memperoleh token pemulihan |
| POST | `/api/reset-password/phone` | Ganti password dengan token pemulihan telepon |
| GET | `/user` | Data user yang sedang login |
| GET | `/account` | Profil akun + `avatar_url` |
| GET | `/currency/rates` | Kurs harian terbaru/cached dengan USD sebagai basis |
| PATCH | `/account` | Ubah profil; email/telepon baru memerlukan OTP |
| GET | `/account/contact-verifications` | Daftar verifikasi kontak yang masih menunggu |
| POST | `/account/contact-verifications` | Minta OTP untuk email/telepon |
| POST | `/account/contact-verifications/resend` | Kirim ulang OTP kontak |
| POST | `/account/contact-verifications/verify` | Verifikasi OTP kontak |
| PATCH | `/account/currency` | Ganti mata uang tampilan (`IDR`/`USD`/`EUR`) |
| POST | `/account/avatar` | Upload avatar (multipart `avatar`, jpg/png maks 2 MB) |
| DELETE | `/account/avatar` | Hapus avatar → **204** |

### Login dan registrasi Google

Google account chooser dapat menampilkan akun Google di perangkat walaupun
belum terdaftar di Finance. Setelah pilihan dibuat, `POST /api/auth/google`
memverifikasi ID token dan mencari akun **hanya berdasarkan Google ID (`sub`)**.
Jika Google ID tidak terdaftar, mode `login` membalas **404**—email yang sama
dengan akun lokal tidak otomatis memberi akses atau menautkan akun. Google yang
sudah terdaftar tetap dapat digunakan untuk login.

Mode `register` membuat akun baru hanya jika email belum dipakai akun Finance.
Jika email sudah dipakai akun Finance lain, API membalas **409** dan tidak
membuat akun atau mengirim OTP. Penautan dan penggantian (switch) Google ke akun
Finance yang sudah ada tidak didukung.

Registrasi Google membuat akun Finance mandiri yang menggunakan Google ID
tersebut untuk login. Login/register Google tidak pernah menggabungkan akun
berdasarkan kesamaan email. Jika nama tampilan (*nama*) dari Google sudah digunakan
oleh pengguna lain, sistem secara otomatis menyesuaikan nama dengan menambahkan nomor
suffix unik di belakangnya dan menyertakan field `warning` pada respons JSON.
Nickname/nama untuk registrasi manual dan pembaruan profil wajib unik di database;
jika kembar, API membalas **422 Unprocessable Content**.

Untuk login/registrasi Google web, aturan identitasnya sama: callback Socialite
mencari Google ID yang sudah terdaftar. Jika email Google cocok dengan akun
Finance yang memakai metode lokal, web meminta user masuk dengan metode lokal;
tautan Google tidak dibuat otomatis.

Registrasi email maupun telepon tidak memberikan token sebelum OTP berhasil
diverifikasi. Pengiriman OTP melalui WhatsApp menggunakan pesan berbahasa Inggris.
Jika pengiriman OTP registrasi gagal atau Fonnte belum dikonfigurasi untuk
registrasi telepon, endpoint `/api/register` mengembalikan **503** dan akun baru
tidak disimpan. OTP berlaku 10 menit dan maksimal 5 percobaan; verifikasi dibatasi
10 request per menit per IP.

Kirim ulang OTP dengan `POST /api/register/resend-otp`:

```json
{ "user_id": 12 }
```

Sukses membalas `200`; pengiriman gagal membalas `503`, sedangkan batas per akun
atau IP membalas `429`. OTP WhatsApp untuk registrasi dan pemulihan password
dikirim dalam bahasa Inggris.

```json
PATCH /api/account
{ "nama": "Nama Baru", "mata_uang": "USD" }

200 OK  { "status": "profile-updated", "currency": "USD" }
```

Jika email atau nomor telepon berubah, backend **tidak** langsung mengganti
kontak aktif. Kirim perubahan lewat `PATCH /api/account`; respons **202** berisi
`status: "verification_required"`, `type`, `destination_masked`, dan
`expires_in_minutes`. Satu metode kontak harus diverifikasi sebelum mengubah
metode lainnya. Email diverifikasi lewat OTP email; telepon lewat OTP WhatsApp.
Kode berlaku 10 menit dan maksimal 5 percobaan. Kontak baru menjadi aktif hanya
setelah verifikasi sukses; kontak lama tetap aktif sampai saat itu.
Jika email baru berhasil diverifikasi pada akun yang memiliki `google_id`, klien
juga wajib mengirim `google_id_token` untuk Google baru. Backend memastikan email
terverifikasi di token sama dengan tujuan OTP, lalu mengganti `google_id` lama
dengan identitas Google baru dalam transaksi yang sama. Login Google lama
berikutnya ditolak; login dengan Google baru tetap tersedia tanpa membuat
password lokal. Response memuat `google_sign_in_replaced: true` dan
`google_sign_in_disabled: false`. Untuk akun tanpa `google_id`, token Google
tidak diperlukan dan perubahan email tetap memakai OTP seperti biasa.

#### Kontrak request verifikasi email akun Google

Urutan klien:

1. Pengguna yang sudah login mengirim email baru melalui `PATCH /api/account`.
   Jangan mengubah kontak aktif secara lokal; response `202` berarti OTP
   dikirim dan alamat baru masih pending.
2. Klien meminta pengguna memilih/login dengan akun Google yang emailnya sama
   dengan tujuan OTP. Ambil Google ID token dari proses Google Sign-In.
3. Kirim OTP dan ID token baru ke endpoint verifikasi. Token harus mewakili
   Google account yang sama dengan email tujuan, dan email Google harus berstatus
   terverifikasi.
4. Perbarui state profil dari response `200`. Jangan menyimpan Google ID token
   sebagai token aplikasi; token tersebut hanya bukti untuk mengganti identitas.

Request API membutuhkan Sanctum token yang sedang digunakan untuk sesi akun:

```http
POST /api/account/contact-verifications/verify
Authorization: Bearer <SANCTUM_TOKEN>
Accept: application/json
Content-Type: application/json

{
  "type": "email",
  "code": "481926",
  "google_id_token": "<ID token Google baru>"
}
```

`google_id_token` wajib hanya jika email benar-benar berubah pada akun yang
memiliki `google_id`. Token diverifikasi backend (signature, issuer, audience,
masa berlaku, `email_verified`, `email`, dan `sub`). Email dinormalisasi sebelum
dicocokkan; klien tidak dapat menetapkan `google_id` dengan mengirim subject
terpisah. Jika token tidak cocok, subject sudah dipakai akun lain, OTP salah,
atau OTP kedaluwarsa, transaksi tidak mengganti email maupun Google ID.
Kegagalan token tidak menghabiskan percobaan OTP; kode salah menambah penghitung
percobaan, dan challenge dihapus setelah batas lima percobaan atau masa berlaku
habis.

Response sukses untuk penggantian Google:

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
    "nomor_telepon": null,
    "nomor_telepon_verified_at": null
  }
}
```

Setelah sukses, Google ID lama tidak lagi cocok dengan akun Finance sehingga
login dengan Google lama membalas `404`; Google baru dapat dipakai login melalui
`POST /api/auth/google`. Sanctum token sesi yang sedang aktif tidak diganti oleh
request ini.

| Status | Arti dan tindakan klien |
|---|---|
| `200` | Verifikasi berhasil. Terapkan `contact`; jika `google_sign_in_replaced` true, tetap gunakan login Google dan jangan tampilkan reset-password wajib. |
| `401` | Sanctum sesi tidak valid, atau Google ID token invalid/kedaluwarsa. Jangan ubah state; login ulang atau minta Google Sign-In baru sesuai pesannya. |
| `422` | OTP/field tidak valid, `google_id_token` belum dikirim untuk akun Google, email token tidak cocok, atau Google ID sudah dipakai. (Catatan: Backend secara otomatis membersihkan pendaftaran mangkrak/kedaluwarsa untuk mencegah konflik ghost record). Tampilkan `errors`; jangan buang tantangan OTP. |
| `429` | Batas verifikasi tercapai; hormati `Retry-After` dan jangan retry otomatis. |
| `503` | Google key service sementara tidak tersedia; minta pengguna mencoba lagi, tanpa mengubah kontak aktif. |

Untuk akun lokal (`google_id` null), kirim `{ "type": "email", "code": "..." }`
tanpa `google_id_token`. Password yang sudah dipakai akun tetap berlaku dengan
email baru. Verifikasi nomor telepon juga tidak memerlukan atau mengganti Google
ID.

```json
POST /api/account/contact-verifications/verify
{ "type": "phone", "code": "481926" }

200 OK
{ "status": "verified", "type": "phone", "contact": { "...": "kontak akun" } }
```

`POST /api/account/contact-verifications` menerima `{ "type": "email|phone",
"value": "..." }` untuk meminta OTP, termasuk memverifikasi ulang kontak lama
yang belum memiliki status verifikasi. Kirim ulang dengan
`POST /api/account/contact-verifications/resend` dan body `{ "type": "email|phone" }`.
`GET /api/account/contact-verifications` mengembalikan tujuan tertutup dan waktu
kedaluwarsa tantangan yang masih aktif. Batas kirim adalah 3 kali per 15 menit
per user dan 5 kali per menit per IP; verifikasi dibatasi 10 kali per menit per IP.
Jika email/nomor sudah digunakan akun lain, API membalas **422**. Jangan kirim
kode OTP ke klien atau menyimpan kode plaintext. Hanya satu tantangan kontak
yang aktif per user; meminta OTP untuk metode lain membatalkan tantangan sebelumnya.
Kontak yang sedang menunggu verifikasi juga tidak dapat dipakai untuk pendaftaran
akun baru sampai tantangan tersebut kedaluwarsa atau diganti.

### Integrasi web berbasis session

Vue/Flutter yang memakai API tetap menggunakan route `/api/...` dan Bearer
token. Web Laravel yang memakai session menggunakan route tanpa prefix `/api`,
session login, dan `X-CSRF-TOKEN`: `PATCH /account` serta
`POST /account/contact-verifications`,
`POST /account/contact-verifications/resend`, dan
`POST /account/contact-verifications/verify`. Kirim
`Accept: application/json` untuk request AJAX agar memperoleh response JSON
(`202` saat OTP dikirim); tanpa header itu, route mengembalikan redirect dan
status melalui session. `GET /account` memuat profil serta tantangan yang masih
aktif untuk ditampilkan di halaman akun. Web harus menampilkan input OTP setelah
`202` dan hanya menampilkan kontak baru setelah verifikasi sukses `200`.
Untuk perubahan email akun Google, kirim `google_id_token` akun Google baru
bersama OTP pada request verifikasi. Email pada Google token harus cocok dengan
email tujuan; Google ID akun akan diganti tanpa meminta password lokal. Untuk
request session, sertakan field yang sama pada form POST, bersama session login
dan `X-CSRF-TOKEN`; jika memakai `Accept: application/json`, response mengikuti
kontrak JSON di atas.

Urutan web:

1. `PATCH /account` memulai tantangan email dan mengembalikan `202`.
2. Tampilkan alamat tujuan OTP yang dimasking dan input kode; email lama tetap
   kontak aktif selama challenge pending.
3. Jika akun memiliki `google_id`, gunakan Google Sign-In yang memiliki audience
   `GOOGLE_CLIENT_ID` untuk mengambil ID token dari Google account baru. Email di
   token harus sama dengan email tujuan OTP. Email/subject dari input form bukan
   bukti kepemilikan.
4. Kirim form `type=email`, `code`, dan `google_id_token` ke
   `POST /account/contact-verifications/verify`. Sukses AJAX memberi `200` dan
   `google_sign_in_replaced: true`; tanpa `Accept: application/json`, redirect
   membawa flash status `email-verified-google-sign-in-replaced`.
5. Tampilkan notifikasi bahwa Google baru aktif, lalu render email dari response.
   Jangan arahkan ke reset password dan jangan menghapus sesi web yang sedang
   aktif.

**Status halaman web repository:** route backend dan flash notification sudah
tersedia, tetapi halaman akun Blade saat ini belum menyediakan seluruh UI
interaktif untuk input OTP serta pengambilan/pengiriman Google ID token baru.
Frontend web harus melengkapi kontrol tersebut sebelum alur ini dapat dipakai
end-to-end dari halaman akun.

Endpoint penautan/switch Google umum tetap tidak tersedia. Dalam alur perubahan
email terverifikasi, akun Google dapat mengganti identitasnya secara terbatas
dengan ID token Google yang emailnya sama dengan email tujuan OTP. Ini tidak
mengubah kebijakan akun lokal dan tidak mengizinkan penautan hanya berdasarkan
kesamaan email.

Pemulihan password WhatsApp memerlukan akun yang sudah menyelesaikan verifikasi
akun dan tidak memiliki `google_id`. Untuk nomor lama dengan
`nomor_telepon_verified_at` kosong, OTP pemulihan dikirim ke nomor yang tercatat;
nomor baru ditandai terverifikasi hanya setelah kode benar. Kode salah atau
kedaluwarsa tidak mengubah status verifikasi nomor.

> Tidak ada field `password` di endpoint ini — ubah password lewat halaman web Breeze.
> Mata uang dasar aplikasi dan default akun baru adalah USD. Nominal yang
> dikirim untuk penulisan (`jumlah`, `saldo`, atau nominal target) dinyatakan
> dalam mata uang preferensi akun; backend mengonversinya ke USD sebelum
> menyimpan. Field uang yang sudah ada pada response tetap bernilai USD demi
> kompatibilitas. Response finansial juga menyertakan field `*_money` berisi
> nilai dasar USD, nilai tampilan sesuai preferensi akun, kode mata uang, dan
> kurs yang digunakan. Nilai `display_amount` dibulatkan ke digit minor mata uang
> (IDR tanpa desimal; USD/EUR dua desimal).

`GET /api/currency/rates` mengembalikan objek berkunci kode mata uang, misalnya
`{ "USD": 1, "IDR": 16000, "EUR": 0.91 }`. Kurs menyatakan jumlah unit mata
uang per 1 USD; kurs terbaru yang diterbitkan bersumber dari Frankfurter dan
di-cache sesuai konfigurasi. Jika provider gagal, backend memakai kurs cache
terakhir atau kurs cadangan.

Contoh objek uang:

```json
{
  "base_amount": 100,
  "base_currency": "USD",
  "display_amount": 91.43,
  "display_currency": "EUR",
  "rate": { "from": "USD", "to": "EUR", "value": 0.9142857143 }
}
```

---

## 2. Dashboard

| Method | Endpoint | Deskripsi |
|---|---|---|
| GET | `/dashboard/summary` | Ringkasan bulan berjalan (tanpa wrapper `data`) |

```json
200 OK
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
  "pengeluaran_per_kategori": [ {
    "id_kategori": 2, "nama_kategori": "Makan", "total": 25,
    "total_money": { "...": "objek uang" }
  } ],
  "target_tabungan": [ { "id_target": 1, "nama_target": "...", "progress": 1.33, "tercapai": false } ]
}
```

Baris **transfer tidak dihitung** sebagai pemasukan/pengeluaran bulanan.
Field nominal dashboard lainnya (`saldo_dompet`, `jumlah_terkumpul`, dan
`nominal_target`) memiliki field pasangan berakhiran `_money`.
Nilai `progress` adalah persentase 0–100 (contoh `1.33` berarti 1,33%).

---

## 3. Dompet

| Method | Endpoint | Deskripsi |
|---|---|---|
| GET | `/dompet?page=1` | Daftar dompet (**paginated**, `per_page` tetap 10) |
| POST | `/dompet` | Tambah dompet |
| GET | `/dompet/{id}` | Detail dompet + riwayat mutasi |
| PATCH | `/dompet/{id}/manage` | Ubah data dompet / edit saldo |
| PATCH | `/dompet/{id}/toggle-transfer` | Aktif/nonaktifkan sebagai penerima transfer |
| DELETE | `/dompet/{id}?force=1` | Hapus dompet |

**POST `/dompet`** — `nama_dompet` (wajib), `jenis` wajib `physical`/`digital`/`bank`
(default `digital`), `deskripsi`, `warna` (`brand`/`income`/`warn`/`expense`/`dark`/`#rrggbb`),
dan **salah satu** dari `saldo` atau `saldo_awal`.

```json
201 Created  { "message": "Dompet berhasil ditambahkan." }
```

**GET `/dompet`** membalas objek paginator Laravel — kunci `data[]`, `current_page`,
`per_page`, `total`, `links[]`, dll. Setiap dompet mempertahankan field nominal
dasar USD dan menambahkan `saldo_money` serta `saldo_awal_money`. **Tidak ada key
`meta`** (bukan API Resource). Response detail `/dompet/{id}` menggunakan format
nominal uang yang sama.

**PATCH `/dompet/{id}/manage`** mewajibkan `nama_dompet`, `jenis`, `warna`, `saldo`.

```json
200 OK  { "status": "wallet-updated" }
```

**DELETE `/dompet/{id}`** → `422` bila masih ada riwayat transfer:

```json
{ "message": "Wallet tidak dapat dihapus karena masih memiliki riwayat transfer.", "transfer_count": 3 }
```

Tambahkan `?force=1` untuk memaksa (hanya bila transfer tidak menyentuh dompet user lain).
Sukses → `200 { "status": "wallet-deleted" }`.

**Catatan toggle:** hanya 1 dompet per user yang bisa `terima_transfer = true`.

---

## 4. Transfer Antar User

| Method | Endpoint | Deskripsi |
|---|---|---|
| GET | `/transfer/recipients/search?query=budi` | Cari penerima (maks 8 hasil) |
| POST | `/transfer` | Kirim transfer |

> ### ⚠️ Parameter pencarian adalah `query`, BUKAN `q`
> Mengirim `?q=budi` menghasilkan `query = ''` dan membalas **`200 []`** secara diam-diam
> (bukan error). Selalu pakai `?query=`.

```json
GET /api/transfer/recipients/search?query=budi

200 OK
[
  {
    "id_user": 5, "nama": "Budi Santoso", "email": "budi@mail.com",
    "is_banned": false, "has_any_wallet": true, "has_wallet": true,
    "wallets": [ { "id": 3, "name": "Dompet Budi" } ],
    "id_dompet_tujuan": 3, "id_dompet_tujuan_default": 3
  }
]
```

`id_dompet_tujuan` = `null` bila penerima belum mengaktifkan penerimaan transfer.
`wallets` hanya berisi dompet dengan `terima_transfer = true`.

```json
POST /api/transfer
{
  "id_dompet_asal": 1,
  "id_dompet_tujuan": 3,
  "jumlah": 100000.00,
  "tanggal_transfer": "2026-11-05 10:00:00",
  "catatan": "bayar hutang"
}

201 Created  { "message": "Transfer berhasil dikirim." }
```

Kegagalan: `422` validasi / saldo kurang / **duplikat 30 detik** (bukan 429),
`403` bila dompet tujuan belum aktif menerima transfer.

---

## 5. Transaksi

| Method | Endpoint | Deskripsi |
|---|---|---|
| GET | `/transactions` | Riwayat transaksi (**filter + pagination**) |
| POST | `/transactions` | Tambah transaksi |
| PATCH | `/transactions/{id}` | Ubah transaksi |
| DELETE | `/transactions/{id}` | Hapus transaksi |

**GET `/transactions`** menerima query param:

| Param | Tipe | Keterangan |
|---|---|---|
| `page` | int | Halaman (default 1) |
| `per_page` | int | 1–100, default 15 (nilai di luar rentang di-clamp) |
| `q` | string | Cari `nama_transaksi` (LIKE) |
| `jenis` | `pemasukan`/`pengeluaran` | Salah nilai → **422** |
| `id_dompet` | int | Filter dompet milik user |
| `id_kategori` | int | Filter kategori milik user |
| `tanggal_mulai` | date | `tanggal >=` |
| `tanggal_selesai` | date | `tanggal <=`, harus `>= tanggal_mulai` |

```json
GET /api/transactions?page=1&per_page=2&jenis=pengeluaran

200 OK  (objek paginator, sama seperti /dompet)
{
  "current_page": 1, "per_page": 2, "total": 4, "last_page": 2,
  "data": [
    { "id": 2, "name": "Makan Siang", "type": "expense", "category": "Makan",
      "wallet": "Dompet Utama", "to": null, "amount": 25,
      "amount_money": {
        "base_amount": 25, "base_currency": "USD",
        "display_amount": 22.86, "display_currency": "EUR",
        "rate": { "from": "USD", "to": "EUR", "value": 0.9142857143 }
      },
      "date": "2026-11-05", "jenis": "pengeluaran", "icon": "utensils" }
  ]
}
```

`type` = `income` / `expense` / `transfer`. `icon` = `transfer` | ikon kategori | fallback.
`amount` tetap USD; gunakan `amount_money` untuk nilai USD dan nilai tampilan.

```json
POST /api/transactions
{
  "id_dompet": 1,
  "id_kategori": 2,
  "nama_transaksi": "Makan siang",
  "jumlah": 25000,
  "jenis": "pengeluaran",
  "tanggal": "2026-11-05 12:00:00"
}

201 Created  { "message": "Transaksi berhasil dicatat." }
```

Semua 6 field wajib. `id_kategori` harus bertipe sama dengan `jenis`.
`PATCH` membalas **200** `{ "message": "Transaksi berhasil diubah." }`.
Transaksi hasil transfer → **405** saat diubah/dihapus.

---

## 6. Kategori Transaksi

| Method | Endpoint | Deskripsi |
|---|---|---|
| GET | `/categories` | Daftar kategori + jumlah transaksi |
| POST | `/categories` | Tambah kategori (`nama_kategori`, `jenis`, `icon`) |
| PATCH | `/categories/{id}` | Ubah kategori |
| DELETE | `/categories/{id}` | Hapus kategori (422 jika masih dipakai transaksi) |

```json
GET /api/categories

200 OK
[ { "id": 1, "name": "Gaji", "type": "income", "icon": "landmark", "count": 1 } ]
```

`POST` membalas **201** `{ "message": "...", "kategori": { ... } }` — satu-satunya
endpoint create yang mengembalikan objek.

---

## 7. Target Tabungan

| Method | Endpoint | Deskripsi |
|---|---|---|
| GET | `/saving` | Daftar target + `progress` & `achieved` |
| POST | `/saving` | Buat target |
| PATCH | `/saving/{id}` | Ubah target |
| DELETE | `/saving/{id}` | Hapus target |

```json
GET /api/saving

200 OK
[
  { "id": 1, "name": "Beli Laptop", "note": "Upgrade", "wallet": "Dompet Tabungan",
    "saved": 100, "saved_money": { "...": "objek uang" },
    "target": 200, "target_money": { "...": "objek uang" },
    "progress": 50, "achieved": false }
]
```

`POST` — `id_dompet`, `nama_target`, `nominal_target` wajib; `deskripsi`,
`initial_savings` opsional → **201** `{ "message": "Target tabungan berhasil dibuat." }`

`PATCH` — field sama dengan POST → **200** `{ "message": "Target tabungan berhasil diubah." }`

---

## 8. Notifikasi

| Method | Endpoint | Deskripsi |
|---|---|---|
| GET | `/notifications?read=0` | Daftar notifikasi (terbaru di atas), filter `read` opsional |
| PATCH | `/notifications/{id}/read` | Tandai satu sudah dibaca |
| PATCH | `/notifications/read-all` | Tandai semua sudah dibaca |

```json
GET /api/notifications?read=0

200 OK
[
  { "id": 101, "type": "saving", "title": "Savings goal reached",
    "text": "Target Liburan telah tercapai.",
    "amount_money": { "...": "objek uang atau null bila tidak ada nominal" },
    "scope": "2 jam yang lalu", "read": false }
]
```

`type` = `saving` | `transfer` | `transaction`. `read` = `true`/`false`.
`?read=1` → hanya yang sudah dibaca, `?read=0` → hanya yang belum (untuk badge).
`PATCH .../read` dan `.../read-all` membalas **200** `{ "success": true }`.

---

## Format Error

| Kode | Arti | Penanganan |
|---|---|---|
| **401** | Token hilang/salah → `{"message":"Unauthenticated."}` | Login ulang |
| **403** | Dompet tujuan tidak aktif menerima transfer | Minta penerima mengaktifkan |
| **404** | Data tidak ada / bukan milik user | Cek ID |
| **405** | Transaksi transfer diubah/dihapus | Tidak bisa — memang immutable |
| **419** | **URL tanpa prefix `/api`** → CSRF token mismatch | Perbaiki base URL |
| **422** | Validasi / saldo kurang / duplikat 30 detik / OTP salah atau kedaluwarsa / rate limit login | Baca `errors` |
| **409** | Email akun Google digunakan untuk reset password | Arahkan ke Google Sign-In |
| **409** | Email sudah digunakan akun Finance lain saat registrasi Google | Masuk menggunakan metode akun yang sudah ada |
| **503** | Pengiriman OTP registrasi/reset email gagal atau Fonnte belum dikonfigurasi | Periksa konfigurasi provider dan log |
| **429** | Throttle endpoint (mis. pemulihan nomor telepon) | Tunggu sesuai `Retry-After`, lalu coba kembali |
| **403** | (Apache XAMPP di port 8000) | Pakai port 8003 |

Format 422:

```json
{ "message": "...", "errors": { "jumlah": ["Saldo dompet tidak mencukupi..."] } }
```

> Proteksi kiriman kembar (tap ganda) dan rate limit login memakai
> `ValidationException` → **422**. Route yang secara eksplisit memakai middleware
> `throttle` dapat membalas **429**.

## Endpoint utama (daftar ringkas)

```
POST   /api/login                          (publik)
POST   /api/forgot-password/phone          (minta OTP WhatsApp)
POST   /api/forgot-password/phone/verify   (verifikasi OTP)
POST   /api/reset-password/phone           (setel password baru)
POST   /api/logout
GET    /api/user
GET    /api/account
PATCH  /api/account
GET    /api/account/contact-verifications
POST   /api/account/contact-verifications
POST   /api/account/contact-verifications/resend
POST   /api/account/contact-verifications/verify
PATCH  /api/account/currency
POST   /api/account/avatar
DELETE /api/account/avatar
GET    /api/dashboard/summary
GET    /api/dompet                          ?page=
POST   /api/dompet
GET    /api/dompet/{id}
PATCH  /api/dompet/{id}/manage
PATCH  /api/dompet/{id}/toggle-transfer
DELETE /api/dompet/{id}                     ?force=1
GET    /api/transfer/recipients/search      ?query=
POST   /api/transfer
GET    /api/transactions                    ?page=&per_page=&q=&jenis=&id_dompet=&id_kategori=&tanggal_mulai=&tanggal_selesai=
POST   /api/transactions
PATCH  /api/transactions/{id}
DELETE /api/transactions/{id}
GET    /api/categories
POST   /api/categories
PATCH  /api/categories/{id}
DELETE /api/categories/{id}
GET    /api/saving
POST   /api/saving
PATCH  /api/saving/{id}
DELETE /api/saving/{id}
GET    /api/notifications                   ?read=0|1
PATCH  /api/notifications/{id}/read
PATCH  /api/notifications/read-all
```
