<?php

namespace App\Services;

use App\Mail\AccountContactVerificationMail;
use App\Models\User;
use App\Models\UserContactVerification;
use Illuminate\Database\QueryException;
use Illuminate\Http\Client\ConnectionException;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Mail;
use Illuminate\Support\Facades\RateLimiter;
use Illuminate\Validation\ValidationException;
use RuntimeException;
use Symfony\Component\Mailer\Exception\TransportExceptionInterface;

class AccountContactVerificationService
{
    public const TTL_MINUTES = 10;

    private const MAX_ATTEMPTS = 5;

    private const MAX_REQUESTS = 3;

    private const RATE_LIMIT_SECONDS = 900;

    /**
     * @return array{status: string, type: string, destination_masked?: string, expires_in_minutes?: int}
     */
    public function request(User $user, string $type, string $value): array
    {
        $this->validateType($type);
        $value = $this->normalize($type, $value);
        $this->removeExpiredReservation($type, $value);

        if ($this->isAlreadyVerified($user, $type, $value)) {
            UserContactVerification::query()
                ->where('id_user', $user->id_user)
                ->where('type', $type)
                ->where('value', $value)
                ->delete();

            return ['status' => 'already_verified', 'type' => $type];
        }

        $this->ensureAvailable($user, $type, $value);
        $rateLimitKey = $this->rateLimitKey($user, $type);
        $this->enforceRateLimit($rateLimitKey);
        $code = (string) random_int(100000, 999999);

        try {
            $challenge = DB::transaction(function () use ($user, $type, $value, $code): UserContactVerification {
                UserContactVerification::query()
                    ->where('id_user', $user->id_user)
                    ->where('type', '!=', $type)
                    ->delete();

                return UserContactVerification::updateOrCreate(
                    ['id_user' => $user->id_user, 'type' => $type],
                    [
                        'value' => $value,
                        'otp_hash' => Hash::make($code),
                        'expires_at' => now()->addMinutes(self::TTL_MINUTES),
                        'attempts' => 0,
                    ],
                );
            });
        } catch (QueryException $e) {
            if ($this->isInUse($user, $type, $value)) {
                throw $this->contactInUse($type);
            }

            throw $e;
        }

        RateLimiter::hit($rateLimitKey, self::RATE_LIMIT_SECONDS);

        try {
            $this->deliver($user, $type, $value, $code);
        } catch (TransportExceptionInterface|ConnectionException|RuntimeException $e) {
            $challenge->delete();

            throw new OtpDeliveryException($e);
        }

        return [
            'status' => 'verification_required',
            'type' => $type,
            'destination_masked' => $this->mask($type, $value),
            'expires_in_minutes' => self::TTL_MINUTES,
        ];
    }

    /**
     * @return array{status: string, type: string, destination_masked: string, expires_at?: string}
     */
    public function resend(User $user, string $type): array
    {
        $this->validateType($type);
        $challenge = UserContactVerification::query()
            ->where('id_user', $user->id_user)
            ->where('type', $type)
            ->first();

        if (! $challenge) {
            throw ValidationException::withMessages([
                'type' => 'Tidak ada verifikasi kontak yang menunggu untuk metode ini.',
            ]);
        }

        $result = $this->request($user, $type, $challenge->value);
        if ($result['status'] === 'already_verified') {
            $challenge->delete();

            return [
                'status' => 'already_verified',
                'type' => $type,
                'destination_masked' => $this->mask($type, $challenge->value),
            ];
        }

        return [
            'status' => $result['status'],
            'type' => $type,
            'destination_masked' => $result['destination_masked'],
            'expires_at' => now()->addMinutes(self::TTL_MINUTES)->toIso8601String(),
        ];
    }

