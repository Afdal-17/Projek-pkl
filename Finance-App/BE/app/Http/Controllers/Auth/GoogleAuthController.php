<?php

namespace App\Http\Controllers\Auth;

use App\Http\Controllers\Controller;
use App\Models\User;
use App\Services\AccountContactVerificationService;
use App\Services\GoogleIdTokenVerifier;
use App\Services\OtpDeliveryException;
use App\Services\OtpService;
use Firebase\JWT\BeforeValidException;
use Firebase\JWT\ExpiredException;
use Illuminate\Database\QueryException;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Str;
use Illuminate\Validation\ValidationException;
use Laravel\Socialite\Facades\Socialite;
use RuntimeException;
use Throwable;
use UnexpectedValueException;

class GoogleAuthController extends Controller
{
    /**
     * Redirect the user to the Google authentication page.
     */
    public function redirectToGoogle(Request $request): RedirectResponse
    {
        $clientId = config('services.google.client_id');
        $clientSecret = config('services.google.client_secret');

        if (empty($clientId) || empty($clientSecret)) {
            return redirect()->route('login')->with('error', 'Google Sign-In belum dikonfigurasi. Silakan isi GOOGLE_CLIENT_ID dan GOOGLE_CLIENT_SECRET di file .env.');
        }

        $mode = $request->query('mode', 'login');
        session(['google_auth_mode' => $mode]);

        return Socialite::driver('google')->redirect();
    }

    /**
     * Obtain the user information from Google and authenticate.
     */
    public function handleGoogleCallback(): RedirectResponse
    {
        try {
            $googleUser = Socialite::driver('google')->user();
        } catch (Throwable $e) {
            return redirect()->route('login')->with('error', 'Gagal masuk dengan akun Google: '.$e->getMessage());
        }

        $mode = session()->pull('google_auth_mode', 'login');

        $email = $googleUser->getEmail();
        $email = \is_string($email) && trim($email) !== '' ? mb_strtolower(trim($email)) : null;
        $googleId = $googleUser->getId();

        app(AccountContactVerificationService::class)->removeExpiredPendingUsers($email, $googleId);

        $user = User::where('google_id', $googleId)->first();
        $emailOwner = $email
            ? User::query()->whereRaw('LOWER(email) = ?', [$email])->first()
            : null;

        if (! $user && $emailOwner) {
            return redirect()->route('login')
                ->with('error', 'Google ini tidak terdaftar untuk akun Finance tersebut. Masuk dengan metode akun yang sudah terdaftar; penautan Google tidak tersedia.');
        }

        // Jika user mencoba LOGIN dengan Google tetapi belum memiliki akun
        if ($mode === 'login' && ! $user) {
            return redirect()->route('register')->with('error', 'Akun Google Anda belum terdaftar. Silakan lakukan pendaftaran (register) terlebih dahulu.');
        }

        // Jika user melakukan REGISTER dengan Google dan belum ada akun
        if (! $user) {
            if (! empty($email)) {
                try {
                    app(AccountContactVerificationService::class)
                        ->assertAvailableForRegistration('email', $email);
                } catch (ValidationException) {
                    return redirect()->route('register')
                        ->with('error', 'Email Google ini sedang digunakan untuk verifikasi akun lain. Silakan coba lagi nanti atau gunakan email lain.');
                }
            }

            [$nama, $originalName, $nameAdjusted] = $this->resolveUniqueGoogleName(
                $googleUser->getName() ?: $googleUser->getNickname() ?: 'Google User'
            );

            $user = User::create([
                'nama' => $nama,
                'email' => $email,
                'google_id' => $googleId,
                'password' => Hash::make(Str::random(32)),
                'role' => 'user',
                'status' => false,
                'email_verified_at' => null,
                'mata_uang' => 'USD',
            ]);

            $warningMessage = $nameAdjusted
                ? 'Nama tampilan Google Anda ("' . $originalName . '") sudah digunakan oleh pengguna lain, sehingga sistem menyesuaikan nama Anda menjadi "' . $nama . '" agar tetap unik.'
                : null;

            if (! empty($email)) {
                // Register via Google: kirim kode OTP ke email, lalu ke halaman verifikasi OTP
                try {
                    app(OtpService::class)->kirim($user);
                    session()->put('otp_user_id', $user->id_user);

                    $redirect = redirect()->route('otp.show');
                    if ($warningMessage) {
                        $redirect->with('warning', $warningMessage);
                    }

                    return $redirect;
                } catch (Throwable $e) {
                    report($e);

                    return redirect()->route('login')->with('error', 'Akun Google berhasil dibuat, namun gagal mengirim kode OTP ke email Anda. Silakan masuk kembali dengan akun Google Anda.');
                }
            }

            // Fallback: email dari Google tidak tersedia → verifikasi langsung
            $user->forceFill([
                'email_verified_at' => now(),
                'status' => true,
                'otp_verified_at' => now(),
            ])->save();
        } else {
            // Jika akun sudah ada, perbarui google_id dan verifikasi jika belum
            if (! $user->google_id) {
                $user->google_id = $googleId;
            }
            if (! $user->email_verified_at) {
                $user->email_verified_at = now();
                $user->status = true;
            }
            if (! $user->otp_verified_at) {
                $user->otp_verified_at = now();
            }
            $user->save();
        }

        // Akun yang diblokir (banned) oleh admin
        if ($user->isBanned()) {
            if ($user->banned_at && $user->banned_at->addDays(30)->isPast()) {
                $user->update([
                    'status' => true,
                    'banned_at' => null,
                    'ban_reason' => null,
                ]);
            } else {
                $banReason = $user->ban_reason ?: 'Melanggar ketentuan layanan';
                $daysRemaining = $user->banned_at ? (int) floor(max(0, 30 - $user->banned_at->diffInDays(now()))) : 30;

                return redirect()->route('login')
                    ->with('banned_modal', [
                        'reason' => $banReason,
                        'days_remaining' => $daysRemaining,
                    ])
                    ->with('error', "Akun Anda telah diblokir selama 30 hari karena {$banReason}. Sisa {$daysRemaining} hari lagi.")
                    ->with('show_contact_admin', true);
            }
        }

        if (! $user->status) {
            return redirect()->route('login')->with('error', 'Akun Anda sedang tidak aktif. Silakan hubungi admin.');
        }

        Auth::login($user, true);
        request()->session()->regenerate();

        if ($user->isAdmin()) {
            return redirect()->intended(route('admin.dashboard'));
        }

        return redirect()->intended(route('user.dashboard'));
    }

