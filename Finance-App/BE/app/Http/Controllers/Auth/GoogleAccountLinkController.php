<?php

namespace App\Http\Controllers\Auth;

use App\Http\Controllers\Controller;
use App\Models\User;
use App\Services\GoogleIdTokenVerifier;
use Firebase\JWT\BeforeValidException;
use Firebase\JWT\ExpiredException;
use Illuminate\Database\QueryException;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;
use InvalidArgumentException;
use Laravel\Socialite\Facades\Socialite;
use Laravel\Socialite\Two\GoogleProvider;
use RuntimeException;
use Throwable;
use UnexpectedValueException;

class GoogleAccountLinkController extends Controller
{
    public function redirectToGoogle(): RedirectResponse
    {
        if (! filled(config('services.google.client_id')) || ! filled(config('services.google.client_secret'))) {
            return redirect()->route('account')->with('error', 'Google OAuth belum dikonfigurasi.');
        }

        return $this->googleProvider()
            ->redirectUrl(route('account.google.link.callback'))
            ->with(['prompt' => 'select_account'])
            ->redirect();
    }

    public function handleGoogleCallback(): RedirectResponse
    {
        try {
            $googleUser = $this->googleProvider()
                ->redirectUrl(route('account.google.link.callback'))
                ->user();
        } catch (Throwable $e) {
            report($e);

            return redirect()->route('account')->with('error', 'Google gagal diverifikasi. Silakan coba lagi.');
        }

        $googleId = $googleUser->getId();
        if (! \is_string($googleId) || trim($googleId) === '' || \strlen($googleId) > 255) {
            return redirect()->route('account')->with('error', 'Identitas Google tidak valid.');
        }

        $googleEmail = $googleUser->getEmail();
        $googleEmail = \is_string($googleEmail) && trim($googleEmail) !== ''
            ? mb_strtolower(trim($googleEmail))
            : null;
        $result = $this->linkGoogle(Auth::user(), $googleId, $googleEmail);
        if ($result === 'conflict') {
            return redirect()->route('account')->with('error', 'Identitas atau email Google ini sudah digunakan oleh akun lain.');
        }

        return redirect()->route('account')
            ->with('status', match ($result) {
                'already_linked' => 'google-already-linked',
                'relinked' => 'google-relinked',
                default => 'google-linked',
            });
    }

    public function linkApi(Request $request, GoogleIdTokenVerifier $verifier): JsonResponse
    {
        $validated = $request->validate([
            'id_token' => ['required', 'string', 'max:8192'],
        ]);

        try {
            $claims = $verifier->verify($validated['id_token']);
        } catch (ExpiredException|BeforeValidException $e) {
            return response()->json([
                'message' => 'Google ID token tidak valid atau sudah kedaluwarsa.',
            ], 401);
        } catch (UnexpectedValueException|InvalidArgumentException $e) {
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
                'message' => 'Penautan Google gagal diproses.',
            ], 500);
        }

        $result = $this->linkGoogle($request->user(), $claims['sub'], mb_strtolower(trim($claims['email'])));
        if ($result === 'conflict') {
            return response()->json([
                'message' => 'Identitas atau email Google ini sudah digunakan oleh akun lain.',
            ], 409);
        }

        return response()->json([
            'message' => match ($result) {
                'already_linked' => 'Akun Google sudah tertaut.',
                'relinked' => 'Akun Google berhasil diganti.',
                default => 'Akun Google berhasil ditautkan.',
            },
            'status' => $result,
            'google_id' => $request->user()->fresh()->google_id,
        ]);
    }

    private function linkGoogle(User $user, string $googleId, ?string $googleEmail): string
    {
        if ($user->google_id === $googleId) {
            return 'already_linked';
        }

        if (
            User::where('google_id', $googleId)->exists()
            || $googleEmail !== null && User::where('id_user', '!=', $user->id_user)
                ->whereRaw('LOWER(email) = ?', [$googleEmail])
                ->exists()
        ) {
            return 'conflict';
        }

        $previousGoogleId = $user->google_id;
        $user->forceFill(['google_id' => $googleId]);

        try {
            $user->save();
        } catch (QueryException $e) {
            if (User::where('google_id', $googleId)->where('id_user', '!=', $user->id_user)->exists()) {
                return 'conflict';
            }

            throw $e;
        }

        return $previousGoogleId === null ? 'linked' : 'relinked';
    }

    private function googleProvider(): GoogleProvider
    {
        $provider = Socialite::driver('google');

        if (! $provider instanceof GoogleProvider) {
            throw new RuntimeException('The configured Google OAuth provider is invalid.');
        }

        return $provider;
    }
}
