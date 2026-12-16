import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'api_config.dart';
import 'auth_service.dart';

/// Model hasil respon dari ApiService
class ApiResponse {
  final bool success;
  final int statusCode;
  final dynamic data;
  final String? message;

  ApiResponse({
    required this.success,
    required this.statusCode,
    this.data,
    this.message,
  });

  @override
  String toString() =>
      'ApiResponse(success: $success, statusCode: $statusCode, message: $message)';
}

/// Service utama untuk komunikasi HTTP dengan Backend Laravel
/// Menggunakan package:http yang 100% kompatibel dan aman untuk Flutter Web (Chrome/Edge)
/// maupun Flutter Mobile (Android/iOS) tanpa dependensi dart:io yang memicu crash Platform._version.
class ApiService {
  ApiService._();

  static final http.Client _client = http.Client();

  static String? _translateMessage(String? raw) {
    if (raw == null) return null;
    final text = raw.trim();

    if (text.contains('tidak mencukupi untuk transaksi ini')) {
      return 'Insufficient wallet balance for this transaction.';
    }
    if (text.contains('Saldo dompet asal tidak mencukupi')) {
      return 'Insufficient source wallet balance.';
    }
    if (text.contains('tidak mencukupi')) {
      return 'Insufficient balance.';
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
      return 'Transfer successful.';
    }
    if (text.contains('belum diaktifkan untuk menerima transfer')) {
      return 'The recipient wallet is not enabled to receive transfers.';
    }
    if (text.contains('User tidak ditemukan')) {
      return 'Recipient user not found.';
    }
    if (text.contains('Transfer ini baru saja diproses')) {
      return 'This transfer was recently processed. Please wait a moment before trying again.';
    }
    if (text.contains('Initial savings tidak boleh melebihi')) {
      return 'Initial savings cannot exceed wallet balance or target amount.';
    }
    if (text.contains('The nominal target format is invalid')) {
      return 'The saving target format is invalid.';
    }
    if (text.contains('Koneksi gagal:')) {
      return text.replaceAll('Koneksi gagal:', 'Connection failed:');
    }
    if (text.contains('Akun belum menyelesaikan verifikasi email') ||
        text.contains('belum menyelesaikan verifikasi')) {
      return 'Account has not completed email verification. Please verify your OTP.';
    }
    if (text.contains('Akun Anda ditangguhkan:')) {
      return text.replaceAll(
        'Akun Anda ditangguhkan:',
        'Your account has been suspended:',
      );
    }
    if (text.contains('Akun Anda ditangguhkan')) {
      return text.replaceAll(
        'Akun Anda ditangguhkan',
        'Your account has been suspended',
      );
    }
    if (text.contains('Akun Anda telah diblokir')) {
      return 'Your account has been suspended by an administrator.';
    }
    if (text.contains('Akun Anda belum diverifikasi oleh admin')) {
      return 'Your account has not been verified by an admin. Please contact administrator.';
    }
    if (text.contains('Akun Anda belum diverifikasi')) {
      return 'Your account has not been verified. Please enter the OTP code sent to your email.';
    }
    if (text.contains('Akun Anda sedang tidak aktif') ||
        text.contains('Akun Anda tidak aktif')) {
      return 'Your account is currently inactive. Please contact administrator.';
    }
    if (text.contains('Registrasi berhasil') &&
        text.contains('Kode verifikasi')) {
      return 'Registration successful. A verification code has been sent to your email.';
    }
    if (text.contains('Registrasi berhasil') && text.contains('Kode OTP')) {
      return 'Registration successful. An OTP code has been sent to your email.';
    }
    if (text.contains('Registrasi berhasil')) {
      return 'Registration successful.';
    }
    if (text.contains('Akun dibuat, tetapi kode verifikasi gagal dikirim')) {
      return 'Account created, but verification code failed to send. Please request a new code.';
    }
    if (text.contains('Akun ini sudah terhubung ke akun Google lain') ||
        text.contains('sudah terhubung ke akun Google lain')) {
      return 'This account is already linked to another Google account.';
    }
    if (text.contains('Akun Google sudah terhubung ke akun lain')) {
      return 'This Google account is already linked to another account.';
    }
    if (text.contains('Google ini tidak terdaftar untuk akun Finance')) {
      return 'This Google account is not registered for a Finance account. Sign in with your registered account method; Google linking is not available.';
    }
    if (text.contains('Google belum tertaut ke akun Finance')) {
      return 'Google is not registered to a Finance account yet. Sign in using your existing account method, or sign up if you do not have an account.';
    }
    if (text.contains('Email Google ini sudah digunakan oleh akun Finance')) {
      return 'This Google email is already used by a Finance account. Sign in with that account method; Google linking is not available.';
    }
    if (text.contains(
      'Email Google ini tidak dapat digunakan untuk membuat akun baru',
    )) {
      return 'This Google email already belongs to an existing account. Please sign in using your existing account method.';
    }
    if (text.contains('Akun dengan alamat email ini sudah terdaftar')) {
      return 'An account with this email address is already registered. Please sign in.';
    }
    if (text.contains('tidak ditemukan') ||
        text.contains('registrasi terlebih dahulu') ||
        text.contains('belum terdaftar')) {
      return 'Account not found. Please sign up first.';
    }
    if (text.contains('Google ID token tidak valid') ||
        text.contains('token tidak valid atau sudah kedaluwarsa')) {
      return 'Google ID token is invalid or has expired.';
    }
    if (text.contains('Layanan autentikasi Google sedang tidak tersedia')) {
      return 'Google authentication service is currently unavailable.';
    }
    if (text.contains('Autentikasi Google gagal diproses')) {
      return 'Google authentication failed to process.';
    }
    if (text.contains('Login Google berhasil')) {
      return 'Google sign-in successful.';
    }
    if (text.contains('Verifikasi OTP berhasil')) {
      return 'OTP verification successful. Your account is active.';
    }
    if (text.contains('Akun sudah terverifikasi sebelumnya')) {
      return 'Account is already verified.';
    }
    if (text.contains('Kode OTP telah kedaluwarsa') ||
        text.contains('Kode OTP kedaluwarsa')) {
      return 'OTP code has expired. Please request a new code.';
    }
    if (text.contains('Kode OTP tidak valid') ||
        text.contains('Kode verifikasi tidak valid') ||
        text.contains('Kode OTP salah') ||
        text.contains('Kode reset tidak valid')) {
      return 'Invalid or expired OTP code.';
    }
    if (text.contains('Terlalu banyak percobaan')) {
      return 'Too many attempts. Please try again later.';
    }
    if (text.contains('terdaftar menggunakan Google') ||
        (text.contains('akun Google') && text.contains('masuk')) ||
        text.contains('login dengan Google') ||
        text.contains('gunakan Google')) {
      return 'This account uses Google Sign-In. Please continue with Google instead.';
    }
    if (text.contains('Gagal mengirim kode OTP email') ||
        text.contains('Gagal mengirim email') ||
        text.contains('Kode reset password gagal dikirim')) {
      return 'Failed to send email OTP code. Please try again later.';
    }
    if (text.contains('Gagal mengirim kode OTP WhatsApp')) {
      return 'Failed to send WhatsApp OTP code. Please try again later.';
    }
    if (text.contains('Pengiriman OTP WhatsApp sedang tidak tersedia')) {
      return 'WhatsApp OTP service is currently unavailable. Please try again later.';
    }
    if (text.contains('Kode verifikasi baru telah dikirim')) {
      return 'A new verification code has been sent.';
    }
    if (text.contains('Tunggu beberapa saat sebelum meminta kode baru')) {
      return 'Please wait a moment before requesting a new code.';
    }
    if (text.contains('Batas maksimal permintaan kode tercapai')) {
      return 'Maximum request limit reached. Try again in 15 minutes.';
    }
    if (text.contains('Domain email tidak valid')) {
      return 'Email domain is invalid or not found on the internet.';
    }
    if (text.contains('Kami telah mengirimkan link reset password') ||
        text.contains('link reset password')) {
      return 'We have sent a password reset link to your email.';
    }
    if (text.contains('Reset password gagal diproses')) {
      return 'Password reset failed to process.';
    }
    if (text.contains('Kode pemulihan salah atau telah kedaluwarsa')) {
      return 'Recovery code is invalid or has expired.';
    }
    if (text.contains('Password berhasil direset')) {
      return 'Password reset successfully. Please sign in with your new password.';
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
    if (text.contains('Akun user telah diverifikasi dan dapat login')) {
      return 'User account has been verified and can now log in.';
    }
    if (text.contains('User sudah diverifikasi sebelumnya')) {
      return 'User has already been verified.';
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
    if (text.contains('Login berhasil')) {
      return 'Login successful.';
    }
    if (text.contains('Logout berhasil')) {
      return 'Logout successful.';
    }
    if (text.contains('The nama has already been taken')) {
      return 'The name has already been taken.';
    }
    if (text.contains(
      'Kode verifikasi telah dikirim. Kontak lama tetap aktif',
    )) {
      return 'Verification code sent. Your existing contact stays active until verified.';
    }
    if (text.contains(
      'Kode verifikasi gagal dikirim. Kontak akun belum diubah',
    )) {
      return 'Failed to send verification code. Account contact has not been changed.';
    }
    if (text.contains('Kode verifikasi gagal dikirim')) {
      return 'Failed to send verification code. Please try again later.';
    }
    if (text.contains('Kode verifikasi telah dikirim')) {
      return 'Verification code sent.';
    }
    if (text.contains('Kontak ini sudah terverifikasi')) {
      return 'This contact is already verified.';
    }
    if (text.contains(
      'Email berhasil diverifikasi dan login Google diperbarui ke akun Google baru',
    )) {
      return 'Email verified successfully and Google Sign-In has been updated to your new Google account.';
    }
    if (text.contains(
      'Login Google baru harus diverifikasi untuk mengganti email akun ini',
    )) {
      return 'The new Google account must be verified to change this account email.';
    }
    if (text.contains(
      'Email pada akun Google harus sama dengan email baru yang diverifikasi',
    )) {
      return 'The selected Google account email must match the new email being verified.';
    }
    if (text.contains('Identitas akun Google tidak valid')) {
      return 'Invalid Google account identity.';
    }
    if (text.contains(
      'Akun Google ini sudah digunakan oleh akun Finance lain',
    )) {
      return 'This Google account is already used by another Finance account.';
    }
    if (text.contains('Email berhasil diverifikasi') &&
        text.contains('Login Google lama dinonaktifkan')) {
      return 'Email verified successfully. Old Google Sign-In has been disabled; use Forgot Password to set a password with your new email.';
    }
    if (text.contains('Kontak berhasil diverifikasi')) {
      return 'Contact verified successfully.';
    }
    if (text.contains(
      'Ubah dan verifikasi satu metode kontak terlebih dahulu',
    )) {
      return 'Please change and verify one contact method before changing another.';
    }
    if (text.contains('Metode kontak yang terhubung tidak dapat dihapus')) {
      return 'Linked contact method cannot be removed. Verify a replacement contact first.';
    }
    if (text.contains('Kontak ini sudah digunakan oleh akun lain')) {
      return 'This contact is already in use by another account.';
    }
    if (text.contains(
      'Identitas atau email Google ini sudah digunakan oleh akun lain',
    )) {
      return 'This Google account or email is already linked to another account.';
    }
    if (text.contains('Tidak ada kode verifikasi yang menunggu')) {
      return 'No pending verification code found. Please request a new code.';
    }
    if (text.contains('Tidak ada verifikasi kontak yang menunggu')) {
      return 'No pending contact verification found for this method.';
    }
    if (text.contains('Kode verifikasi telah kedaluwarsa')) {
      return 'Verification code has expired. Please request a new code.';
    }
    if (text.contains('Batas percobaan habis')) {
      return 'Maximum attempts reached. Please request a new code.';
    }
    if (text.contains('Kode verifikasi salah')) {
      return 'Invalid verification code.';
    }
    if (text.contains('Terlalu banyak permintaan kode verifikasi')) {
      return 'Too many verification code requests. Please try again later.';
    }
    if (text.contains('Akun Google berhasil ditautkan')) {
      return 'Google account linked successfully.';
    }
    if (text.contains('Akun Google berhasil diganti')) {
      return 'Google account updated successfully.';
    }
    if (text.contains('Akun Google sudah tertaut')) {
      return 'Google account is already linked.';
    }
    if (text.contains('Penautan Google gagal diproses')) {
      return 'Failed to process Google account linking.';
    }
    if (text.contains('Masukkan alamat email yang valid')) {
      return 'Please enter a valid email address.';
    }
    if (text.contains('Masukkan nomor telepon yang valid')) {
      return 'Please enter a valid phone number.';
    }
    if (text.contains('Kata sandi salah') || text.contains('password salah')) {
      return 'Incorrect password.';
    }
    if (text.contains('Email sudah terdaftar') ||
        text.contains('sudah digunakan')) {
      return 'This email address is already registered.';
    }
    if (text.contains('Nomor telepon sudah terdaftar') ||
        text.contains('telepon sudah')) {
      return 'This phone number is already registered.';
    }
    if (text == 'Unauthenticated.') {
      return 'Session expired. Please log in again.';
    }

    return text;
  }

  static String? _extractMessage(dynamic decodedData) {
    if (decodedData is! Map) return null;
    String? raw;
    if (decodedData['message'] != null) {
      raw = decodedData['message'].toString();
    } else if (decodedData['errors'] is Map) {
      final errors = decodedData['errors'] as Map;
      if (errors.isNotEmpty) {
        final firstKey = errors.keys.first;
        final firstVal = errors[firstKey];
        if (firstVal is List && firstVal.isNotEmpty) {
          raw = firstVal.first.toString();
        } else {
          raw = firstVal.toString();
        }
      }
    }
    return _translateMessage(raw);
  }

  /// Helper untuk membaca token dan membuat header terotentikasi
  static Future<Map<String, String>> _prepareHeaders({
    bool requiresAuth = true,
  }) async {
    final headers = Map<String, String>.from(ApiConfig.defaultHeaders);
    if (requiresAuth) {
      final token = await AuthService.getToken();
      if (token != null && token.isNotEmpty) {
        headers['Authorization'] = 'Bearer $token';
      }
    }
    return headers;
  }

  /// Memvalidasi URL sebelum request HTTP dikirim ke jaringan.
  /// Menolak URL kosong, URL tanpa host, URL tanpa skema HTTP/HTTPS,
  /// serta URL yang hanya mengarah ke base URL atau `/api` tanpa endpoint spesifik.
  static ApiResponse? validateUrl(String url) {
    final trimmed = url.trim();
    if (trimmed.isEmpty) {
      return ApiResponse(
        success: false,
        statusCode: 400,
        message: 'Invalid URL: URL cannot be empty.',
      );
    }

    final Uri? uri = Uri.tryParse(trimmed);
    if (uri == null) {
      return ApiResponse(
        success: false,
        statusCode: 400,
        message: 'Invalid URL: Malformed URL.',
      );
    }

    final scheme = uri.scheme.toLowerCase();
    if (!uri.hasScheme || (scheme != 'http' && scheme != 'https')) {
      return ApiResponse(
        success: false,
        statusCode: 400,
        message: 'Invalid URL: URL must use HTTP or HTTPS scheme.',
      );
    }

    if (!uri.hasAuthority || uri.host.trim().isEmpty) {
      return ApiResponse(
        success: false,
        statusCode: 400,
        message: 'Invalid URL: URL must contain a valid host.',
      );
    }

    final path = uri.path.trim();
    final normalizedPath = (path.endsWith('/') && path.length > 1)
        ? path.substring(0, path.length - 1)
        : path;
    final lowerPath = normalizedPath.toLowerCase();

    if (lowerPath.isEmpty || lowerPath == '/' || lowerPath == '/api') {
      return ApiResponse(
        success: false,
        statusCode: 400,
        message: 'Invalid URL: Endpoint path is required (cannot call base /api directly).',
      );
    }

    return null;
  }

  /// Request GET generik
  static Future<ApiResponse> get(String url, {bool requiresAuth = true}) async {
    final validationError = validateUrl(url);
    if (validationError != null) return validationError;

    try {
      final uri = Uri.parse(url.trim());
      final headers = await _prepareHeaders(requiresAuth: requiresAuth);

      final response = await _client
          .get(uri, headers: headers)
          .timeout(const Duration(seconds: 20));
      final responseBody = utf8.decode(response.bodyBytes);

      dynamic decodedData;
      try {
        decodedData = jsonDecode(responseBody);
      } catch (_) {
        decodedData = responseBody;
      }

      final isSuccess = response.statusCode >= 200 && response.statusCode < 300;
      final message = _extractMessage(decodedData);

      return ApiResponse(
        success: isSuccess,
        statusCode: response.statusCode,
        data: decodedData,
        message: message,
      );
    } catch (e) {
      return ApiResponse(
        success: false,
        statusCode: 500,
        message: 'Connection failed: $e',
      );
    }
  }

  /// Request POST generik
  static Future<ApiResponse> post(
    String url, {
    Map<String, dynamic>? body,
    bool requiresAuth = true,
  }) async {
    final validationError = validateUrl(url);
    if (validationError != null) return validationError;

    try {
      final uri = Uri.parse(url.trim());
      final headers = await _prepareHeaders(requiresAuth: requiresAuth);
      final String? jsonBody = body != null ? jsonEncode(body) : null;

      final response = await _client
          .post(uri, headers: headers, body: jsonBody)
          .timeout(const Duration(seconds: 20));

      final responseBody = utf8.decode(response.bodyBytes);

      dynamic decodedData;
      try {
        decodedData = jsonDecode(responseBody);
      } catch (_) {
        decodedData = responseBody;
      }

      final isSuccess = response.statusCode >= 200 && response.statusCode < 300;
      final message = _extractMessage(decodedData);

      return ApiResponse(
        success: isSuccess,
        statusCode: response.statusCode,
        data: decodedData,
        message: message,
      );
    } catch (e) {
      return ApiResponse(
        success: false,
        statusCode: 500,
        message: 'Connection failed: $e',
      );
    }
  }

  /// Request PUT generik
  static Future<ApiResponse> put(
    String url, {
    Map<String, dynamic>? body,
    bool requiresAuth = true,
  }) async {
    final validationError = validateUrl(url);
    if (validationError != null) return validationError;

    try {
      final uri = Uri.parse(url.trim());
      final headers = await _prepareHeaders(requiresAuth: requiresAuth);
      final String? jsonBody = body != null ? jsonEncode(body) : null;

      final response = await _client
          .put(uri, headers: headers, body: jsonBody)
          .timeout(const Duration(seconds: 20));

      final responseBody = utf8.decode(response.bodyBytes);

      dynamic decodedData;
      try {
        decodedData = jsonDecode(responseBody);
      } catch (_) {
        decodedData = responseBody;
      }

      final isSuccess = response.statusCode >= 200 && response.statusCode < 300;
      final message = _extractMessage(decodedData);

      return ApiResponse(
        success: isSuccess,
        statusCode: response.statusCode,
        data: decodedData,
        message: message,
      );
    } catch (e) {
      return ApiResponse(
        success: false,
        statusCode: 500,
        message: 'Connection failed: $e',
      );
    }
  }

  /// Request PATCH generik
  static Future<ApiResponse> patch(
    String url, {
    Map<String, dynamic>? body,
    bool requiresAuth = true,
  }) async {
    final validationError = validateUrl(url);
    if (validationError != null) return validationError;

    try {
      final uri = Uri.parse(url.trim());
      final headers = await _prepareHeaders(requiresAuth: requiresAuth);
      final String? jsonBody = body != null ? jsonEncode(body) : null;

      final response = await _client
          .patch(uri, headers: headers, body: jsonBody)
          .timeout(const Duration(seconds: 20));

      final responseBody = utf8.decode(response.bodyBytes);

      dynamic decodedData;
      try {
        decodedData = jsonDecode(responseBody);
      } catch (_) {
        decodedData = responseBody;
      }

      final isSuccess = response.statusCode >= 200 && response.statusCode < 300;
      final message = _extractMessage(decodedData);

      return ApiResponse(
        success: isSuccess,
        statusCode: response.statusCode,
        data: decodedData,
        message: message,
      );
    } catch (e) {
      return ApiResponse(
        success: false,
        statusCode: 500,
        message: 'Connection failed: $e',
      );
    }
  }

  /// Request DELETE generik
  static Future<ApiResponse> delete(
    String url, {
    bool requiresAuth = true,
  }) async {
    final validationError = validateUrl(url);
    if (validationError != null) return validationError;

    try {
      final uri = Uri.parse(url.trim());
      final headers = await _prepareHeaders(requiresAuth: requiresAuth);

      final response = await _client
          .delete(uri, headers: headers)
          .timeout(const Duration(seconds: 20));
      final responseBody = utf8.decode(response.bodyBytes);

      dynamic decodedData;
      try {
        decodedData = jsonDecode(responseBody);
      } catch (_) {
        decodedData = responseBody;
      }

      final isSuccess = response.statusCode >= 200 && response.statusCode < 300;
      final message = _extractMessage(decodedData);

      return ApiResponse(
        success: isSuccess,
        statusCode: response.statusCode,
        data: decodedData,
        message: message,
      );
    } catch (e) {
      return ApiResponse(
        success: false,
        statusCode: 500,
        message: 'Connection failed: $e',
      );
    }
  }
}
