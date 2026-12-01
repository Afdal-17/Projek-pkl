@extends('layouts.admin')

@section('title', 'Verify Users')

@section('content')

@php
    $userRows = $users->getCollection()->map(fn ($user) => [
        'id' => $user->id_user,
        'name' => $user->nama,
        'email' => $user->email,
        'avatar' => $user->avatar_url,
        'phone' => $user->nomor_telepon,
        'created_at' => $user->created_at->format('d M Y H:i'),
        'created_diff' => $user->created_at->diffForHumans(),
    ])->values();
@endphp

<div
    x-data="{
        users: @js($userRows),

        async verifyUser(user) {
            if (!confirm('Verifikasi user ' + user.name + '?')) return;

            const response = await fetch('/admin/users/' + user.id + '/verify', {
                method: 'PATCH',
                headers: {
                    'X-CSRF-TOKEN': @js(csrf_token()),
                    'Accept': 'application/json',
                },
            });

            if (response.ok) {
                // Hapus dari list
                this.users = this.users.filter(u => u.id !== user.id);
                alert('User berhasil diverifikasi dan dipindahkan ke Manage User.');
            } else {
                const result = await response.json().catch(() => ({}));
                alert(result.message || 'Gagal memverifikasi user.');
            }
        }
    }"
>

    {{-- Header --}}
    <div class="flex items-start justify-between">
        <div>
            <h1 class="text-3xl font-bold">Verify Users</h1>
            <p class="mt-1 text-sm text-muted">Verifikasi user yang mendaftar untuk mengaktifkan akun mereka.</p>
        </div>
    </div>


    {{-- Card table --}}
    <x-card class="mt-8 overflow-hidden">

        {{-- Header + search --}}
        <div class="flex flex-wrap items-center justify-between gap-3 border-b border-line px-6 py-4">
            <div>
                <h2 class="text-xl font-bold">Unverified Users</h2>
                <p class="mt-0.5 text-xs text-muted" x-text="users.length + ' users menunggu verifikasi'"></p>
            </div>

            <form method="GET" action="{{ route('admin.verify-users') }}" class="relative w-full sm:w-64">
                <input
                    type="text"
                    name="q"
                    value="{{ $search }}"
                    placeholder="Search by name, email, or phone..."
                    class="w-full rounded-lg border border-line bg-white py-2 pl-9 pr-16 text-sm focus:border-brand focus:outline-none focus:ring-2 focus:ring-brand/20"
                >
                <x-icon name="search" size="h-4 w-4"
                    class="pointer-events-none absolute left-3 top-1/2 -translate-y-1/2 text-muted" />
                <button type="submit" class="absolute right-2 top-1/2 -translate-y-1/2 text-xs font-medium text-brand">
                    {{ __('admin.search') }}
                </button>
            </form>
        </div>

        {{-- Table header --}}
        <div class="overflow-x-auto">
        <div class="min-w-[640px]">
        <div x-show="users.length > 0" class="grid grid-cols-[2fr_2.6fr_1.5fr_1fr] gap-4 bg-gray-50 px-6 py-3 text-xs font-semibold text-muted">
            <span>Name</span>
            <span>Email</span>
            <span>Registered</span>
            <span>Action</span>
        </div>

        {{-- Table body --}}
        <template x-for="u in users" :key="u.id">
            <div class="grid grid-cols-[2fr_2.6fr_1.5fr_1fr] items-center gap-4 border-t border-line px-6 py-3 text-sm">

                <div class="flex items-center gap-3">
                    <template x-if="u.avatar">
                        <img :src="u.avatar" :alt="u.name" class="h-8 w-8 rounded-full object-cover ring-1 ring-line">
                    </template>
                    <template x-if="!u.avatar">
                        <span class="flex h-8 w-8 items-center justify-center rounded-full bg-warn-soft text-xs font-semibold text-warn"
                              x-text="u.name.charAt(0).toUpperCase()"></span>
                    </template>
                    <span class="font-medium" x-text="u.name"></span>
                </div>

                <div class="text-muted">
                    <span x-text="u.email || '—'"></span>
                    <template x-if="u.phone">
                        <div class="text-xs" x-text="u.phone"></div>
                    </template>
                </div>

                <div>
                    <span class="text-muted" x-text="u.created_diff"></span>
                    <div class="text-xs text-muted" x-text="u.created_at"></div>
                </div>

                <div class="flex items-center gap-2">
                    <button type="button" title="Verify User" x-on:click="verifyUser(u)"
                            class="flex h-8 w-8 items-center justify-center rounded-md bg-income-soft text-income hover:opacity-80">
                        <x-icon name="check" size="h-4 w-4" />
                    </button>
                </div>

            </div>
        </template>

        </div>
        </div>

        {{-- Empty state --}}
        <div x-show="users.length === 0" class="border-t border-line px-6 py-10 text-center text-sm text-muted">
            <template x-if="search">
                <p>No users found matching your search.</p>
            </template>
            <template x-if="!search">
                <p>No users waiting for verification.</p>
            </template>
        </div>

    </x-card>

</div>

@endsection
