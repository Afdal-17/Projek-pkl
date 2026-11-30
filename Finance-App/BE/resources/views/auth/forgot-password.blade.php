<x-guest-layout>
    <div class="mb-4 text-sm text-gray-600">
        {{ __('Reset your password using a code sent to your email or WhatsApp. Google accounts must sign in with Google.') }}
    </div>

    <!-- Session Status -->
    <x-auth-session-status class="mb-4" :status="session('status')" />

    <form method="POST" action="{{ route('password.email') }}">
        @csrf

        <!-- Email Address -->
        <div>
            <x-input-label for="email" :value="__('Email')" />
            <x-text-input id="email" class="block mt-1 w-full" type="email" name="email" :value="old('email')" required autofocus />
            <x-input-error :messages="$errors->get('email')" class="mt-2" />
        </div>

        <div class="flex items-center justify-end mt-4">
            <x-primary-button>
                {{ __('Send Reset Code') }}
            </x-primary-button>
        </div>
    </form>

    <div class="my-6 border-t border-gray-200"></div>

    <form method="POST" action="{{ route('password.phone.email') }}">
        @csrf

        <div>
            <x-input-label for="phone" :value="__('Phone number')" />
            <x-text-input id="phone" class="block mt-1 w-full" type="tel" name="phone"
                          :value="old('phone')" placeholder="081234567890" />
            <x-input-error :messages="$errors->get('phone')" class="mt-2" />
        </div>

        <div class="flex items-center justify-end mt-4">
            <x-primary-button>
                {{ __('Send WhatsApp Code') }}
            </x-primary-button>
        </div>
    </form>

    <p class="mt-4 text-sm text-center text-gray-600">
        Google account?
        <a href="{{ route('auth.google') }}" class="font-semibold text-dark hover:underline">Sign in with Google</a>
    </p>
</x-guest-layout>