    /**
     * Authenticate a mobile user with a verified Google ID token.
     */
    public function apiGoogleLogin(
        Request $request,
        GoogleIdTokenVerifier $verifier,
        AccountContactVerificationService $contactVerification,
    ): JsonResponse {
        $validated = $request->validate([
            'id_token' => ['required', 'string', 'max:8192'],
            'mode' => ['required', 'in:login,register'],
        ]);

        try {
            $claims = $verifier->verify($validated['id_token']);
        } catch (ExpiredException $e) {
            return response()->json([
                'message' => 'Google ID token tidak valid atau sudah kedaluwarsa.',
            ], 401);
        } catch (BeforeValidException $e) {
            return response()->json([
                'message' => 'Google ID token tidak valid atau sudah kedaluwarsa.',
            ], 401);
        } catch (UnexpectedValueException|\InvalidArgumentException $e) {
            return response()->json([
                'message' => 'Google ID token tidak valid atau sudah kedaluwarsa.',
            ], 401);
        } catch (RuntimeException $e) {
            report($e);

            return response()->json([
                'message' => 'Layanan autentikasi Google sedang tidak tersedia.',
            ], 503);
        } catch (Throwable $e) {
            report($e);

            return response()->json([
                'message' => 'Autentikasi Google gagal diproses.',
            ], 500);
        }

        $email = strtolower(trim($claims['email']));
        $googleId = $claims['sub'];
        [$nama, $originalName, $nameAdjusted] = $this->resolveUniqueGoogleName($claims['name'] ?? 'Google User');
        $avatarPath = $claims['picture'] ?? null;
        if (! is_string($avatarPath)
            || filter_var($avatarPath, FILTER_VALIDATE_URL) === false
            || parse_url($avatarPath, PHP_URL_SCHEME) !== 'https') {
            $avatarPath = null;
        }

        $contactVerification->removeExpiredPendingUsers($email, $googleId);

        $user = User::where('google_id', $googleId)->first();

        if (! $user) {
            if ($validated['mode'] === 'login') {
                return response()->json([
                    'message' => 'Google ini tidak terdaftar untuk akun Finance. Masuk dengan metode akun yang sudah terdaftar; penautan Google tidak tersedia.',
                ], 404);
            }

            if (User::query()->whereRaw('LOWER(email) = ?', [$email])->exists()) {
                return response()->json([
                    'message' => 'Email Google ini sudah digunakan oleh akun Finance. Masuk dengan metode akun tersebut; penautan Google tidak tersedia.',
                ], 409);
            }

            $contactVerification->assertAvailableForRegistration('email', $email);

            try {
                $user = DB::transaction(function () use ($nama, $email, $googleId, $avatarPath): User {
                    return User::create([
                        'nama' => $nama,
                        'email' => $email,
                        'google_id' => $googleId,
                        'password' => Hash::make(Str::random(32)),
                        'role' => 'user',
                        'status' => false,
                        'email_verified_at' => null,
                        'otp_verified_at' => null,
                        'avatar_path' => $avatarPath,
                        'mata_uang' => 'USD',
                    ]);
                });
            } catch (QueryException $e) {
                if (! User::where('google_id', $googleId)->orWhere('email', $email)->exists()) {
                    throw $e;
                }

                return response()->json([
                    'message' => 'Akun dengan alamat email ini sudah terdaftar. Silakan masuk.',
                ], 409);
            }

            try {
                app(OtpService::class)->kirim($user);
            } catch (OtpDeliveryException $e) {
                report($e);

                $resp = [
                    'message' => 'Akun dibuat, tetapi kode verifikasi gagal dikirim. Silakan minta kode baru.',
                    'user_id' => $user->id_user,
                    'email' => $user->email,
                ];
                if ($nameAdjusted) {
                    $resp['warning'] = 'Nama tampilan Google Anda ("' . $originalName . '") sudah digunakan oleh pengguna lain, sehingga sistem menyesuaikan nama Anda menjadi "' . $nama . '" agar tetap unik.';
                }

                return response()->json($resp, 503);
            }

            $responseData = [
                'message' => 'Registrasi berhasil. Kode verifikasi telah dikirim ke email Anda.',
                'user_id' => $user->id_user,
                'email' => $user->email,
            ];
            if ($nameAdjusted) {
                $responseData['warning'] = 'Nama tampilan Google Anda ("' . $originalName . '") sudah digunakan oleh pengguna lain, sehingga sistem menyesuaikan nama Anda menjadi "' . $nama . '" agar tetap unik.';
            }

            return response()->json($responseData, 201);
        }

        if ($avatarPath && ! $user->avatar_path) {
            $user->avatar_path = $avatarPath;
            $user->save();
        }

        if ($user->isBanned()) {
            if ($user->banned_at && $user->banned_at->addDays(30)->isPast()) {
                $user->update([
                    'status' => $user->email_verified_at !== null && $user->otp_verified_at !== null,
                    'banned_at' => null,
                    'ban_reason' => null,
                ]);
            } else {
                $banReason = $user->ban_reason ?: 'Melanggar ketentuan layanan';

                return response()->json([
                    'message' => 'Akun Anda ditangguhkan: '.$banReason,
                ], 403);
            }
        }

        if (! $user->email_verified_at || ! $user->otp_verified_at) {
            return response()->json([
                'message' => 'Akun belum menyelesaikan verifikasi email.',
                'user_id' => $user->id_user,
                'email' => $user->email,
            ], 409);
        }

        if (! $user->status) {
            return response()->json([
                'message' => 'Akun Anda sedang tidak aktif. Silakan hubungi admin.',
            ], 403);
        }

        $token = $user->createToken('mobile-google-token')->plainTextToken;

        return response()->json([
            'message' => 'Login Google berhasil',
            'token' => $token,
            'user' => $user->only([
                'id_user',
                'nama',
                'email',
                'google_id',
                'role',
                'status',
                'email_verified_at',
                'avatar_path',
                'mata_uang',
            ]),
        ]);
    }

    private function resolveUniqueGoogleName(string $rawName): array
    {
        $nama = is_string($rawName) && trim($rawName) !== '' ? trim($rawName) : 'Google User';
        $nama = mb_strlen($nama) > 255 ? mb_substr($nama, 0, 255) : $nama;

        $nameAdjusted = false;
        $originalName = $nama;
        $counter = 2;
        while (User::where('nama', $nama)->exists()) {
            $suffix = ' ' . $counter;
            $maxBaseLen = 255 - mb_strlen($suffix);
            $nama = mb_substr($originalName, 0, $maxBaseLen) . $suffix;
            $counter++;
            $nameAdjusted = true;
        }

        return [$nama, $originalName, $nameAdjusted];
    }
}
