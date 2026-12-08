<?php

namespace App\Http\Controllers;

use App\Services\AccountContactVerificationService;
use App\Services\OtpDeliveryException;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;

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

    public function verify(Request $request, AccountContactVerificationService $service): JsonResponse|RedirectResponse
    {
        $validated = $request->validate([
            'type' => ['required', 'in:email,phone'],
            'code' => ['required', 'string', 'digits:6'],
        ]);

        $result = $service->verify($request->user(), $validated['type'], $validated['code']);
        $message = $result['google_sign_in_disabled']
            ? 'Email berhasil diverifikasi. Login Google lama dinonaktifkan; gunakan Lupa Password untuk membuat password dengan email baru.'
            : 'Kontak berhasil diverifikasi.';

        if ($request->expectsJson()) {
            return response()->json([
                'message' => $message,
                ...$result,
            ]);
        }

        return redirect()->route('account')
            ->with('status', $result['google_sign_in_disabled']
                ? 'email-verified-google-sign-in-disabled'
                : 'contact-verified');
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
