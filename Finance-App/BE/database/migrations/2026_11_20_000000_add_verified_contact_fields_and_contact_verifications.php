<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('user', function (Blueprint $table): void {
            $table->timestamp('nomor_telepon_verified_at')->nullable()->after('nomor_telepon');
            $table->string('otp_channel', 16)->nullable()->after('otp_attempts');
        });

        Schema::create('user_contact_verifications', function (Blueprint $table): void {
            $table->id();
            $table->foreignId('id_user')->constrained('user', 'id_user')->cascadeOnDelete();
            $table->string('type', 16);
            $table->string('value', 255);
            $table->string('otp_hash');
            $table->timestamp('expires_at');
            $table->unsignedTinyInteger('attempts')->default(0);
            $table->timestamps();
            $table->unique(['id_user', 'type'], 'contact_verification_user_type_unique');
            $table->unique(['type', 'value'], 'contact_verification_type_value_unique');
            $table->index('expires_at');
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('user_contact_verifications');

        Schema::table('user', function (Blueprint $table): void {
            $table->dropColumn(['nomor_telepon_verified_at', 'otp_channel']);
        });
    }
};
