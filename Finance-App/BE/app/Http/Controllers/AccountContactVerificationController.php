<?php

namespace App\Http\Controllers;

use App\Services\AccountContactVerificationService;
use App\Services\GoogleIdTokenVerifier;
use App\Services\OtpDeliveryException;
use Firebase\JWT\BeforeValidException;
use Firebase\JWT\ExpiredException;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use RuntimeException;
use UnexpectedValueException;

class AccountContactVerificationController extends Controller
{
    public function index(Request $request, AccountContactVerificationService $service): JsonResponse
    {
        return response()->json([
            'pending' => $service->pending($request->user()),
        ]);
    }

    public function store(Request $request, AccountContactVerificationService $service): JsonResponse|RedirectResponse
    {
        $validated = $request->validate([
            'type' => ['required', 'in:email,phone'],
            'value' => ['required', 'string', 'max:255'],
        ]);

        try {
            $result = $service->request($request->user(), $validated['type'], $validated['value']);
        } catch (OtpDeliveryException $e) {
            report($e);

            return $this->deliveryFailed($request);
        }

        $status = $result['status'] === 'verification_required' ? 202 : 200;

        if ($request->expectsJson()) {
            return response()->json([
                'message' => $result['status'] === 'verification_required'
                    ? 'Kode verifikasi telah dikirim.'
                    : 'Kontak ini sudah terverifikasi.',
                ...$result,
            ], $status);
        }

        return redirect()->route('account')
            ->with('status', $result['status'] === 'verification_required' ? 'contact-verification-required' : 'contact-already-verified')
            ->with('contact_verification', $result);
    }

    public function resend(Request $request, AccountContactVerificationService $service): JsonResponse|RedirectResponse
    {
        $validated = $request->validate([
            'type' => ['required', 'in:email,phone'],
        ]);

        try {
            $result = $service->resend($request->user(), $validated['type']);
        } catch (OtpDeliveryException $e) {
            report($e);

            return $this->deliveryFailed($request);
        }

        $status = $result['status'] === 'verification_required' ? 202 : 200;

        if ($request->expectsJson()) {
            return response()->json([
                'message' => $result['status'] === 'verification_required'
                    ? 'Kode verifikasi baru telah dikirim.'
                    : 'Kontak ini sudah terverifikasi.',
                ...$result,
            ], $status);
        }

        return redirect()->route('account')
            ->with('status', 'contact-verification-required')
            ->with('contact_verification', $result);
    }

    public function verify(
        Request $request,
        AccountContactVerificationService $service,
        GoogleIdTokenVerifier $googleVerifier,
    ): JsonResponse|RedirectResponse
    {
        $validated = $request->validate([
            'type' => ['required', 'in:email,phone'],
            'code' => ['required', 'string', 'digits:6'],
            'google_id_token' => ['nullable', 'string', 'max:8192'],
        ]);

        $googleClaims = null;
        $googleIdToken = $validated['google_id_token'] ?? null;
        if (\is_string($googleIdToken) && trim($googleIdToken) !== '') {
            try {
                $googleClaims = $googleVerifier->verify($googleIdToken);
            } catch (ExpiredException|BeforeValidException|UnexpectedValueException|\InvalidArgumentException $e) {
                return $this->googleTokenFailed($request, 'Google ID token tidak valid atau sudah kedaluwarsa.', 401);
            } catch (RuntimeException $e) {
                report($e);

                return $this->googleTokenFailed($request, 'Layanan autentikasi Google sedang tidak tersedia.', 503);
            }
        }

        $result = $service->verify(
            $request->user(),
            $validated['type'],
            $validated['code'],
            $googleClaims,
        );
        $message = match (true) {
            $result['google_sign_in_replaced'] => 'Email berhasil diverifikasi dan login Google diperbarui ke akun Google baru.',
            $result['google_sign_in_disabled'] => 'Login Google dinonaktifkan.',
            default => 'Kontak berhasil diverifikasi.',
        };

        if ($request->expectsJson()) {
            return response()->json([
                'message' => $message,
                ...$result,
            ]);
        }

        return redirect()->route('account')
            ->with('status', match (true) {
                $result['google_sign_in_replaced'] => 'email-verified-google-sign-in-replaced',
                $result['google_sign_in_disabled'] => 'email-verified-google-sign-in-disabled',
                default => 'contact-verified',
            });
    }

    private function googleTokenFailed(Request $request, string $message, int $status): JsonResponse|RedirectResponse
    {
        if ($request->expectsJson()) {
            return response()->json(['message' => $message], $status);
        }

        return back()->withErrors(['google_id_token' => $message]);
    }

    private function deliveryFailed(Request $request): JsonResponse|RedirectResponse
    {
        if ($request->expectsJson()) {
            return response()->json([
                'message' => 'Kode verifikasi gagal dikirim. Silakan coba lagi nanti.',
            ], 503);
        }

        return back()->withErrors([
            'contact' => 'Kode verifikasi gagal dikirim. Silakan coba lagi nanti.',
        ]);
    }
}
