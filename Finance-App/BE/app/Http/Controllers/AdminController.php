<?php

namespace App\Http\Controllers;

use App\Models\Transaksi;
use App\Models\Transfer;
use App\Models\User;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Illuminate\View\View;
use Illuminate\Validation\Rule;

class AdminController extends Controller
{
    public function index(): View
    {
        $today = now()->startOfDay();
        $days = [];
        $totalUsersByDay = [];
        $newUsersByDay = [];

        foreach (range(6, 0) as $daysAgo) {
            $date = $today->copy()->subDays($daysAgo);
            $days[] = $date->format('D');
            $newUsersByDay[] = User::where('role', 'user')
                ->whereDate('created_at', $date)
                ->count();
            $totalUsersByDay[] = User::where('role', 'user')
                ->where('created_at', '<', $date->copy()->addDay())
                ->count();
        }

        return view('admin.dashboard', [
            'summary' => [
                'total_user' => User::where('role', 'user')->count(),
                'user_aktif' => User::where('role', 'user')->where('status', true)->count(),
                'user_online' => User::where('role', 'user')->where('status', true)
                    ->where('last_seen_at', '>=', now()->subMinutes(5))
                    ->count(),
                'user_baru_minggu_ini' => User::where('role', 'user')
                    ->whereBetween('created_at', [$today->copy()->subDays(6), now()])
                    ->count(),
                'total_transaksi' => Transaksi::count(),
            ],
            'users' => User::where('role', 'user')->orderByDesc('id_user')->limit(5)->get(),
            'days' => $days,
            'chart' => [
                'total' => $totalUsersByDay,
                'fresh' => $newUsersByDay,
            ],
        ]);
    }

    public function manageUsers(): View
    {
        return view('admin.users', [
            'users' => User::where('role', 'user')
                ->whereNotNull('email_verified_at')
                ->orderBy('nama')
                ->paginate(15),
        ]);
    }

    public function verifyUsers(): View
    {
        return view('admin.verify-users', [
            'users' => User::where('role', 'user')
                ->whereNull('email_verified_at')
                ->orderBy('created_at', 'desc')
                ->paginate(15),
        ]);
    }


    public function apiDashboard(): JsonResponse
    {
        $today = now()->startOfDay();
        $days = [];
        $totalUsersByDay = [];
        $newUsersByDay = [];

        foreach (range(6, 0) as $daysAgo) {
            $date = $today->copy()->subDays($daysAgo);
            $days[] = $date->format('D');
            $newUsersByDay[] = User::whereDate('created_at', $date)->count();
            $totalUsersByDay[] = User::where('created_at', '<', $date->copy()->addDay())->count();
        }

        return response()->json([
            'summary' => [
                'total_user' => User::where('role', 'user')->count(),
                'user_aktif' => User::where('role', 'user')->where('status', true)->count(),
                'user_online' => User::where('role', 'user')
                    ->where('status', true)
                    ->where('last_seen_at', '>=', now()->subMinutes(5))
                    ->count(),
                'user_baru_minggu_ini' => User::where('role', 'user')->whereBetween('created_at', [$today->copy()->subDays(6), now()])->count(),
                'total_transaksi' => Transaksi::count(),
            ],
            'users' => User::where('role', 'user')->orderByDesc('id_user')->limit(5)->get(),
            'days' => $days,
            'chart' => [
                'total' => $totalUsersByDay,
                'fresh' => $newUsersByDay,
            ],
        ]);
    }

    public function apiUsers(Request $request): JsonResponse
    {
        $q = $request->input('q');
        $query = User::where('role', 'user')
            ->whereNotNull('email_verified_at')
            ->when($q, function ($query, $q) {
                return $query->where(function ($sub) use ($q) {
                    $sub->where('nama', 'like', "%{$q}%")
                        ->orWhere('email', 'like', "%{$q}%");
                });
            })
            ->orderBy('nama');

        return response()->json($query->paginate(20));
    }

    public function apiVerifyUsers(Request $request): JsonResponse
    {
        $q = $request->input('q');
        $query = User::where('role', 'user')
            ->whereNull('email_verified_at')
            ->when($q, function ($query, $q) {
                return $query->where(function ($sub) use ($q) {
                    $sub->where('nama', 'like', "%{$q}%")
                        ->orWhere('email', 'like', "%{$q}%");
                });
            })
            ->orderByDesc('created_at');

        return response()->json($query->paginate(20));
    }
public function toggleStatus(Request $request, User $user): \Illuminate\Http\JsonResponse|RedirectResponse
    {
        abort_if($user->is($request->user()), 422, 'Admin tidak dapat menonaktifkan akunnya sendiri.');
        abort_if($user->isAdmin(), 403, 'Status akun admin tidak dapat diubah dari halaman ini.');

        // Hanya untuk mengaktifkan kembali akun yang dibanned (unban)
        if ($user->banned_at !== null) {
            $user->update([
                'status' => true,
                'banned_at' => null,
                'ban_reason' => null,
            ]);

            if ($request->expectsJson()) {
                return response()->json([
                    'status' => 'active',
                    'message' => 'Akun user telah diaktifkan kembali.',
                ]);
            }

            return back()->with('status', 'Akun user telah diaktifkan kembali.');
        }

        // User tidak dibanned, tidak ada aksi yang diizinkan
        if ($request->expectsJson()) {
            return response()->json([
                'status' => 'no_change',
                'message' => 'Tidak ada perubahan status.',
            ]);
        }

        return back();
    }