    /**
     * @param  array<string, mixed>|null  $googleClaims
     * @return array{status: string, type: string, google_sign_in_disabled: bool, google_sign_in_replaced: bool, contact: array<string, mixed>}
     */
    public function verify(User $user, string $type, string $code, ?array $googleClaims = null): array
    {
        $this->validateType($type);

        $result = DB::transaction(function () use ($user, $type, $code, $googleClaims): array {
            $challenge = UserContactVerification::query()
                ->where('id_user', $user->id_user)
                ->where('type', $type)
                ->lockForUpdate()
                ->first();

            if (! $challenge) {
                return ['error' => 'missing'];
            }

            if ($challenge->expires_at->isPast()) {
                $challenge->delete();

                return ['error' => 'expired'];
            }

            if ($challenge->attempts >= self::MAX_ATTEMPTS) {
                $challenge->delete();

                return ['error' => 'too_many_attempts'];
            }

            if (! Hash::check($code, $challenge->otp_hash)) {
                $challenge->attempts++;
                $challenge->save();
                $tooManyAttempts = $challenge->attempts >= self::MAX_ATTEMPTS;
                if ($tooManyAttempts) {
                    $challenge->delete();
                }

                return ['error' => $tooManyAttempts ? 'too_many_attempts' : 'invalid'];
            }

            $account = User::query()->whereKey($user->id_user)->lockForUpdate()->firstOrFail();
            $this->ensureAvailable($account, $type, $challenge->value);

            if ($type === 'email') {
                $emailChanged = ! \is_string($account->email)
                    || $this->normalize('email', $account->email) !== $challenge->value;
                $googleSignInReplaced = $emailChanged && $account->google_id !== null;

                $changes = [
                    'email' => $challenge->value,
                    'email_verified_at' => now(),
                ];
                if ($googleSignInReplaced) {
                    if ($googleClaims === null) {
                        throw ValidationException::withMessages([
                            'google_id_token' => 'Login Google baru harus diverifikasi untuk mengganti email akun ini.',
                        ]);
                    }

                    $googleEmail = $googleClaims['email'] ?? null;
                    $googleId = $googleClaims['sub'] ?? null;
                    if (! \is_string($googleEmail)
                        || $this->normalize('email', $googleEmail) !== $challenge->value) {
                        throw ValidationException::withMessages([
                            'google_id_token' => 'Email pada akun Google harus sama dengan email baru yang diverifikasi.',
                        ]);
                    }

                    if (! \is_string($googleId) || trim($googleId) === '') {
                        throw ValidationException::withMessages([
                            'google_id_token' => 'Identitas akun Google tidak valid.',
                        ]);
                    }

                    $this->removeExpiredPendingUsers(email: $challenge->value, googleId: $googleId);

                    $googleIdInUse = User::query()
                        ->where('google_id', $googleId)
                        ->where('id_user', '!=', $account->id_user)
                        ->exists();
                    if ($googleIdInUse) {
                        throw ValidationException::withMessages([
                            'google_id_token' => 'Akun Google ini sudah digunakan oleh akun Finance lain.',
                        ]);
                    }

                    $changes['google_id'] = $googleId;
                }

                $account->forceFill($changes)->save();
                $googleSignInDisabled = false;
            } else {
                $googleSignInDisabled = false;
                $googleSignInReplaced = false;
                $account->forceFill([
                    'nomor_telepon' => $challenge->value,
                    'nomor_telepon_verified_at' => now(),
                ])->save();
            }

            $challenge->delete();

            return [
                'account' => $account->fresh(),
                'type' => $type,
                'google_sign_in_disabled' => $googleSignInDisabled,
                'google_sign_in_replaced' => $googleSignInReplaced,
            ];
        });

        if (isset($result['error'])) {
            $message = match ($result['error']) {
                'missing' => 'Tidak ada kode verifikasi yang menunggu. Silakan minta kode baru.',
                'expired' => 'Kode verifikasi telah kedaluwarsa. Silakan minta kode baru.',
                'too_many_attempts' => 'Batas percobaan habis. Silakan minta kode baru.',
                default => 'Kode verifikasi salah.',
            };

            throw ValidationException::withMessages(['code' => $message]);
        }

        /** @var User $account */
        $account = $result['account'];

        return [
            'status' => 'verified',
            'type' => $type,
            'google_sign_in_disabled' => $result['google_sign_in_disabled'],
            'google_sign_in_replaced' => $result['google_sign_in_replaced'],
            'contact' => [
                'email' => $account->email,
                'email_verified_at' => $account->email_verified_at?->toIso8601String(),
                'nomor_telepon' => $account->nomor_telepon,
                'nomor_telepon_verified_at' => $account->nomor_telepon_verified_at?->toIso8601String(),
            ],
        ];
    }

