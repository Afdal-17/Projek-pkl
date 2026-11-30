<?php

namespace App\Services;

use App\Mail\PasswordResetOtpMail;
use App\Models\User;
use Illuminate\Contracts\Cache\Repository;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Mail;
use Illuminate\Support\Str;
use Throwable;

class PasswordResetOtpService
{
    public const TTL_MINUTES = 10;

    public const MAX_ATTEMPTS = 5;

    public function sendEmailCode(User $user): void
    {
        $code = (string) random_int(100000, 999999);
        $key = $this->key($user->email);
        $expiresAt = now()->addMinutes(self::TTL_MINUTES);

        $this->cache()->put($key, [
            'user_id' => $user->id_user,
            'hash' => Hash::make($code),
            'attempts' => 0,
            'expires_at' => $expiresAt->timestamp,
        ], $expiresAt);

        try {
            Mail::to($user->email)->send(new PasswordResetOtpMail(
                namaPenerima: $user->nama,
                kode: $code,
                menitBerlaku: self::TTL_MINUTES,
            ));
        } catch (Throwable $e) {
            $this->cache()->forget($key);

            throw $e;
        }
    }

    public function resetPassword(User $user, string $code, string $password): bool
    {
        $cache = $this->cache();
        $key = $this->key($user->email);
        $record = $cache->get($key);

        if (
            ! is_array($record)
            || (int) ($record['user_id'] ?? 0) !== $user->id_user
            || ! is_string($record['hash'] ?? null)
            || ! is_numeric($record['expires_at'] ?? null)
            || (int) $record['expires_at'] <= now()->timestamp
        ) {
            return false;
        }

        $attempts = (int) ($record['attempts'] ?? 0);
        if ($attempts >= self::MAX_ATTEMPTS) {
            $cache->forget($key);

            return false;
        }

        if (! Hash::check($code, $record['hash'])) {
            $attempts++;

            if ($attempts >= self::MAX_ATTEMPTS) {
                $cache->forget($key);
            } else {
                $record['attempts'] = $attempts;
                $cache->put(
                    $key,
                    $record,
                    now()->addSeconds(max(1, (int) $record['expires_at'] - now()->timestamp)),
                );
            }

            return false;
        }

        $user->forceFill([
            'password' => Hash::make($password),
            'remember_token' => Str::random(60),
        ])->save();

        $cache->forget($key);

        return true;
    }

    public function forget(string $email): void
    {
        $this->cache()->forget($this->key($email));
    }

    private function key(string $email): string
    {
        return 'password-reset:otp:'.hash('sha256', strtolower($email));
    }

    private function cache(): Repository
    {
        return Cache::store(app()->environment('testing') ? 'array' : 'file');
    }
}
