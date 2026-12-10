# Checklist Deploy — Finance App

Dokumen ini melengkapi perbaikan yang **sudah ada di kode** (lihat bagian akhir).
Sisanya adalah tindakan **saat deploy** yang tidak bisa dikerjakan dari repo.

---

## 1. Environment (.env di server)

Salin `.env.example` ke `.env` di server, lalu **wajib** ubah:

| Variabel | Nilai production | Alasan |
|---|---|---|
| `APP_ENV` | `production` | Mode produksi resmi framework |
| `APP_DEBUG` | `false` | **KRITIS** — `true` menampilkan kredensial DB + isi config di halaman error ke siapa pun |
| `APP_KEY` | dihasilkan `php artisan key:generate` di server | Jangan pakai key lokal |
| `APP_URL` | `https://domain-anda.com` | Dipakai URL aplikasi dan redirect callback OAuth Google |
| `SESSION_SECURE_COOKIE` | `true` | Cookie login tidak boleh dikirim lewat HTTP polos |
| `TRUSTED_PROXIES` | IP proxy/nginx (mis. `127.0.0.1`) | Agar app tahu aslinya HTTPS di balik reverse proxy |
| `LOG_LEVEL` | `warning` | Log `debug` terlalu ramai & boros disk |
| `DB_USERNAME` / `DB_PASSWORD` | user DB khusus **bukan** `root` | Batasi hak database aplikasi |
| `MAIL_*`, `FONNTE_TOKEN`, `GOOGLE_CLIENT_SECRET` | nilai asli dari **rotasi baru** | Lihat bagian 4 |

## 2. Langkah perintah di server

```bash
composer install --no-dev --optimize-autoloader
npm ci && npm run build          # aset Vite (public/build)
php artisan migrate --force       # termasuk perubahan default mata uang USD dan sessions
php artisan storage:link          # public/storage untuk avatar dan file publik
php artisan config:cache
php artisan route:cache
php artisan view:cache
```

- Migrasi mengubah default `mata_uang` untuk akun baru menjadi `USD`; preferensi
  yang sudah tersimpan pada akun lama tetap dipertahankan.
- Migrasi `2026_11_18_000000_convert_financial_data_to_usd_base` mengubah data
  finansial lama berbasis IDR menjadi USD memakai satu snapshot kurs USD/IDR,
  lalu memperbesar presisi nominal menjadi 8 desimal. Backup database sebelum
  menjalankannya. Jika migrasi pernah gagal setelah snapshot kurs dibuat, deploy
  kode migrasi terbaru lalu jalankan `php artisan migrate --force` lagi; migrasi
  akan mengenali snapshot tersebut dan tidak mengonversi nominal dua kali.
  Jangan menghapus tabel `currency_base_migration_rates` secara manual. Periksa
  `php artisan migrate:status`; migrasi yang berstatus `Ran` tidak perlu dijalankan
  ulang.
- **Docroot harus folder `public/`** — jangan pernah menaruh project root di web root
  (`index.php`, `.env`, `storage/` akan terekspos).
- `php artisan storage:link` harus membuat `public/storage` mengarah ke
  `storage/app/public`; diperlukan agar avatar yang diunggah dapat ditampilkan.
- `chmod`/`chown` agar `storage/` dan `bootstrap/cache/` dapat ditulis user web server.
- **Jangan jalankan `php artisan db:seed` di production** — `DatabaseSeeder` membuat
  akun `admin@finance.test` dengan password `password` (akun demo).

## 3. HTTPS

