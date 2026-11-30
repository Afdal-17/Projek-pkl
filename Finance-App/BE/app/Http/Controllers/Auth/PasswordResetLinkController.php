<?php

namespace App\Http\Controllers\Auth;

use App\Http\Controllers\Controller;
use App\Models\User;
use App\Services\PasswordResetOtpService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Cache;
use Illuminate\View\View;
use Throwable;

class PasswordResetLinkController extends Controller
{
    public function __construct(private PasswordResetOtpService $passwordResetOtp) {}

    /**
     * Display the password reset link request view.
     */
    public function create(): View
    {
        return view('auth.forgot-password');
    }

    /**
     * Send a password-reset OTP to a local account's email address.
     */
    public function apiStore(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'email' => ['required', 'email'],
        ]);

        $cache = Cache::store(app()->environment('testing') ? 'array' : 'file');
        $email = strtolower($validated['email']);
        $emailKey = hash('sha256', $email);
        $throttleKey = 'password-reset:throttle:'.$emailKey;
        $user = User::where('email', $email)->first();

        $sukses = fn (): JsonResponse => response()->json([
            'message' => __('passwords.sent'),
        ], 200);

        if ($user?->usesGoogleSignIn()) {
            return response()->json([
                'message' => 'Akun ini menggunakan Google. Silakan masuk dengan Google.',
                'login_method' => 'google',
            ], 409);
        }

        if ($cache->has($throttleKey)) {
            return $sukses();
        }

        $cache->put($throttleKey, true, now()->addSeconds(60));

        if ($user) {
            try {
                $this->passwordResetOtp->sendEmailCode($user);
            } catch (Throwable $e) {
                report($e);

                return response()->json([
                    'message' => 'Kode reset password gagal dikirim. Silakan coba lagi nanti.',
                ], 503);
            }
        }

        return $sukses();
    }

    /**
     * Send a password-reset OTP for the web flow.
     */
    public function store(Request $request): RedirectResponse
    {
        $validated = $request->validate([
            'email' => ['required', 'email'],
        ]);

        $cache = Cache::store(app()->environment('testing') ? 'array' : 'file');
        $email = strtolower($validated['email']);
        $emailKey = hash('sha256', $email);
        $throttleKey = 'password-reset:throttle:'.$emailKey;
        $user = User::where('email', $email)->first();

        if ($user?->usesGoogleSignIn()) {
            return redirect()->route('auth.google')
                ->with('status', 'Akun ini menggunakan Google. Silakan masuk dengan Google.');
        }

        if ($cache->has($throttleKey)) {
            $request->session()->forget('password_reset_phone');
            $request->session()->put('password_reset_email', $email);

            return redirect()->route('password.reset.otp')
                ->with('status', 'Jika akun dapat dipulihkan, kode reset akan dikirim ke email Anda.');
        }

        $cache->put($throttleKey, true, now()->addSeconds(60));

        if ($user) {
            try {
                $this->passwordResetOtp->sendEmailCode($user);
            } catch (Throwable $e) {
                report($e);

                return back()
                    ->withInput($request->only('email'))
                    ->withErrors(['email' => 'Kode reset password gagal dikirim. Silakan coba lagi nanti.']);
            }
        }

        $request->session()->forget('password_reset_phone');
        $request->session()->put('password_reset_email', $email);

        return redirect()->route('password.reset.otp')
            ->with('status', 'Jika akun dapat dipulihkan, kode reset akan dikirim ke email Anda.');
    }
}
