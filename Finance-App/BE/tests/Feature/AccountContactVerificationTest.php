<?php

namespace Tests\Feature;

use App\Mail\AccountContactVerificationMail;
use App\Models\User;
use App\Models\UserContactVerification;
use App\Services\GoogleIdTokenVerifier;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Mail;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class AccountContactVerificationTest extends TestCase
{
    use RefreshDatabase;

    public function test_email_change_is_pending_until_email_otp_is_verified(): void
    {
        Mail::fake();
        $user = User::factory()->create([
            'email' => 'current@example.test',
            'email_verified_at' => now(),
        ]);
        Sanctum::actingAs($user);

        $this->patchJson('/api/account', [
            'name' => 'Updated User',
            'email' => 'next@example.test',
            'currency' => 'USD',
        ])->assertStatus(202)
            ->assertJsonPath('status', 'verification_required')
            ->assertJsonPath('type', 'email')
            ->assertJsonPath('destination_masked', 'n***@example.test');

        $this->assertSame('current@example.test', $user->fresh()->email);
        $this->assertDatabaseHas('user_contact_verifications', [
            'id_user' => $user->id_user,
            'type' => 'email',
            'value' => 'next@example.test',
        ]);

        $code = null;
        Mail::assertSent(AccountContactVerificationMail::class, function (AccountContactVerificationMail $mail) use (&$code): bool {
            $code = $mail->kode;

            return $mail->hasTo('next@example.test');
        });

        $this->postJson('/api/account/contact-verifications/verify', [
            'type' => 'email',
            'code' => $code,
        ])->assertOk()
            ->assertJsonPath('status', 'verified')
            ->assertJsonPath('contact.email', 'next@example.test')
            ->assertJsonPath('google_sign_in_disabled', false)
            ->assertJsonPath('google_sign_in_replaced', false)
            ->assertJsonPath('message', 'Kontak berhasil diverifikasi.');

        $this->assertSame('next@example.test', $user->fresh()->email);
        $this->assertNotNull($user->fresh()->email_verified_at);
        $this->assertDatabaseMissing('user_contact_verifications', ['id_user' => $user->id_user]);

        $this->postJson('/api/forgot-password', [
            'email' => 'next@example.test',
        ])->assertOk();
    }

    public function test_google_account_email_change_requires_a_new_google_id_token(): void
    {
        Mail::fake();
        $user = User::factory()->create([
            'email' => 'current@example.test',
            'email_verified_at' => now(),
            'google_id' => 'previous-google-sub',
        ]);
        Sanctum::actingAs($user);

        $this->patchJson('/api/account', [
            'name' => $user->nama,
            'email' => 'next@example.test',
            'currency' => 'USD',
        ])->assertStatus(202);

        $code = null;
        Mail::assertSent(AccountContactVerificationMail::class, function (AccountContactVerificationMail $mail) use (&$code): bool {
            $code = $mail->kode;

            return $mail->hasTo('next@example.test');
        });

        $this->postJson('/api/account/contact-verifications/verify', [
            'type' => 'email',
            'code' => $code,
        ])->assertUnprocessable()
            ->assertJsonValidationErrors('google_id_token');

        $this->assertSame('current@example.test', $user->fresh()->email);
        $this->assertSame('previous-google-sub', $user->fresh()->google_id);
        $this->assertDatabaseHas('user_contact_verifications', [
            'id_user' => $user->id_user,
            'type' => 'email',
            'value' => 'next@example.test',
        ]);
    }

    public function test_web_email_change_replaces_google_sign_in_with_new_verified_identity(): void
    {
        Mail::fake();
        $user = User::factory()->create([
            'email' => 'current@example.test',
            'email_verified_at' => now(),
            'google_id' => 'previous-google-sub',
        ]);
        $this->actingAs($user);
        $this->mock(GoogleIdTokenVerifier::class)
            ->shouldReceive('verify')
            ->once()
            ->with('new-google-id-token')
            ->andReturn([
                'email' => 'next@example.test',
                'sub' => 'new-google-sub',
            ]);

        $this->post(route('account.contact-verifications.store'), [
            'type' => 'email',
            'value' => 'next@example.test',
        ])->assertRedirect(route('account'));

        $code = null;
        Mail::assertSent(AccountContactVerificationMail::class, function (AccountContactVerificationMail $mail) use (&$code): bool {
            $code = $mail->kode;

            return $mail->hasTo('next@example.test');
        });

        $this->post(route('account.contact-verifications.verify'), [
            'type' => 'email',
            'code' => $code,
            'google_id_token' => 'new-google-id-token',
        ])->assertRedirect(route('account'))
            ->assertSessionHas('status', 'email-verified-google-sign-in-replaced');

        $this->get(route('account'))->assertOk()
            ->assertSee('Login Google sekarang menggunakan akun Google baru.');

        $this->assertSame('new-google-sub', $user->fresh()->google_id);
    }

    public function test_reverifying_the_same_email_keeps_existing_google_sign_in(): void
    {
        Mail::fake();
        $user = User::factory()->create([
            'email' => 'current@example.test',
            'email_verified_at' => null,
            'google_id' => 'existing-google-sub',
        ]);
        Sanctum::actingAs($user);

        $this->postJson('/api/account/contact-verifications', [
            'type' => 'email',
            'value' => 'CURRENT@example.test',
        ])->assertStatus(202);

        $code = null;
        Mail::assertSent(AccountContactVerificationMail::class, function (AccountContactVerificationMail $mail) use (&$code): bool {
            $code = $mail->kode;

            return $mail->hasTo('current@example.test');
        });

        $this->postJson('/api/account/contact-verifications/verify', [
            'type' => 'email',
            'code' => $code,
        ])->assertOk()
            ->assertJsonPath('google_sign_in_disabled', false);

        $this->assertSame('existing-google-sub', $user->fresh()->google_id);
    }

    public function test_phone_change_is_pending_until_whatsapp_otp_is_verified(): void
    {
        config(['services.fonnte.token' => 'test-token']);
        Http::fake([
            'api.fonnte.com/*' => Http::response(['status' => true, 'detail' => 'success']),
        ]);
        $user = User::factory()->create([
            'email' => null,
            'nomor_telepon' => '081111111111',
            'nomor_telepon_verified_at' => now(),
        ]);
        Sanctum::actingAs($user);

        $this->patchJson('/api/account', [
            'name' => $user->nama,
            'phone' => '+628123456789',
            'currency' => 'USD',
        ])->assertStatus(202)
            ->assertJsonPath('type', 'phone')
            ->assertJsonPath('destination_masked', '+628*******89');

        $this->assertSame('081111111111', $user->fresh()->nomor_telepon);
        $code = null;
        Http::assertSent(function ($request) use (&$code): bool {
            if (! str_contains($request->url(), 'api.fonnte.com/send')) {
                return false;
            }

            preg_match('/(?<!\d)(\d{6})(?!\d)/', (string) $request['message'], $matches);
            $code = $matches[1] ?? null;

            return $request['target'] === '628123456789';
        });

        $this->postJson('/api/account/contact-verifications/verify', [
            'type' => 'phone',
            'code' => $code,
        ])->assertOk()
            ->assertJsonPath('status', 'verified')
            ->assertJsonPath('contact.nomor_telepon', '+628123456789');

        $this->assertSame('+628123456789', $user->fresh()->nomor_telepon);
        $this->assertNotNull($user->fresh()->nomor_telepon_verified_at);
    }

    public function test_existing_unverified_phone_can_be_reverified_without_changing_its_value(): void
    {
        config(['services.fonnte.token' => 'test-token']);
        Http::fake([
            'api.fonnte.com/*' => Http::response(['status' => true, 'detail' => 'success']),
        ]);
        $user = User::factory()->create([
            'nomor_telepon' => '081234567890',
            'nomor_telepon_verified_at' => null,
        ]);
        Sanctum::actingAs($user);

        $this->postJson('/api/account/contact-verifications', [
            'type' => 'phone',
            'value' => '081234567890',
        ])->assertStatus(202);

        $code = null;
        Http::assertSent(function ($request) use (&$code): bool {
            preg_match('/(?<!\d)(\d{6})(?!\d)/', (string) $request['message'], $matches);
            $code = $matches[1] ?? null;

            return $request['target'] === '6281234567890';
        });

        $this->postJson('/api/account/contact-verifications/verify', [
            'type' => 'phone',
            'code' => $code,
        ])->assertOk();

        $this->assertSame('+6281234567890', $user->fresh()->nomor_telepon);
        $this->assertNotNull($user->fresh()->nomor_telepon_verified_at);
    }

    public function test_legacy_profile_route_cannot_change_email_without_verification(): void
    {
        Mail::fake();
        $user = User::factory()->create(['email' => 'current@example.test']);

        $this->actingAs($user)->patch('/profile', [
            'name' => 'Profile User',
            'email' => 'next@example.test',
        ])->assertRedirect(route('account'))
            ->assertSessionHas('status', 'contact-verification-required');

        $this->assertSame('current@example.test', $user->fresh()->email);
        $this->assertDatabaseHas('user_contact_verifications', [
            'id_user' => $user->id_user,
            'type' => 'email',
            'value' => 'next@example.test',
        ]);
        Mail::assertSent(AccountContactVerificationMail::class);
    }

    public function test_one_contact_method_must_be_verified_before_changing_another(): void
    {
        Mail::fake();
        $user = User::factory()->create([
            'email' => 'current@example.test',
            'nomor_telepon' => '081111111111',
        ]);
        Sanctum::actingAs($user);

        $this->patchJson('/api/account', [
            'name' => $user->nama,
            'email' => 'next@example.test',
            'phone' => '081222222222',
            'currency' => 'USD',
        ])->assertUnprocessable()
            ->assertJsonValidationErrors('contact');

        $this->assertSame('current@example.test', $user->fresh()->email);
        $this->assertSame('081111111111', $user->fresh()->nomor_telepon);
        $this->assertSame(0, UserContactVerification::count());
        Mail::assertNothingSent();
    }

    public function test_updating_other_profile_fields_does_not_start_otp_for_unchanged_unverified_phone(): void
    {
        Mail::fake();
        $user = User::factory()->create([
            'nomor_telepon' => '081234567890',
            'nomor_telepon_verified_at' => null,
        ]);
        Sanctum::actingAs($user);

        $this->patchJson('/api/account', [
            'name' => 'Updated Name',
            'currency' => 'USD',
        ])->assertOk()
            ->assertJsonPath('status', 'profile-updated');

        $this->assertSame('Updated Name', $user->fresh()->nama);
        $this->assertSame('081234567890', $user->fresh()->nomor_telepon);
        $this->assertDatabaseMissing('user_contact_verifications', ['id_user' => $user->id_user]);
        Mail::assertNothingSent();
        Http::assertNothingSent();
    }

    public function test_contact_already_owned_by_another_user_is_rejected(): void
    {
        Mail::fake();
        User::factory()->create(['email' => 'taken@example.test']);
        $user = User::factory()->create(['email' => 'current@example.test']);
        Sanctum::actingAs($user);

        $this->postJson('/api/account/contact-verifications', [
            'type' => 'email',
            'value' => 'TAKEN@example.test',
        ])->assertUnprocessable()
            ->assertJsonValidationErrors('email');

        $this->assertSame('current@example.test', $user->fresh()->email);
        Mail::assertNothingSent();
    }

    public function test_phone_already_owned_in_local_number_format_is_rejected(): void
    {
        config(['services.fonnte.token' => 'test-token']);
        Http::fake();
        User::factory()->create(['nomor_telepon' => '081234567890']);
        $user = User::factory()->create(['nomor_telepon' => '081111111111']);
        Sanctum::actingAs($user);

        $this->postJson('/api/account/contact-verifications', [
            'type' => 'phone',
            'value' => '+6281234567890',
        ])->assertUnprocessable()
            ->assertJsonValidationErrors('nomor_telepon');

        $this->assertSame('081111111111', $user->fresh()->nomor_telepon);
        Http::assertNothingSent();
    }

    public function test_wrong_contact_code_does_not_replace_existing_contact(): void
    {
        Mail::fake();
        $user = User::factory()->create(['email' => 'current@example.test']);
        Sanctum::actingAs($user);

        $this->postJson('/api/account/contact-verifications', [
            'type' => 'email',
            'value' => 'next@example.test',
        ])->assertStatus(202);

        $this->postJson('/api/account/contact-verifications/verify', [
            'type' => 'email',
            'code' => '000000',
        ])->assertUnprocessable()
            ->assertJsonValidationErrors('code');

        $this->assertSame('current@example.test', $user->fresh()->email);
    }

    public function test_expired_contact_code_is_deleted_without_replacing_existing_contact(): void
    {
        Mail::fake();
        $user = User::factory()->create(['email' => 'current@example.test']);
        Sanctum::actingAs($user);

        $this->postJson('/api/account/contact-verifications', [
            'type' => 'email',
            'value' => 'next@example.test',
        ])->assertStatus(202);

        $this->travel(11)->minutes();

        $this->postJson('/api/account/contact-verifications/verify', [
            'type' => 'email',
            'code' => '123456',
        ])->assertUnprocessable()
            ->assertJsonValidationErrors('code');

        $this->assertSame('current@example.test', $user->fresh()->email);
        $this->assertDatabaseMissing('user_contact_verifications', ['id_user' => $user->id_user]);
    }

    public function test_contact_code_is_invalidated_after_five_wrong_attempts(): void
    {
        Mail::fake();
        $user = User::factory()->create(['email' => 'current@example.test']);
        Sanctum::actingAs($user);
        $this->postJson('/api/account/contact-verifications', [
            'type' => 'email',
            'value' => 'next@example.test',
        ])->assertStatus(202);

        for ($attempt = 0; $attempt < 5; $attempt++) {
            $this->postJson('/api/account/contact-verifications/verify', [
                'type' => 'email',
                'code' => '000000',
            ])->assertUnprocessable();
        }

        $this->assertSame('current@example.test', $user->fresh()->email);
        $this->assertDatabaseMissing('user_contact_verifications', ['id_user' => $user->id_user]);
    }

    public function test_expired_pending_contact_does_not_reserve_address_for_other_users(): void
    {
        Mail::fake();
        $firstUser = User::factory()->create(['email' => 'first@example.test']);
        Sanctum::actingAs($firstUser);

        $this->postJson('/api/account/contact-verifications', [
            'type' => 'email',
            'value' => 'available@example.test',
        ])->assertStatus(202);

        $this->travel(11)->minutes();

        $secondUser = User::factory()->create(['email' => 'second@example.test']);
        Sanctum::actingAs($secondUser);
        $this->postJson('/api/account/contact-verifications', [
            'type' => 'email',
            'value' => 'available@example.test',
        ])->assertStatus(202);

        $this->assertDatabaseHas('user_contact_verifications', [
            'id_user' => $secondUser->id_user,
            'type' => 'email',
            'value' => 'available@example.test',
        ]);
        $this->assertDatabaseMissing('user_contact_verifications', [
            'id_user' => $firstUser->id_user,
            'type' => 'email',
            'value' => 'available@example.test',
        ]);
    }

    public function test_email_registration_cannot_claim_a_contact_reserved_for_verification(): void
    {
        Mail::fake();
        $user = User::factory()->create(['email' => 'current@example.test']);
        Sanctum::actingAs($user);

        $this->postJson('/api/account/contact-verifications', [
            'type' => 'email',
            'value' => 'reserved@example.test',
        ])->assertStatus(202);

        $this->postJson('/api/register', [
            'nama' => 'New User',
            'email' => 'reserved@example.test',
            'password' => 'password123',
        ])->assertUnprocessable()
            ->assertJsonValidationErrors('email');

        $this->assertDatabaseMissing('user', ['email' => 'reserved@example.test']);
    }

    public function test_phone_registration_cannot_claim_a_reserved_number_in_another_format(): void
    {
        config(['services.fonnte.token' => 'test-token']);
        Http::fake([
            'api.fonnte.com/*' => Http::response(['status' => true, 'detail' => 'success']),
        ]);
        $user = User::factory()->create(['email' => 'current@example.test']);
        Sanctum::actingAs($user);

        $this->postJson('/api/account/contact-verifications', [
            'type' => 'phone',
            'value' => '+6281234567890',
        ])->assertStatus(202);

        $this->postJson('/api/register', [
            'nama' => 'New User',
            'phone' => '081234567890',
            'password' => 'password123',
        ])->assertUnprocessable()
            ->assertJsonValidationErrors('nomor_telepon');

        $this->assertDatabaseMissing('user', ['nomor_telepon' => '081234567890']);
    }
}