- Pasang sertifikat (Let's Encrypt / dll) dan paksa redirect HTTP → HTTPS di nginx.
- Dengan `TRUSTED_PROXIES` + `SESSION_SECURE_COOKIE=true`, header
  `Strict-Transport-Security` akan otomatis dikirim oleh aplikasi (via `SecurityHeaders`).

## 4. Rotasi rahasia (repo GitHub publik: https://github.com/Afdal-17/Projek-pkl)

Nilai `GOOGLE_CLIENT_SECRET` dan `FONNTE_TOKEN` pernah terlihat saat konfigurasi
dibagikan. Perlakukan keduanya sebagai terekspos dan rotasi meskipun `.env` tidak
ter-commit. `GOOGLE_CLIENT_ID` biasanya bukan rahasia; yang wajib diganti adalah
client secret. Jangan mengirim nilai pengganti melalui chat, issue, atau screenshot.

Urutan rotasi:

1. **Google OAuth:** buka project yang benar di Google Cloud Console → **APIs &
   Services → Credentials**. Buat/generate secret baru untuk OAuth client yang
   digunakan. Jika secret tidak dapat dirotasi pada client tersebut, buat OAuth
   client pengganti dengan tipe dan authorized redirect URI/origin yang sama.
   Perbarui `GOOGLE_CLIENT_SECRET` (dan `GOOGLE_CLIENT_ID` jika client baru dibuat)
   di `.env`, uji login Google, lalu cabut/hapus secret atau client lama.
2. **Fonnte:** buka dashboard Fonnte, buat/regenerate token API, ganti `FONNTE_TOKEN`
   di `.env`, uji kirim OTP/pesan, lalu cabut token lama.
3. Bersihkan cache konfigurasi dan bangun ulang cache production:

   ```bash
   php artisan config:clear
   php artisan config:cache
   ```

   Restart proses PHP/queue worker yang berjalan agar memakai konfigurasi baru.
4. Periksa aktivitas login/pengiriman pesan di provider. Jika ada penggunaan yang
   tidak dikenal, hubungi dukungan provider dan lakukan tindakan pemulihan akun.

Rotasi tambahan yang tetap disarankan:

- [ ] Password app Gmail (app password) untuk `MAIL_PASSWORD`
- [ ] Password akun `admin@finance.test` / `user@finance.test` jika pernah dipakai di luar

`GOOGLE_SSL_VERIFY` sebaiknya `true` agar koneksi HTTPS memvalidasi sertifikat
server. Jangan menonaktifkannya untuk production.

## 5. Pemantauan pasca-deploy

- [ ] Buka URL yang sengaja salah (mis. `/route-tidak-ada`) — pastikan **tidak** ada
      tampilan debug/stack trace (harus halaman 404 polos).
- [ ] Uji `POST /login` 7x berturut-turut → harus kena rate limit (429) setelah 6 percobaan/menit.
- [ ] Uji lupa password untuk email yang **tidak terdaftar** dan yang terdaftar →
      keduanya memberi response generik yang sama jika pengiriman berjalan.
- [ ] Uji email akun Google → API harus membalas `409` dengan
      `login_method: "google"`; web harus mengarahkan pengguna ke Google Sign-In.
- [ ] Uji Google ID baru dengan email yang cocok dengan akun lokal:
      login membalas `404`, registrasi membalas `409`, dan `google_id` akun lokal
      tetap tidak berubah; penautan Google tidak tersedia.
- [ ] Pastikan endpoint web dan API untuk link/relink Google sudah tidak
      terdaftar, dan Google ID yang masih tersimpan dapat login.
- [ ] Ganti email akun Google, verifikasi OTP dengan Google ID token baru yang
      emailnya cocok, lalu pastikan Google ID baru tersimpan, Google lama membalas
      `404`, dan Google baru dapat login tanpa reset password.
- [ ] Ulangi verifikasi dengan Google token yang emailnya berbeda dan token
      `sub` yang sudah dipakai akun lain; masing-masing harus `422` dan tidak
      boleh mengganti email maupun Google ID lama.
- [ ] Verifikasi email akun lokal tanpa `google_id` hanya memakai OTP; pastikan
      password lokal lama tetap dapat dipakai dengan email baru.
- [ ] Verifikasi ulang email yang sama dan ganti nomor telepon; pastikan Google ID
      tidak berubah dan tidak ada prompt reset password.
- [ ] Uji klien mobile: hanya token Sanctum dari response `/api/auth/google`
      dipakai sebagai Bearer; Google ID token atau fallback offline tidak boleh
      dianggap sesi backend.
- [ ] Setelah UI web selesai diintegrasikan, uji perubahan email dari halaman
      akun: OTP, pemilihan Google baru, CSRF/session, response replacement, dan
      login berikutnya dengan Google baru. Jangan tandai web flow siap jika UI
      masih belum mengirim OTP dan `google_id_token`.
- [ ] Uji email lokal → OTP diterima, kedaluwarsa setelah 10 menit, percobaan
      salah berhenti setelah 5 kali, dan OTP yang benar dapat mengubah password.
- [ ] Uji akun lokal berbasis nomor → OTP WhatsApp dapat dipakai untuk reset,
      termasuk pada form web dan API; pastikan Fonnte dikonfigurasi.
- [ ] Uji email provider gagal → API membalas `503`; kegagalan pengiriman tidak
      boleh dianggap sebagai OTP terkirim.
- [ ] Cek header respons: `X-Content-Type-Options: nosniff`, `X-Frame-Options: SAMEORIGIN`,
      `Referrer-Policy`.
- [ ] Pantau `storage/logs/laravel.log`.

---

## Perbaikan KODE yang sudah dikerjakan (batch ini)

1. **Throttle brute-force auth** — auth web diberi batas percobaan; endpoint
   pemulihan telepon API memakai `throttle:5,1` untuk request/reset kode dan
   `throttle:10,1` untuk verifikasi OTP (per IP). Throttle per nomor juga mencegah
   pengiriman ulang OTP terlalu cepat.
2. **Reset password via OTP** — akun lokal menerima OTP email enam digit, berlaku
   10 menit dengan maksimal 5 percobaan. Email yang tidak terdaftar menerima
   response generik. Akun Google sengaja dibedakan: API memberi `409` dengan
   `login_method: "google"` dan form web mengarahkan ke Google Sign-In. Kegagalan
   SMTP pada API menghasilkan `503` dan dicatat di log.
3. **Bug teks** — file `lang/en/passwords.php` dibuat; sebelumnya user melihat kunci
   mentah `passwords.sent` / `passwords.user` di halaman lupa password.
4. **Tabel `sessions` + `password_reset_tokens`** — `.env.example` memakai
   `SESSION_DRIVER=database` tetapi tabel `sessions` tidak pernah ada; setup baru akan
   error di setiap request. (Catatan: alur reset password app ini memakai cache, bukan
   tabel `password_reset_tokens` — klaim sebelumnya bahwa reset password pasti 500 adalah
   **salah**; tabel disiapkan untuk kompatibilitas standar Laravel.)
5. **Security headers global** — middleware baru `SecurityHeaders` (nosniff,
   X-Frame-Options, Referrer-Policy, Permissions-Policy, HSTS saat HTTPS).
6. **`TRUSTED_PROXIES`** — `bootstrap/app.php` kini membaca `config('app.trusted_proxies')`
   (aman saat `config:cache`) untuk mengenali HTTPS di balik reverse proxy.
7. **Mass-assignment `role`** — `role` dihapus dari `$fillable` User; pembuatan admin
   (seeder & fixture test) memakai `forceCreate`. Kode aplikasi tidak lagi bisa menaikkan
   role lewat input user dalam kondisi apa pun.
8. **Rate limit OTP registrasi API** — `POST /api/register/resend-otp` maksimal
   6 kirim per 15 menit per akun dan 10 request per menit per IP. Verifikasi OTP
   dibatasi 10 request per menit per IP.
9. **View demo dilepas** — `View::addLocation(views/demo)` dihapus; semua view demo
   sudah punya pasangan di `views/` utama (diverifikasi), mencegah render view lama
   tanpa dukungan multi-mata-uang.
10. **`platform-check` diaktifkan + `composer.lock` dirapikan** — ternyata bukan sekadar
    dimatikan tanpa alasan: `composer.lock` berisi 6 paket Symfony **v8.1** (butuh
    PHP ≥ 8.4.1) tercampur dengan inti Symfony v7.4 (PHP ≥ 8.2), plus `laravel/pint`
    v1.32 (butuh PHP ≥ 8.3) — pasti terpasang lewat `composer update --ignore-platform-req`.
    Akibatnya `platform-check` harus dimatikan agar app bisa jalan di PHP 8.2. Diperbaiki
    dengan menurunkan paket-paket itu ke seri 7.x yang kompatibel PHP 8.2
    (`composer update symfony/{clock,css-selector,event-dispatcher,string,translation,yaml}
    laravel/pint laravel/pail --with-all-dependencies`), sehingga `platform-check` bisa
    dinyalakan kembali. Laravel framework ikut naik patch 12.69.3 → 12.70.0.
    Catatan: **di server production, PHP harus ≥ 8.2** — sekarang proteksi ini aktif
    dan akan menolak berjalan di PHP yang terlalu lama (lebih baik error jelas daripada
    bug misterius).
11. **Bersih-bersih** — `a.txt`, `b.txt`, `c.txt`, `syntax.png` (screenshot bug lama yang
    sudah diperbaiki), `public/hot`, `storage/logs/laravel.log`, compiled view.

## Selesai dikerjakan (batch 2)

12. **Password policy lebih kuat** — `Password::defaults()` di `AppServiceProvider`
    kini mensyaratkan minimal 8 karakter + mengandung huruf **dan angka** (berlaku untuk
    registrasi, ganti password, dan reset). Teks petunjuk ditambahkan di 3 form terkait.
    Test yang memakai password lemah diperbarui (`password` → `password1`,
    `new-password` → `new-password1`). Catatan: user lama dengan password lemah tetap
    bisa login — aturan hanya berlaku saat mengganti/membuat password baru.

13. **Hapus akun sendiri tidak lagi error 500** — `ProfileController::destroy` kini
    menghapus semua transfer yang menyentuh dompet user (outgoing maupun incoming)
    lebih dulu dalam satu transaksi DB, sebelum user dihapus (cascade membersihkan
    dompet/transaksi/kategori/target/notifikasi). Konsekuensi yang disengaja: riwayat
    transfer pihak lain tetap ada sebagai baris transaksi dengan `id_transfer` NULL
    (FK `nullOnDelete`), dan saldo pihak lain tidak dihitung ulang.
    **Dua bug ditemukan saat pengerjaan:**
    - Urutan kritis: `Auth::logout()` harus dijalankan **sebelum** `$user->delete()` —
      `logout()` memutar `remember_token` lewat `$user->save()`, dan jika user sudah
      terhapus, `save()` justru INSERT dan menghidupkan kembali baris user (efek "zombie").
    - Test baru: `tests/Feature/AccountDeletionTest.php` (skenario cross-user transfer
      + password salah).

## Belum dikerjakan (butuh keputusan produk)

- Temuan SEDANG/RENDAH lainnya dari analisis lengkap (mis. bug Carbon `addDays(30)` di
  `CheckRole`, inkonsistensi cache store, dsb).
