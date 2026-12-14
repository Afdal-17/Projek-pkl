# Panduan Integrasi Google Sign-In Mobile

Panduan ini menjelaskan implementasi backend yang berlaku untuk endpoint
`POST /api/auth/google`, konfigurasi Google Cloud, kontrak Flutter, serta langkah
migrasi dan pengujian. Kode sumber di repository adalah acuan implementasi.

## Ringkasan

Sebelumnya endpoint mobile mempercayai `email` dan `google_id` yang dikirim
klien. Sekarang endpoint mewajibkan Google ID token, memverifikasi token di
backend, lalu mengambil identitas dari klaim token yang sudah diverifikasi.
Token Sanctum hanya diterbitkan untuk akun yang aktif, sudah menyelesaikan OTP,
dan tidak sedang diblokir.

Alur OAuth web Socialite tetap memakai `GOOGLE_CLIENT_ID`,
`GOOGLE_CLIENT_SECRET`, dan `GOOGLE_REDIRECT_URI` seperti sebelumnya.
Callback web juga hanya login dengan Google ID yang sudah terdaftar. Email yang
cocok dengan akun lokal tidak menautkan atau mengautentikasi akun otomatis.
Endpoint link/relink umum dan auto-link ke akun lokal telah dinonaktifkan;
registrasi Google tetap membuat akun mandiri. Pengecualian terbatas berlaku
ketika pengguna yang sudah login mengganti email: setelah OTP, pengguna juga
memverifikasi Google ID token baru yang emailnya cocok dengan email tujuan.
Backend mengganti Google ID lama; Google lama tidak bisa login lagi dan
pengguna tidak perlu membuat password lokal.

## Alur perubahan email akun Google

Perubahan email akun Google bukan endpoint link/relink umum. Pengguna harus
memiliki sesi Finance yang sah, lalu membuktikan dua hal secara terpisah:
kepemilikan email baru melalui OTP dan kepemilikan Google account baru melalui
Google ID token. Urutannya:

1. `PATCH /api/account` membuat challenge OTP email dan membalas `202`.
   Kontak lama dan Google ID lama tetap aktif selama challenge belum berhasil.
2. Klien memperoleh Google ID token dari Google account yang emailnya sama
   dengan email tujuan OTP. Email dan `sub` tidak boleh dikirim sebagai field
   kepercayaan terpisah.
3. `POST /api/account/contact-verifications/verify` mengirim `type`, `code`,
   `google_id_token`, serta autentikasi sesi Finance yang sudah ada.
4. Backend memvalidasi OTP, signature/issuer/audience/masa berlaku token,
   `email_verified`, kecocokan email, dan keunikan `sub`; dalam satu transaksi
   backend mengubah email, timestamp verifikasi, dan `google_id`.
5. Response `200` memberi `google_sign_in_replaced: true`. Google ID lama tidak
   lagi dapat login (`404`); Google baru dapat login tanpa membuat password
   lokal. Sesi Finance yang sedang aktif tetap berlaku.

Jika validasi token gagal atau email tidak cocok, endpoint tidak mengubah email
atau Google ID. Challenge OTP tetap dapat dicoba lagi sampai kedaluwarsa. Akun
lokal tanpa `google_id` tidak mengirim `google_id_token`; password yang sudah
ada tetap berlaku setelah email diubah. Verifikasi ulang email yang sama dan
perubahan nomor telepon juga tidak mengganti Google ID.

Lihat contoh payload, response, error, dan kewajiban UI pada
[kontrak API](./API_DOCUMENTATION.md),
[panduan frontend web](./FRONTEND_CONFIGURATION.md), serta
[panduan integrasi mobile](./MOBILE_INTEGRATION.md).

## Konfigurasi Google

- Atur Flutter `serverClientId` menggunakan **Web Client ID**.
- Web Client ID harus berasal dari Google Cloud Project yang sama dengan OAuth
  Client Android (package name + SHA-1).
- Backend memakai Web Client ID yang sama pada `GOOGLE_CLIENT_ID`; backend tidak
  memerlukan Android Client ID di environment.