    /**
     * Identify a requested profile contact change without modifying the account.
     *
     * @param  array<string, mixed>  $validated
     * @return array{type: string, value: string}|null
     */
    public function contactNeedingVerification(User $user, array $validated): ?array
    {
        $targets = [];

        foreach ([
            'email' => 'email',
            'nomor_telepon' => 'phone',
        ] as $field => $type) {
            if (! \array_key_exists($field, $validated)) {
                continue;
            }

            $newValue = $validated[$field];
            $oldValue = $user->{$field};

            if ($newValue === null) {
                if ($oldValue !== null) {
                    throw ValidationException::withMessages([
                        $field => 'Metode kontak yang terhubung tidak dapat dihapus. Verifikasi kontak pengganti terlebih dahulu.',
                    ]);
                }

                continue;
            }

            $newValue = $this->normalize($type, (string) $newValue);
            $oldNormalized = null;
            if (\is_string($oldValue) && trim($oldValue) !== '') {
                try {
                    $oldNormalized = $this->normalize($type, $oldValue);
                } catch (ValidationException) {
                    $oldNormalized = null;
                }
            }

            if ($oldNormalized !== $newValue) {
                $targets[] = ['type' => $type, 'value' => $newValue, 'field' => $field];
            }
        }

        if (\count($targets) > 1) {
            throw ValidationException::withMessages([
                'contact' => 'Ubah dan verifikasi satu metode kontak terlebih dahulu sebelum mengubah metode lainnya.',
            ]);
        }

        if ($targets === []) {
            return null;
        }

        return ['type' => $targets[0]['type'], 'value' => $targets[0]['value']];
    }

    public function assertAvailableForRegistration(string $type, string $value): void
    {
        $value = $this->normalize($type, $value);
        $this->removeExpiredReservation($type, $value);

        if ($this->isInUse(null, $type, $value)) {
            throw $this->contactInUse($type);
        }
    }

    /**
     * @return array<int, array{type: string, destination_masked: string, expires_at: string}>
     */
    public function pending(User $user): array
    {
        $pending = [];
        foreach (UserContactVerification::query()
            ->where('id_user', $user->id_user)
            ->where('expires_at', '>', now())
            ->get() as $challenge) {
            $pending[] = [
                'type' => $challenge->type,
                'destination_masked' => $this->mask($challenge->type, $challenge->value),
                'expires_at' => $challenge->expires_at->toIso8601String(),
            ];
        }

        return $pending;
    }

    public function normalize(string $type, string $value): string
    {
        $this->validateType($type);
        $value = trim($value);

        if ($type === 'email') {
            $email = mb_strtolower($value);
            if (filter_var($email, FILTER_VALIDATE_EMAIL) === false || mb_strlen($email) > 255) {
                throw ValidationException::withMessages(['email' => 'Masukkan alamat email yang valid.']);
            }

            return $email;
        }

        if (! \preg_match('/^\+?[0-9\s().-]+$/', $value)) {
            throw ValidationException::withMessages(['nomor_telepon' => 'Masukkan nomor telepon yang valid.']);
        }

        $digits = \preg_replace('/\D+/', '', $value);
        if (str_starts_with($digits, '0')) {
            $digits = '62'.substr($digits, 1);
        } elseif (! str_starts_with($value, '+') && str_starts_with($digits, '8')) {
            $digits = '62'.$digits;
        }

        if (\strlen($digits) < 8 || \strlen($digits) > 15) {
            throw ValidationException::withMessages(['nomor_telepon' => 'Masukkan nomor telepon yang valid.']);
        }

        return '+'.$digits;
    }

    private function deliver(User $user, string $type, string $value, string $code): void
    {
        if ($type === 'email') {
            Mail::to($value)->send(new AccountContactVerificationMail(
                namaPenerima: $user->nama,
                kode: $code,
                menitBerlaku: self::TTL_MINUTES,
            ));

            return;
        }

        app(FonnteService::class)->kirim(
            $value,
            implode("\n", [
                'Contact Verification '.config('app.name', 'Finance App'),
                '',
                "Hello {$user->nama}, use the code below to verify your new phone number:",
                '',
                $code,
                '',
                'This code expires in '.self::TTL_MINUTES.' minutes. Do not share it with anyone.',
                'Your current phone number stays active until verification is complete.',
            ]),
        );
    }

    private function enforceRateLimit(string $key): void
    {
        if (RateLimiter::tooManyAttempts($key, self::MAX_REQUESTS)) {
            abort(429, 'Terlalu banyak permintaan kode verifikasi. Silakan coba lagi nanti.', [
                'Retry-After' => (string) RateLimiter::availableIn($key),
            ]);
        }
    }

    private function rateLimitKey(User $user, string $type): string
    {
        return 'account-contact-verification:'.$user->id_user.':'.$type;
    }

