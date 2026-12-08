import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

enum PopupType { info, warning, error, success }

/// Displays a full-width bottom SnackBar that automatically dismisses after a few seconds.
void showAppPopup(
  BuildContext context,
  String message, {
  String? title,
  PopupType type = PopupType.warning,
  VoidCallback? onConfirm,
  Duration? duration,
}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) {
    onConfirm?.call();
    return;
  }

  final cleanMsg = _translateToEnglish(message);
  final resolvedDuration =
      duration ??
      (type == PopupType.error
          ? const Duration(seconds: 4)
          : const Duration(seconds: 3));

  Color bgColor;
  switch (type) {
    case PopupType.error:
      bgColor = const Color(0xFFDC2626);
      break;
    case PopupType.success:
      bgColor = const Color(0xFF16A34A);
      break;
    case PopupType.warning:
      bgColor = const Color(0xFFD97706);
      break;
    case PopupType.info:
      bgColor = AppColors.brand;
      break;
  }

  messenger.clearSnackBars();
  final controller = messenger.showSnackBar(
    SnackBar(
      backgroundColor: bgColor,
      duration: resolvedDuration,
      content: Text(
        cleanMsg,
        style: const TextStyle(color: Colors.white),
      ),
    ),
  );

  if (onConfirm != null) {
    controller.closed.then((_) => onConfirm());
  }
}

/// Alias for [showAppPopup] ensuring backwards compatibility with existing callers.
void showComingSoon(
  BuildContext context,
  String message, {
  String? title,
  PopupType type = PopupType.warning,
}) {
  showAppPopup(context, message, title: title, type: type);
}

String _translateToEnglish(String raw) {
  final text = raw.trim();

  if (text.contains('tidak mencukupi untuk transaksi ini')) {
    return 'Insufficient wallet balance for this transaction.';
  }
  if (text.contains('Saldo dompet asal tidak mencukupi')) {
    return 'Insufficient source wallet balance.';
  }
  if (text.contains('tidak mencukupi')) {
    return 'Insufficient balance for this action.';
  }
  if (text.contains('baru saja dicatat')) {
    return 'This entry was recently recorded. Please wait a moment before trying again.';
  }
  if (text.contains('Target tabungan berhasil dibuat')) {
    return 'Savings goal successfully created.';
  }
  if (text.contains('Target tabungan berhasil diperbarui')) {
    return 'Savings goal successfully updated.';
  }
  if (text.contains('Target tabungan berhasil dihapus')) {
    return 'Savings goal successfully deleted.';
  }
  if (text.contains('Dompet berhasil dibuat') ||
      text.contains('berhasil ditambahkan')) {
    return 'Wallet successfully created.';
  }
  if (text.contains('Dompet berhasil diperbarui')) {
    return 'Wallet successfully updated.';
  }
  if (text.contains('Dompet berhasil dihapus')) {
    return 'Wallet successfully deleted.';
  }
  if (text.contains('Transaksi berhasil')) {
    return 'Transaction successfully created.';
  }
  if (text.contains('Transfer berhasil')) {
    return 'Transfer completed successfully.';
  }
  if (text.contains('Initial savings tidak boleh melebihi')) {
    return 'Initial savings cannot exceed wallet balance or target amount.';
  }
  if (text.contains('Silakan masukkan nama target dan nominal target')) {
    return 'Please enter target name and target amount.';
  }
  if (text.contains('Silakan pilih dompet terlebih dahulu')) {
    return 'Please select a wallet first.';
  }
  if (text.contains('Gagal membuat target tabungan')) {
    return 'Failed to create savings goal.';
  }
  if (text.contains('Gagal menambahkan dompet ke server')) {
    return 'Failed to add wallet to server.';
  }
  if (text.contains('Gagal memperbarui dompet')) {
    return 'Failed to update wallet.';
  }
  if (text.contains('Koneksi gagal:')) {
    return text.replaceAll('Koneksi gagal:', 'Connection failed:');
  }
  if (text.contains('tidak ditemukan') ||
      text.contains('registrasi terlebih dahulu') ||
      text.contains('belum terdaftar')) {
    return 'Account not found. Please sign up first.';
  }
  if (text.contains('Target class') || text.contains('does not exist')) {
    return 'Server configuration error: Controller not found. Please report to backend administrator.';
  }
  if (text.contains('Silakan masukkan email') ||
      text.contains('masukkan email')) {
    return 'Please enter your email or phone number.';
  }
  if (text.contains('Kredensial') || text.contains('tidak cocok')) {
    return 'Invalid email or password.';
  }
  if (text.contains('Kata sandi salah') || text.contains('password salah')) {
    return 'Incorrect password.';
  }
  if (text.contains('Mata uang berhasil diubah')) {
    return 'Currency changed successfully.';
  }
  if (text.contains('Profil berhasil diperbarui')) {
    return 'Profile updated successfully.';
  }
  if (text.contains('Password berhasil diubah') ||
      text.contains('Kata sandi berhasil diubah')) {
    return 'Password changed successfully.';
  }
  if (text.contains('Kategori berhasil ditambahkan')) {
    return 'Category created successfully.';
  }
  if (text.contains('Kategori berhasil diperbarui')) {
    return 'Category updated successfully.';
  }
  if (text.contains('Kategori berhasil dihapus')) {
    return 'Category deleted successfully.';
  }
  if (text.contains('Akun user telah diaktifkan kembali')) {
    return 'User account has been reactivated.';
  }
  if (text.contains('Akun user telah diblokir')) {
    return 'User account has been blocked.';
  }
  if (text.contains('Tidak ada perubahan status')) {
    return 'No status change.';
  }
  if (text.contains('Admin tidak dapat menonaktifkan akunnya sendiri') ||
      text.contains('Admin tidak dapat memblokir akunnya sendiri')) {
    return 'Admin cannot modify or block their own account.';
  }
  if (text.contains('Status akun admin tidak dapat diubah') ||
      text.contains('Akun admin tidak dapat diblokir')) {
    return 'Admin account status cannot be modified.';
  }
  if (text.contains('Anda tidak memiliki akses')) {
    return 'You do not have access to this page.';
  }
  if (text.contains('Email sudah terdaftar') ||
      text.contains('sudah digunakan')) {
    return 'This email address is already registered.';
  }
  if (text.contains('Nomor telepon sudah terdaftar') ||
      text.contains('telepon sudah')) {
    return 'This phone number is already registered.';
  }

  return text;
}
