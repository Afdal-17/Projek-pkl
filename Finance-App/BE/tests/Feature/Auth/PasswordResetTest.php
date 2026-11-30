<?php

namespace Tests\Feature\Auth;

use App\Mail\PasswordResetOtpMail;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Mail;
use Tests\TestCase;

class PasswordResetTest extends TestCase
{
    use RefreshDatabase;

    public function test_forgot_password_screen_can_be_rendered(): void
    {
        $response = $this->get('/forgot-password');

        $response->assertStatus(200);
    }

    public function test_web_password_reset_request_sends_email_otp(): void
    {
        Mail::fake();

        $user = User::factory()->create();

        $response = $this->post('/forgot-password', ['email' => $user->email]);
        $response->assertRedirect(route('password.reset.otp'));
        $response->assertSessionHas('status');

        Mail::assertSent(PasswordResetOtpMail::class, fn (PasswordResetOtpMail $mail): bool => $mail->hasTo($user->email));
    }

    public function test_api_password_reset_request_sends_email_otp_but_hides_unknown_accounts(): void
    {
        Mail::fake();

        $user = User::factory()->create();

        $knownEmailResponse = $this->postJson('/api/forgot-password', [
            'email' => $user->email,
        ]);
        $unknownEmailResponse = $this->postJson('/api/forgot-password', [
            'email' => 'unknown@example.test',
        ]);

        $knownEmailResponse
            ->assertOk()
            ->assertJson(['message' => __('passwords.sent')]);
        $unknownEmailResponse
            ->assertOk()
            ->assertExactJson($knownEmailResponse->json());

        Mail::assertSent(PasswordResetOtpMail::class, fn (PasswordResetOtpMail $mail): bool => $mail->hasTo($user->email));
    }

    public function test_google_account_is_directed_to_google_sign_in_instead_of_password_reset(): void
    {
        Mail::fake();

        $googleUser = User::factory()->create([
            'google_id' => 'google-reset-blocked',
        ]);
        $localUser = User::factory()->create();

        $googleResponse = $this->postJson('/api/forgot-password', [
            'email' => $googleUser->email,
        ]);
        $localResponse = $this->postJson('/api/forgot-password', [
            'email' => $localUser->email,
        ]);

        $googleResponse->assertStatus(409)
            ->assertJsonPath('login_method', 'google');
        $localResponse->assertOk();
        Mail::assertSent(PasswordResetOtpMail::class, fn (PasswordResetOtpMail $mail): bool => $mail->hasTo($localUser->email));
        Mail::assertNotSent(PasswordResetOtpMail::class, fn (PasswordResetOtpMail $mail): bool => $mail->hasTo($googleUser->email));
    }

    public function test_google_account_cannot_reset_password_with_an_existing_token(): void
    {
        $user = User::factory()->create([
            'google_id' => 'google-reset-blocked',
            'password' => 'original-password',
        ]);
        $originalPassword = $user->password;
        $token = 'existing-reset-token';
        $emailKey = hash('sha256', strtolower($user->email));

        Cache::store('array')->put(
            'password-reset:token:'.$emailKey,
            Hash::make($token),
            now()->addMinutes(60),
        );

        $this->postJson('/api/reset-password', [
            'token' => $token,
            'email' => $user->email,
            'password' => 'new-password-123',
            'password_confirmation' => 'new-password-123',
        ])->assertStatus(409);

        $this->assertSame($originalPassword, $user->fresh()->password);
    }

    public function test_api_password_reset_still_works_for_a_local_account(): void
    {
        $user = User::factory()->create();
        $token = 'local-reset-token';
        $emailKey = hash('sha256', strtolower($user->email));

        Cache::store('array')->put(
            'password-reset:token:'.$emailKey,
            Hash::make($token),
            now()->addMinutes(60),
        );

        $this->postJson('/api/reset-password', [
            'token' => $token,
            'email' => $user->email,
            'password' => 'new-password-123',
            'password_confirmation' => 'new-password-123',
        ])->assertOk();

        $this->assertTrue(Hash::check('new-password-123', $user->fresh()->password));
    }

    public function test_google_account_cannot_reset_password_through_the_web_form(): void
    {
        $user = User::factory()->create([
            'google_id' => 'google-web-reset-blocked',
            'password' => 'original-password',
        ]);
        $originalPassword = $user->password;
        $token = 'existing-reset-token';
        $emailKey = hash('sha256', strtolower($user->email));

        Cache::store('array')->put(
            'password-reset:token:'.$emailKey,
            Hash::make($token),
            now()->addMinutes(60),
        );

        $this->from(route('password.reset', [
            'token' => $token,
            'email' => $user->email,
        ]))->post('/reset-password', [
            'token' => $token,
            'email' => $user->email,
            'password' => 'new-password-123',
            'password_confirmation' => 'new-password-123',
        ])
            ->assertRedirect(route('password.reset', [
                'token' => $token,
                'email' => $user->email,
            ]))
            ->assertSessionHasErrors('email');

        $this->assertSame($originalPassword, $user->fresh()->password);
    }

