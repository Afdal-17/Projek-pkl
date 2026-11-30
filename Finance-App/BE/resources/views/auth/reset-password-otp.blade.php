<x-guest-layout>
    <div class="mb-4 text-sm text-gray-600">
        Masukkan kode 6 digit yang dikirim ke
        {{ $channel === 'whatsapp' ? 'WhatsApp' : 'email' }} Anda, lalu buat password baru.
    </div>

    <x-auth-session-status class="mb-4" :status="session('status')" />

    <form method="POST" action="{{ $channel === 'whatsapp' ? route('password.otp.phone.store') : route('password.otp.store') }}">
        @csrf

        <input type="hidden" name="{{ $channel === 'whatsapp' ? 'phone' : 'email' }}" value="{{ $recipient }}">

        <div>
            <x-input-label for="code" :value="__('Kode OTP')" />
            <x-text-input id="code" class="block mt-1 w-full" type="text" name="code"
                          inputmode="numeric" autocomplete="one-time-code" maxlength="6"
                          pattern="[0-9]{6}" required autofocus />
            <x-input-error :messages="$errors->get('code')" class="mt-2" />
        </div>

        @if ($channel === 'whatsapp')
            <x-input-error :messages="$errors->get('phone')" class="mt-2" />
        @else
            <x-input-error :messages="$errors->get('email')" class="mt-2" />
        @endif

        <div class="mt-4">
            <x-input-label for="password" :value="__('Password baru')" />
            <x-text-input id="password" class="block mt-1 w-full" type="password" name="password"
                          autocomplete="new-password" required />
            <x-input-error :messages="$errors->get('password')" class="mt-2" />
        </div>

        <div class="mt-4">
            <x-input-label for="password_confirmation" :value="__('Konfirmasi password baru')" />
            <x-text-input id="password_confirmation" class="block mt-1 w-full" type="password"
                          name="password_confirmation" autocomplete="new-password" required />
            <x-input-error :messages="$errors->get('password_confirmation')" class="mt-2" />
        </div>

        <div class="flex items-center justify-end mt-4">
            <x-primary-button>
                {{ __('Reset Password') }}
            </x-primary-button>
        </div>
    </form>
</x-guest-layout>