    private function isAlreadyVerified(User $user, string $type, string $value): bool
    {
        $current = $type === 'email' ? $user->email : $user->nomor_telepon;
        $verifiedAt = $type === 'email' ? $user->email_verified_at : $user->nomor_telepon_verified_at;

        return $verifiedAt !== null
            && \is_string($current)
            && $this->normalize($type, $current) === $value;
    }

    private function ensureAvailable(User $user, string $type, string $value): void
    {
        if ($this->isInUse($user, $type, $value)) {
            throw $this->contactInUse($type);
        }
    }

    private function isInUse(?User $user, string $type, string $value): bool
    {
        $users = User::query();
        if ($user) {
            $users->where('id_user', '!=', $user->id_user);
        }

        $inUse = $type === 'email'
            ? $users->whereRaw('LOWER(email) = ?', [$value])->exists()
            : $users->whereIn('nomor_telepon', $this->phoneVariants($value))->exists();

        if ($inUse) {
            return true;
        }

        $pending = UserContactVerification::query()
            ->where('type', $type)
            ->where('expires_at', '>', now());
        if ($user) {
            $pending->where('id_user', '!=', $user->id_user);
        }

        if ($type === 'email') {
            $pending->whereRaw('LOWER(value) = ?', [$value]);
        } else {
            $pending->whereIn('value', $this->phoneVariants($value));
        }

        return $pending->exists();
    }

    private function removeExpiredReservation(string $type, string $value): void
    {
        UserContactVerification::query()
            ->where('type', $type)
            ->where('value', $value)
            ->where('expires_at', '<=', now())
            ->delete();

        $this->removeExpiredPendingUsers(
            email: $type === 'email' ? $value : null,
            phone: $type === 'phone' ? $value : null,
        );
    }

    public function removeExpiredPendingUsers(?string $email = null, ?string $googleId = null, ?string $phone = null): void
    {
        $query = User::query()
            ->where('status', false)
            ->whereNull('email_verified_at')
            ->whereNull('otp_verified_at')
            ->where(function ($q) {
                $q->where('otp_expires_at', '<=', now())
                    ->orWhere(function ($sub) {
                        $sub->whereNull('otp_expires_at')
                            ->where('created_at', '<=', now()->subMinutes(10));
                    });
            });

        $query->where(function ($q) use ($email, $googleId, $phone) {
            $hasCondition = false;
            if ($email !== null && trim($email) !== '') {
                $q->whereRaw('LOWER(email) = ?', [mb_strtolower(trim($email))]);
                $hasCondition = true;
            }
            if ($googleId !== null && trim($googleId) !== '') {
                if ($hasCondition) {
                    $q->orWhere('google_id', trim($googleId));
                } else {
                    $q->where('google_id', trim($googleId));
                    $hasCondition = true;
                }
            }
            if ($phone !== null && trim($phone) !== '') {
                if ($hasCondition) {
                    $q->orWhereIn('nomor_telepon', $this->phoneVariants($phone));
                } else {
                    $q->whereIn('nomor_telepon', $this->phoneVariants($phone));
                }
            }
        });

        $query->delete();
    }

    /**
     * @return list<string>
     */
    private function phoneVariants(string $value): array
    {
        $digits = \preg_replace('/\D+/', '', $value);
        $variants = [$value, $digits, '+'.$digits];

        if (str_starts_with($digits, '62')) {
            $variants[] = '0'.substr($digits, 2);
        }

        return \array_values(\array_unique($variants));
    }

    private function contactInUse(string $type): ValidationException
    {
        return ValidationException::withMessages([
            ($type === 'email' ? 'email' : 'nomor_telepon') => 'Kontak ini sudah digunakan oleh akun lain.',
        ]);
    }

    private function validateType(string $type): void
    {
        if (! \in_array($type, ['email', 'phone'], true)) {
            throw ValidationException::withMessages(['type' => 'Metode kontak harus email atau phone.']);
        }
    }

    private function mask(string $type, string $value): string
    {
        if ($type === 'email') {
            [$local, $domain] = explode('@', $value, 2);

            return substr($local, 0, 1).str_repeat('*', max(3, mb_strlen($local) - 1)).'@'.$domain;
        }

        $digits = \preg_replace('/\D+/', '', $value);

        return '+'.substr($digits, 0, 3).str_repeat('*', max(1, \strlen($digits) - 5)).substr($digits, -2);
    }
}