- Jangan menaruh `GOOGLE_CLIENT_SECRET` di aplikasi mobile atau membagikan file
  `.env`.
- Verifikasi TLS untuk mengambil kunci Google harus aktif di production.

Tidak ada variabel `GOOGLE_MOBILE_CLIENT_ID`: audience ID token mobile adalah
Web Client ID yang dipakai sebagai `serverClientId`.

Google ID token hanya dikirim sebagai bukti ke `POST /api/auth/google`; token
tersebut bukan token sesi. Klien harus menyimpan token Sanctum dari response
sukses dan tidak membuat sesi ketika backend mengembalikan error.

**Status source Flutter saat ini:** `Mobile/lib/services/auth_service.dart`
masih menyimpan Google ID token secara lokal dan belum menukarnya melalui
endpoint backend. Karena itu, aturan backend belum ditegakkan oleh alur login
Google mobile sampai integrasi klien diperbarui. Dokumentasi ini tidak berarti
implementasi mobile saat ini sudah memenuhi kontrak tersebut.

## Kontrak API Mobile

```http
POST /api/auth/google
Content-Type: application/json
Accept: application/json

{
  "id_token": "<Google ID token>",
  "mode": "login"
}
```

`mode` wajib berisi `login` atau `register`. Jangan mengirim `email`,
`google_id`, `nama`, atau `avatar_path` sebagai bukti identitas; backend hanya
menggunakan klaim token yang telah diverifikasi.

### Respons

| Status | Perilaku |
|---|---|
| 200 | Login berhasil; respons berisi Sanctum `token` dan data user yang diizinkan |
| 201 | Registrasi baru; akun dibuat pending dan OTP dikirim. Verifikasi OTP sebelum menyimpan token |
| 401 | Token invalid, kedaluwarsa, issuer/audience tidak cocok, atau email Google belum terverifikasi |
| 403 | Akun diblokir atau tidak aktif |
| 404 | `mode=login`, tetapi Google ID belum terdaftar; kesamaan email dengan akun lokal tidak cukup untuk login |
| 409 | Email telah dipakai akun Finance lain saat `mode=register`, atau akun belum menyelesaikan OTP |
| 422 | `id_token` atau `mode` tidak valid/tidak dikirim |
| 429 | Batas 10 request per menit per IP tercapai |
| 503 | Kunci Google atau pengiriman OTP sementara tidak tersedia |

Respons `201` berisi `user_id` dan `email`; klien melanjutkan ke
`POST /api/register/verify-otp`. Jika pengiriman OTP gagal, respons `503`
menyertakan `user_id` karena akun pending tetap tersimpan; klien dapat memakai
`POST /api/register/resend-otp`. Jangan menyimpan token Sanctum sebelum OTP
terverifikasi dan endpoint mengembalikan token.

Akun aktif yang sudah tertaut ke Google ID yang sama dapat login. Login mencari
akun hanya berdasarkan Google ID (`sub`), bukan email. Jika email Google sudah
dipakai akun Finance, login tidak menghubungkan akun otomatis; `mode=login`
membalas `404`, sedangkan `mode=register` membalas `409` tanpa membuat akun atau
mengirim OTP. Pengguna harus login dengan metode akun yang sudah ada. Endpoint
penautan/relink Google umum tidak tersedia. Saat email Finance akun Google
berubah, verifikasi email juga harus menyertakan Google ID token baru yang
emailnya sama dengan tujuan OTP; backend mengganti identitas Google secara
atomik.

## Verifikasi Token

`GoogleIdTokenVerifier` memverifikasi tanda tangan RS256 dengan JWKS resmi Google,
lalu memeriksa:

- issuer Google yang diizinkan;
- audience yang sama persis dengan `GOOGLE_CLIENT_ID`;
- `exp`, `iat`, `sub`, dan email;
- `email_verified` bernilai boolean `true`.

JWKS disimpan di cache selama 24 jam. Cache hanya diambil ulang saat `kid` tidak
dikenal; signature invalid untuk `kid` yang sudah dikenal ditolak tanpa
menghapus cache atau membuat permintaan JWKS tambahan. Error internal dicatat di
log, sementara respons klien tidak memuat detail exception.