    public function test_google_account_does_not_see_the_password_reset_form(): void
    {
        $user = User::factory()->create([
            'google_id' => 'google-reset-screen-blocked',
        ]);
        $token = 'existing-reset-token';
        $emailKey = hash('sha256', strtolower($user->email));

        Cache::store('array')->put(
            'password-reset:token:'.$emailKey,
            Hash::make($token),
            now()->addMinutes(60),
        );

        $this->get(route('password.reset', [
            'token' => $token,
            'email' => $user->email,
        ]))
            ->assertRedirect(route('password.request'))
            ->assertSessionHasErrors('email');
    }

    public function test_web_password_reset_directs_google_accounts_to_google_sign_in(): void
    {
        Mail::fake();

        $user = User::factory()->create([
            'google_id' => 'google-web-reset-blocked',
        ]);

        $this->post('/forgot-password', ['email' => $user->email])
            ->assertRedirect(route('auth.google'))
            ->assertSessionHas('status');

        Mail::assertNotSent(PasswordResetOtpMail::class);
    }

    public function test_legacy_reset_password_screen_can_be_rendered_for_existing_links(): void
    {
        $user = User::factory()->create();
        $token = 'existing-reset-token';
        $emailKey = hash('sha256', strtolower($user->email));
        Cache::store('array')->put(
            'password-reset:token:'.$emailKey,
            Hash::make($token),
            now()->addMinutes(60),
        );

        $this->get(route('password.reset', [
            'token' => $token,
            'email' => $user->email,
        ]))->assertOk();
    }

    public function test_api_password_can_be_reset_with_email_otp(): void
    {
        Mail::fake();

        $user = User::factory()->create();

        $this->postJson('/api/forgot-password', ['email' => $user->email])->assertOk();
        $code = null;
        Mail::assertSent(PasswordResetOtpMail::class, function (PasswordResetOtpMail $mail) use ($user, &$code): bool {
            if (! $mail->hasTo($user->email)) {
                return false;
            }

            $code = $mail->kode;

            return true;
        });

        $this->postJson('/api/reset-password', [
            'email' => $user->email,
            'code' => $code,
            'password' => 'new-password-123',
            'password_confirmation' => 'new-password-123',
        ])->assertOk();

        $this->assertTrue(Hash::check('new-password-123', $user->fresh()->password));
    }

    public function test_web_password_can_be_reset_with_email_otp(): void
    {
        Mail::fake();

        $user = User::factory()->create();

        $this->post('/forgot-password', ['email' => $user->email])
            ->assertRedirect(route('password.reset.otp'));
        $this->get(route('password.reset.otp'))->assertOk();

        $code = null;
        Mail::assertSent(PasswordResetOtpMail::class, function (PasswordResetOtpMail $mail) use ($user, &$code): bool {
            if (! $mail->hasTo($user->email)) {
                return false;
            }

            $code = $mail->kode;

            return true;
        });

        $this->post(route('password.otp.store'), [
            'email' => $user->email,
            'code' => $code,
            'password' => 'new-password-123',
            'password_confirmation' => 'new-password-123',
        ])->assertRedirect(route('login'));

        $this->assertTrue(Hash::check('new-password-123', $user->fresh()->password));
    }

    public function test_email_reset_otp_expires_after_ten_minutes(): void
    {
        Mail::fake();

        $user = User::factory()->create();
        $this->postJson('/api/forgot-password', ['email' => $user->email])->assertOk();

        $code = null;
        Mail::assertSent(PasswordResetOtpMail::class, function (PasswordResetOtpMail $mail) use ($user, &$code): bool {
            if (! $mail->hasTo($user->email)) {
                return false;
            }

            $code = $mail->kode;

            return true;
        });

        $this->travel(11)->minutes();

        $this->postJson('/api/reset-password', [
            'email' => $user->email,
            'code' => $code,
            'password' => 'new-password-123',
            'password_confirmation' => 'new-password-123',
        ])->assertUnprocessable()
            ->assertJsonValidationErrors('code');

        $this->assertFalse(Hash::check('new-password-123', $user->fresh()->password));
    }

    public function test_email_reset_otp_is_locked_after_five_wrong_attempts(): void
    {
        Mail::fake();

        $user = User::factory()->create();
        $this->postJson('/api/forgot-password', ['email' => $user->email])->assertOk();

        for ($attempt = 0; $attempt < 5; $attempt++) {
            $this->postJson('/api/reset-password', [
                'email' => $user->email,
                'code' => '000000',
                'password' => 'new-password-123',
                'password_confirmation' => 'new-password-123',
            ])->assertUnprocessable();
        }

        $this->assertFalse(Hash::check('new-password-123', $user->fresh()->password));
    }
}
