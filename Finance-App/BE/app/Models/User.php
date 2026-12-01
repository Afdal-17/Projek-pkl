<?php

namespace App\Models;

use Database\Factories\UserFactory;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Foundation\Auth\User as Authenticatable;
use Illuminate\Notifications\Notifiable;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Laravel\Sanctum\HasApiTokens;

/**
 * @property int $id_user
 * @property string $nama
 * @property string $role
 * @property string|null $email
 * @property string|null $nomor_telepon
 * @property \Illuminate\Support\Carbon|null $email_verified_at
 * @property \Illuminate\Support\Carbon|null $nomor_telepon_verified_at
 * @property \Illuminate\Support\Carbon|null $otp_verified_at
 * @property \Illuminate\Support\Carbon|null $otp_expires_at
 * @property int $otp_attempts
 * @property string|null $google_id
 * @property string|null $otp_channel
 * @property \Illuminate\Support\Carbon|null $banned_at
 */
class User extends Authenticatable
{
    /** @use HasFactory<UserFactory> */
    use HasApiTokens, HasFactory, Notifiable;

    protected $table = 'user';

    protected $primaryKey = 'id_user';

    /**
     * Nilai default atribut, selaras dengan default di migration.
     *
     * Penting karena 'role' TIDAK ada di $fillable (mencegah mass-assignment
     * privilege escalation): instance baru tetap membawa role 'user' di memori,
     * bukan NULL sampai di-refresh dari database.
     */
    protected $attributes = [
        'role' => 'user',
    ];

    /**
     * The attributes that are mass assignable.
     *
     * @var list<string>
     */
    protected $fillable = [
        'nama',
        'email',
        'google_id',
        'password',
        'status',
        'nomor_telepon',
        'lokasi',
        'avatar_path',
        'mata_uang',
        'last_seen_at',
        'banned_at',
        'ban_reason',
        'email_verified_at',
    ];

    protected $hidden = [
        'password',
        'remember_token',
        'otp_kode',
        'otp_channel',
    ];

    protected function casts(): array
    {
        return [
            'password' => 'hashed',
            'status' => 'boolean',
            'last_seen_at' => 'datetime',
            'banned_at' => 'datetime',
            'email_verified_at' => 'datetime',
            'nomor_telepon_verified_at' => 'datetime',
            'otp_expires_at' => 'datetime',
            'otp_verified_at' => 'datetime',
        ];
    }

    public function getNameAttribute(): string
    {
        return $this->nama;
    }

    public function getAvatarUrlAttribute(): ?string
    {
        $avatarPath = $this->getAttribute('avatar_path');

        if (!\is_string($avatarPath) || trim($avatarPath) === '') {
            return null;
        }

        if (filter_var($avatarPath, FILTER_VALIDATE_URL)) {
            return parse_url($avatarPath, PHP_URL_SCHEME) === 'https' ? $avatarPath : null;
        }

        return asset('storage/'.$avatarPath);
    }

    public function isAdmin(): bool
    {
        return $this->role === 'admin';
    }

    public function notifikasi(): HasMany
    {
        return $this->hasMany(Notifikasi::class, 'id_user', 'id_user');
    }

    public function isUser(): bool
    {
        return $this->role === 'user';
    }

    public function usesGoogleSignIn(): bool
    {
        return $this->google_id !== null;
    }

    public function isBanned(): bool
    {
        return $this->banned_at !== null;
    }

    public function dompet()
    {
        return $this->hasMany(Dompet::class, 'id_user', 'id_user');
    }

    public function targetTabungan()
    {
        return $this->hasMany(TargetTabungan::class, 'id_user', 'id_user');
    }

    public function transfer()
    {
        return $this->hasMany(Transfer::class, 'id_user', 'id_user');
    }
}
