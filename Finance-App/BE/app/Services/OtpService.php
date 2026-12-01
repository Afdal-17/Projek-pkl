<?php

namespace App\Services;

use App\Mail\KodeVerifikasiMail;
use App\Models\User;
use Illuminate\Http\Client\ConnectionException;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Mail;
use RuntimeException;
use Symfony\Component\Mailer\Exception\TransportExceptionInterface;

class OtpService
{
    /** Kode OTP berlaku selama X menit. */
    public const MASA_BERLAKU_MENIT = 10;

    /** Jumlah maksimal percobaan salah sebelum wajib minta kode baru. */
    public const MAKS_PERCOBAAN = 5;

    /**
     * Buat kode OTP 6 digit (disimpan sebagai hash) dan kembalikan kode plaintext.
     */
    public function buatKode(User $user, string $channel = 'email'): string
    {
        $kode = (string) random_int(100000, 999999);

        $user->forceFill([
            'otp_kode' => Hash::make($kode),
            'otp_expires_at' => now()->addMinutes(self::MASA_BERLAKU_MENIT),
            'otp_attempts' => 0,
            'otp_channel' => $channel,
        ])->save();

        return $kode;
    }

    /**
     * Buat kode OTP baru dan kirimkan ke email user.
     */
    public function kirim(User $user): void
    {
        abort_if(blank($user->email), 422, 'User tidak memiliki email.');

        $kode = $this->buatKode($user, 'email');

        try {
            Mail::to($user->email)->send(new KodeVerifikasiMail(
                namaPenerima: $user->nama,
                kode: $kode,
                menitBerlaku: self::MASA_BERLAKU_MENIT,
            ));
        } catch (TransportExceptionInterface|RuntimeException $e) {
            throw new OtpDeliveryException($e);
        }
    }

    /**
     * Buat kode OTP baru dan kirimkan ke nomor WhatsApp user (via Fonnte).
     */
    public function kirimWhatsapp(User $user): void
    {
        abort_if(blank($user->nomor_telepon), 422, 'User tidak memiliki nomor telepon.');

        $kode = $this->buatKode($user, 'whatsapp');

        $pesan = implode("\n", [
            'Verification Code '.config('app.name', 'Finance App'),
            '',
            "Hello {$user->nama}, use the code below to verify your phone number:",
            '',
            $kode,
            '',
            'This code expires in '.self::MASA_BERLAKU_MENIT.' minutes. Do not share it with anyone.',
            "If you didn't sign up, please ignore this message.",
        ]);

        try {
            app(FonnteService::class)->kirim($user->nomor_telepon, $pesan);
        } catch (ConnectionException|RuntimeException $e) {
            throw new OtpDeliveryException($e);
        }
    }

    /**
     * User sedang menunggu konfirmasi kode OTP (terdaftar tapi belum verifikasi).
     */
    public function sedangMenunggu(User $user): bool
    {
        return $user->otp_verified_at === null && filled($user->otp_kode);
    }

    /**
     * Konfirmasi input kode OTP. Mengembalikan true bila kode benar.
     * Percobaan yang salah menambah counter; kode kedaluwarsa ditolak.
     */
    public function konfirmasi(User $user, string $input): bool
    {
        if ($user->otp_verified_at !== null) {
            return true;
        }

        if (blank($user->otp_kode)) {
            return false;
        }

        if ($user->otp_attempts >= self::MAKS_PERCOBAAN) {
            return false;
        }

        if (! $user->otp_expires_at || $user->otp_expires_at->isPast()) {
            return false;
        }

        if (! Hash::check($input, $user->otp_kode)) {
            $user->increment('otp_attempts');

            return false;
        }

        $user->forceFill([
            'otp_verified_at' => now(),
            'otp_kode' => null,
            'otp_expires_at' => null,
            'otp_attempts' => 0,
        ])->save();

        return true;
    }
}