## Tautan Akun, OTP, dan Data User

- `sub` token menjadi `google_id`; email dinormalisasi ke huruf kecil.
- Akun baru dibuat dengan status pending dan mengikuti alur OTP yang sudah ada.
- Login hanya mencocokkan Google ID; kesamaan email tidak menautkan akun otomatis.
- Endpoint link dan switch Google umum telah dihapus. Saat email Finance akun
  Google diubah, `google_id` diganti hanya jika OTP dan Google ID token baru
  dengan email yang sama berhasil diverifikasi.
- **Pembersihan Otomatis Akun Pending (`removeExpiredPendingUsers`)**: Pendaftaran mangkrak atau terbengkalai yang sudah kedaluwarsa otomatis dibersihkan saat registrasi, login Google, dan perubahan profil/email. Ini mencegah error konflik *"Akun Google ini sudah digunakan oleh akun Finance lain"* akibat sisa percobaan pendaftaran lama.
- **Validasi Unik Nickname/Nama (`nama`)**: Nama atau nickname akun wajib unik di database. Pendaftaran manual/lokal dan pembaruan profil yang menggunakan nama kembar akan ditolak dengan error `422 Unprocessable Content`. Untuk pendaftaran via Google yang namanya sudah dipakai user lain, sistem secara otomatis menambahkan nomor suffix unik di belakangnya dan memberikan pesan `warning` kepada pengguna.
- Akun yang masa blokirnya telah lewat 30 hari dibuka kembali sebelum pemeriksaan
  status login.
- Respons login hanya memuat field profil yang diperlukan; field internal user
  tidak diserialisasi seluruhnya.
- Route Google mobile dibatasi 10 request per menit per IP.

Migration menambahkan unique index nullable pada `user.google_id`. Sebelum
menjalankan migration pada database yang sudah berisi data, periksa duplikasi:

```sql
SELECT google_id, COUNT(*)
FROM user
WHERE google_id IS NOT NULL
GROUP BY google_id
HAVING COUNT(*) > 1;
```

Jika query menemukan duplikasi, selesaikan penautan datanya secara manual
sebelum migration. Migration sengaja berhenti dengan pesan jelas dan tidak
menghapus atau menggabungkan akun otomatis.

## File yang Berubah

- [`app/Services/GoogleIdTokenVerifier.php`](../app/Services/GoogleIdTokenVerifier.php) — verifikasi tanda tangan dan klaim ID token.
- [`app/Http/Controllers/Auth/GoogleAuthController.php`](../app/Http/Controllers/Auth/GoogleAuthController.php) — login Google, registrasi mandiri, dan verifikasi token.
- [`routes/api.php`](../routes/api.php) — rate limit endpoint Google mobile.
- [`database/migrations/2026_11_19_120000_add_unique_google_id_to_user_table.php`](../database/migrations/2026_11_19_120000_add_unique_google_id_to_user_table.php) — unique index Google ID dengan preflight duplikasi.
- [`composer.json`](../composer.json) dan [`composer.lock`](../composer.lock) — dependensi langsung `firebase/php-jwt`.
- [`tests/Feature/Auth/GoogleMobileAuthTest.php`](../tests/Feature/Auth/GoogleMobileAuthTest.php) — tes verifier dan endpoint mobile.
- [`docs/MOBILE_INTEGRATION.md`](./MOBILE_INTEGRATION.md) — request/response dan panduan Flutter.

## Instalasi dan Verifikasi

Dari direktori `BE`:

```bash
composer install
php artisan migrate --force
php artisan test --filter=GoogleMobileAuthTest
php artisan test --filter=GoogleAndPhoneAuthTest
```

Tes API Google mencakup audience salah, token kedaluwarsa, email belum diverifikasi,
signature invalid, refresh JWKS hanya untuk `kid` baru, pengabaian profil mentah,
endpoint link yang dihapus, registrasi OTP, serta login setelah masa blokir berakhir.

