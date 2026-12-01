<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Support\Carbon;

/**
 * @property int $id_user
 * @property string $type
 * @property string $value
 * @property string $otp_hash
 * @property Carbon $expires_at
 * @property int $attempts
 */
class UserContactVerification extends Model
{
    protected $fillable = [
        'id_user',
        'type',
        'value',
        'otp_hash',
        'expires_at',
        'attempts',
    ];

    protected function casts(): array
    {
        return [
            'expires_at' => 'datetime',
        ];
    }
}