    public function banUser(Request $request, User $user): \Illuminate\Http\JsonResponse|RedirectResponse
    {
        abort_if($user->isAdmin(), 403, 'Akun admin tidak dapat diblokir dari halaman ini.');
        abort_if($user->is($request->user()), 422, 'Admin tidak dapat memblokir akunnya sendiri.');

        $banning = $user->banned_at === null;

        if ($banning) {
            $validated = $request->validate([
                'ban_reason' => ['required', 'string', 'max:500'],
            ]);

            $user->update([
                'status' => false,
                'banned_at' => now(),
                'ban_reason' => $validated['ban_reason'],
            ]);
        } else {
            $user->update([
                'status' => true,
                'banned_at' => null,
                'ban_reason' => null,
            ]);
        }

        if ($request->expectsJson()) {
            return response()->json([
                'status' => $banning ? 'banned' : 'active',
                'message' => $banning ? 'Akun user telah diblokir.' : 'Akun user telah diaktifkan kembali.',
            ]);
        }

        return back()->with('status', $banning ? 'Akun user telah diblokir.' : 'Akun user telah diaktifkan kembali.');
    }

    public function verifyUser(Request $request, User $user): \Illuminate\Http\JsonResponse|RedirectResponse
    {
        abort_if($user->isAdmin(), 403, 'Akun admin tidak dapat diverifikasi dari halaman ini.');
        abort_if($user->is($request->user()), 422, 'Admin tidak dapat memverifikasi akunnya sendiri.');

        if ($user->email_verified_at !== null) {
            if ($request->expectsJson()) {
                return response()->json([
                    'message' => 'User sudah diverifikasi sebelumnya.',
                ], 409);
            }

            return back()->with('status', 'User sudah diverifikasi sebelumnya.');
        }

        $user->update([
            'email_verified_at' => now(),
            'status' => true,
            'banned_at' => null,
        ]);

        if ($request->expectsJson()) {
            return response()->json([
                'status' => 'verified',
                'message' => 'Akun user telah diverifikasi dan dapat login.',
            ]);
        }

        return back()->with('status', 'Akun user telah diverifikasi dan dapat login.');
    }

    public function updateUser(Request $request, User $user): JsonResponse
    {
        abort_if($user->isAdmin(), 403, 'Akun admin tidak dapat diubah dari halaman ini.');

        $validated = $request->validate([
            'name' => ['required', 'string', 'max:255'],
            'email' => [
                'required',
                'string',
                'lowercase',
                'email',
                'max:255',
                Rule::unique('user', 'email')->ignore($user->id_user, 'id_user'),
            ],
        ]);

        $user->update(['nama' => $validated['name'], 'email' => $validated['email']]);

        return response()->json(['name' => $user->nama, 'email' => $user->email]);
    }

    public function deleteUser(Request $request, User $user): JsonResponse|RedirectResponse
    {
        abort_if($user->isAdmin(), 403, 'Akun admin tidak dapat dihapus dari halaman ini.');
        abort_if($user->is($request->user()), 422, 'Admin tidak dapat menghapus akunnya sendiri.');

        // User inactive atau banned bisa dihapus (termasuk yang sudah tidak aktif 1 tahun)
        $isInactive = ! $user->status;
        $isBanned = $user->banned_at !== null;
        $lastActiveAt = $user->last_seen_at ?? $user->created_at;
        $longInactive = $lastActiveAt !== null
            && $lastActiveAt->diffInDays(now()) >= 365;

        if (! $isInactive && ! $isBanned && ! $longInactive) {
            return response()->json([
                'message' => 'User hanya bisa dihapus jika statusnya Inactive atau Banned.',
            ], 409);
        }

        \Illuminate\Support\Facades\DB::transaction(function () use ($user): void {
            $walletIds = $user->dompet()->pluck('id_dompet');

            // Hapus riwayat transfer terkait agar tidak melanggar foreign key constraint
            \App\Models\Transfer::query()
                ->whereIn('id_dompet_asal', $walletIds)
                ->orWhereIn('id_dompet_tujuan', $walletIds)
                ->delete();

            $user->delete();
        });

        return response()->json([], 204);
    }
}
