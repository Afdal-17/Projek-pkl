<?php

namespace App\Http\Controllers\Auth;

use App\Http\Controllers\Controller;
use App\Models\User;
use App\Services\PasswordResetOtpService;
use Illuminate\Auth\Events\PasswordReset;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Str;
use Illuminate\Validation\Rules;
use Illuminate\Validation\ValidationException;
use Illuminate\View\View;

class NewPasswordController extends Controller
{
    public function __construct(private PasswordResetOtpService $passwordResetOtp) {}

    /**
     * Display the password reset view.
     */
    public function create(Request $request): View|RedirectResponse
    {
        $email = (string) $request->query('email', '');
        $user = User::where('email', $email)->first();
        $emailKey = hash('sha256', strtolower($email));
        $hashedToken = Cache::store(app()->environment('testing') ? 'array' : 'file')
            ->get('password-reset:token:'.$emailKey);

        if (
            ! $user
            || $user->usesGoogleSignIn()
            || ! is_string($hashedToken)
            || ! Hash::check((string) $request->route('token'), $hashedToken)
        ) {
            return redirect()
                ->route('password.request')
                ->withErrors(['email' => __('passwords.token')]);
        }

        return view('auth.reset-password', ['request' => $request]);
    }

    public function showOtp(Request $request): View|RedirectResponse
    {
        $email = $request->session()->get('password_reset_email');

        if (is_string($email) && $email !== '') {
            return view('auth.reset-password-otp', [
                'channel' => 'email',
                'recipient' => $email,
            ]);
        }

        $phone = $request->session()->get('password_reset_phone');
        if (is_string($phone) && $phone !== '') {
            return view('auth.reset-password-otp', [
                'channel' => 'whatsapp',
                'recipient' => $phone,
            ]);
        }

        return redirect()->route('password.request');
    }

    public function resetWithOtp(Request $request): RedirectResponse
    {
        $validated = $request->validate([
            'email' => ['required', 'email'],
            'code' => ['required', 'string', 'digits:6'],
            'password' => ['required', 'confirmed', Rules\Password::defaults()],
        ]);

        $email = strtolower($validated['email']);
        $sessionEmail = strtolower((string) $request->session()->get('password_reset_email', ''));

        if ($sessionEmail === '' || ! hash_equals($sessionEmail, $email)) {
            return redirect()->route('password.request')
                ->withErrors(['email' => 'Sesi reset password tidak valid. Silakan minta kode baru.']);
        }

        $user = User::where('email', $email)->first();
        if (! $user || $user->usesGoogleSignIn()) {
            return redirect()->route('password.request')
                ->withErrors(['email' => 'Akun ini tidak dapat direset dengan kode email.']);
        }

        if (! $this->passwordResetOtp->resetPassword($user, $validated['code'], $validated['password'])) {
            return back()
                ->withInput($request->only('email'))
                ->withErrors(['code' => 'Kode reset tidak valid, kedaluwarsa, atau jumlah percobaan habis.']);
        }

        $request->session()->forget('password_reset_email');
        event(new PasswordReset($user));

        return redirect()->route('login')->with('status', __('passwords.reset'));
    }

    /**
     * Handle an incoming new password request via API.
     */
    public function apiStore(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'token' => ['required_without:code', 'nullable', 'string'],
            'code' => ['required_without:token', 'nullable', 'string', 'digits:6'],
            'email' => ['required', 'email'],
            'password' => ['required', 'confirmed', Rules\Password::defaults()],
        ]);

        $email = strtolower($validated['email']);
        $user = User::where('email', $email)->first();
        if ($user?->usesGoogleSignIn()) {
            return response()->json([
                'message' => 'Akun ini menggunakan Google. Silakan masuk dengan Google.',
                'login_method' => 'google',
            ], 409);
        }

        if (isset($validated['code'])) {
            if (! $user || ! $this->passwordResetOtp->resetPassword(
                $user,
                $validated['code'],
                $validated['password'],
            )) {
                return response()->json([
                    'message' => 'Kode reset tidak valid, kedaluwarsa, atau jumlah percobaan habis.',
                    'errors' => ['code' => ['Kode reset tidak valid, kedaluwarsa, atau jumlah percobaan habis.']],
                ], 422);
            }

            event(new PasswordReset($user));

            return response()->json([
                'message' => __('passwords.reset'),
            ], 200);
        }

        $cache = Cache::store(app()->environment('testing') ? 'array' : 'file');
        $emailKey = hash('sha256', $email);
        $tokenKey = 'password-reset:token:'.$emailKey;
        $hashedToken = $cache->get($tokenKey);

        if (! $user || ! is_string($hashedToken) || ! Hash::check($validated['token'], $hashedToken)) {
            return response()->json([
                'message' => __('passwords.token'),
                'errors' => ['email' => [__('passwords.token')]],
            ], 422);
        }

        $user->forceFill([
            'password' => Hash::make($validated['password']),
            'remember_token' => Str::random(60),
        ])->save();

        $cache->forget($tokenKey);
        $cache->forget('password-reset:throttle:'.$emailKey);

        event(new PasswordReset($user));

        return response()->json([
            'message' => __('passwords.reset'),
        ], 200);
    }

    /**
     * Handle an incoming new password request.
     *
     * @throws ValidationException
     */
    public function store(Request $request): RedirectResponse
    {
        $request->validate([
            'token' => ['required'],
            'email' => ['required', 'email'],
            'password' => ['required', 'confirmed', Rules\Password::defaults()],
        ]);

        // Here we will attempt to reset the user's password. If it is successful we
        // will update the password on an actual user model and persist it to the
        // database. Otherwise we will parse the error and return the response.
        $user = User::where('email', strtolower((string) $request->input('email')))->first();
        $cache = Cache::store(app()->environment('testing') ? 'array' : 'file');
        $emailKey = hash('sha256', strtolower((string) $request->input('email')));
        $tokenKey = 'password-reset:token:'.$emailKey;
        $hashedToken = $cache->get($tokenKey);

        if (! $user || $user->usesGoogleSignIn() || ! is_string($hashedToken) || ! Hash::check($request->input('token'), $hashedToken)) {
            return back()->withInput($request->only('email'))->withErrors(['email' => __('passwords.token')]);
        }

        $user->forceFill([
            'password' => Hash::make($request->input('password')),
            'remember_token' => Str::random(60),
        ])->save();
        $cache->forget($tokenKey);
        $cache->forget('password-reset:throttle:'.$emailKey);
        event(new PasswordReset($user));

        return redirect()->route('login')->with('status', __('passwords.reset'));
    }
}
