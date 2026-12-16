import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../data/admin_dummy_data.dart';
import '../data/dummy_data.dart';
import '../utils/currency.dart';
import 'api_config.dart';
import 'api_service.dart';
import 'notification_service.dart';
import 'profile_service.dart';

/// Result of picking a Google account to obtain an `id_token` for email change verification.
class GoogleContactTokenResult {
  final bool success;
  final bool canceled;
  final String? idToken;
  final String? email;
  final String? message;

  const GoogleContactTokenResult({
    required this.success,
    this.canceled = false,
    this.idToken,
    this.email,
    this.message,
  });
}

/// Service untuk autentikasi. Terintegrasi dengan Backend Laravel API Sanctum & Google Auth.
class AuthService {
  static const _storage = FlutterSecureStorage();
  static const _tokenKey = 'auth_token';
  static const _userKey = 'user_email';
  static const _userNameKey = 'user_name';
  static const _phoneKey = 'user_phone';
  static const _roleKey = 'user_role';
  static const _avatarKey = 'user_avatar_url';
  static const _loginMethodKey = 'login_method';

  /// Pesan error terakhir dari server saat percobaan login gagal
  static String? lastLoginError;

  /// Pesan warning terakhir dari server saat autentikasi Google berhasil/pending OTP
  static String? lastGoogleWarning;

  /// Pesan error terakhir dari server saat percobaan registrasi gagal
  static String? lastRegisterError;

  /// Pesan error terakhir dari server saat request OTP forgot password
  static String? lastForgotPasswordError;

  /// Bernilai true jika backend merespons 409 dengan login_method: "google"
  static bool lastForgotPasswordRequiresGoogle = false;

  /// Pesan error terakhir dari server saat request reset password
  static String? lastResetPasswordError;

  /// Bernilai true jika POST /api/reset-password merespons 409 dengan login_method: "google"
  static bool lastResetPasswordRequiresGoogle = false;

  /// Pesan error terakhir dari server saat request OTP pemulihan via phone
  static String? lastForgotPasswordPhoneError;

  /// Pesan error terakhir dari server saat reset password via phone
  static String? lastResetPasswordPhoneError;

  /// URL Base API Backend
  static const String baseUrl = ApiConfig.baseUrl;

  /// Dummy token untuk fallback testing offline
  static const _dummyToken = 'dummy_token_12345678';

  static GoogleSignInAccount? lastGoogleAccount;
  static bool lastGoogleRequiresOtp = false;
  static bool lastGoogleAccountNotFound = false;
  static bool lastGoogleOtpDeliveryFailed = false;
  static int? lastGoogleUserId;
  static String? lastGoogleEmail;

  static final GoogleSignIn _googleSignIn = GoogleSignIn(
    serverClientId: ApiConfig.googleServerClientId,
    scopes: <String>['email', 'profile'],
  );

  /// Diagnostik sementara untuk validasi struktur & klaim ID Token secara aman
  /// TANPA mencetak nilai token, client secret, atau kredensial sensitif.
  static Map<String, dynamic> verifyIdTokenClaims(String? idToken) {
    if (idToken == null || idToken.isEmpty) {
      return {
        'available': false,
        'format_valid': false,
        'aud_valid': false,
        'iss_valid': false,
        'exp_valid': false,
        'email_verified': false,
      };
    }

    try {
      final parts = idToken.split('.');
      if (parts.length != 3) {
        return {
          'available': true,
          'format_valid': false,
          'aud_valid': false,
          'iss_valid': false,
          'exp_valid': false,
          'email_verified': false,
        };
      }

      final normalized = base64Url.normalize(parts[1]);
      final payloadString = utf8.decode(base64Url.decode(normalized));
      final dynamic decodedJson = jsonDecode(payloadString);
      if (decodedJson is! Map) {
        return {
          'available': true,
          'format_valid': false,
          'aud_valid': false,
          'iss_valid': false,
          'exp_valid': false,
          'email_verified': false,
        };
      }

      final aud = decodedJson['aud']?.toString();
      final iss = decodedJson['iss']?.toString();
      final exp = decodedJson['exp'];
      final emailVerified = decodedJson['email_verified'];

      const expectedAud = ApiConfig.googleServerClientId;
      final bool isAudValid = aud == expectedAud;
      final bool isIssValid =
          iss == 'accounts.google.com' || iss == 'https://accounts.google.com';
      final bool isExpValid =
          exp is int &&
          DateTime.fromMillisecondsSinceEpoch(exp * 1000)
              .isAfter(DateTime.now());
      final bool isEmailVerified =
          emailVerified == true ||
          emailVerified?.toString().toLowerCase() == 'true';

      return {
        'available': true,
        'format_valid': true,
        'aud_valid': isAudValid,
        'iss_valid': isIssValid,
        'exp_valid': isExpValid,
        'email_verified': isEmailVerified,
      };
    } catch (_) {
      return {
        'available': true,
        'format_valid': false,
        'aud_valid': false,
        'iss_valid': false,
        'exp_valid': false,
        'email_verified': false,
      };
    }
  }

  /// Alur Google Sign-In: mengambil profil Google dan verifikasi ke Laravel Backend (/api/auth/google)
  /// [mode]: 'login' (untuk halaman Sign In) atau 'register' (untuk halaman Sign Up)
  static Future<String?> signInWithGoogle({String mode = 'login'}) async {
    try {
      lastGoogleRequiresOtp = false;
      lastGoogleAccountNotFound = false;
      lastGoogleOtpDeliveryFailed = false;
      lastGoogleUserId = null;
      lastGoogleEmail = null;
      lastGoogleAccount = null;
      lastLoginError = null;

      lastGoogleWarning = null;
      // Always sign out first so the Google Account Picker is forced to appear
      try {
        await _googleSignIn.signOut();
      } catch (_) {}

      final GoogleSignInAccount? account = await _googleSignIn.signIn();
      if (account == null) {
        return null; // Pengguna membatalkan dialog
      }
      lastGoogleAccount = account;

      final GoogleSignInAuthentication auth = await account.authentication;
      final email = account.email;
      final idToken = auth.idToken;

      // Diagnostik aman klaim ID Token (hanya boolean/status, tanpa mencetak token/secret)
      final tokenDiag = verifyIdTokenClaims(idToken);
      debugPrint(
        '[GoogleAuth Diagnostic] ID Token Available: ${tokenDiag['available']}',
      );
      if (tokenDiag['available'] == true) {
        debugPrint(
          '[GoogleAuth Diagnostic] Audience Valid: ${tokenDiag['aud_valid']}',
        );
        debugPrint(
          '[GoogleAuth Diagnostic] Issuer Valid: ${tokenDiag['iss_valid']}',
        );
        debugPrint(
          '[GoogleAuth Diagnostic] Expiry Valid: ${tokenDiag['exp_valid']}',
        );
        debugPrint(
          '[GoogleAuth Diagnostic] Email Verified: ${tokenDiag['email_verified']}',
        );
      }

      // 1. Validasi ID Token sebelum dikirim ke Backend
      if (idToken == null || idToken.trim().isEmpty) {
        lastLoginError = 'Failed to obtain Google ID Token from device. Please ensure Google Play Services is active and try again.';
        return null;
      }

      // 2. Kirim data profil & Google ID ke endpoint API Laravel Backend (/api/auth/google)
      //    untuk ditukar dengan Sanctum Bearer Token resmi
      try {
        final payload = {'id_token': idToken, 'mode': mode};

        final res = await ApiService.post(
          ApiConfig.googleAuthEndpoint,
          body: payload,
          requiresAuth: false,
        );

        final dataMap = res.data is Map ? (res.data as Map) : null;
        final userObj = dataMap?['user'];
        final rawUserId =
            dataMap?['user_id'] ??
            dataMap?['id_user'] ??
            (userObj is Map ? (userObj['id_user'] ?? userObj['id']) : null);

        // Deteksi apakah akun butuh verifikasi OTP:
        // - Respon 201 (registrasi baru berhasil dibuat dan OTP dikirim)
        // - Respon 409 dengan user_id (verifikasi email belum selesai)
        // - Respon 503 dengan user_id (akun pending dibuat, tapi kirim OTP gagal -> user bisa Resend)
        // - Flag eksplisit requires_otp: true
        final bool isUnverified =
            (res.statusCode == 409) &&
            (rawUserId != null ||
                res.message?.toLowerCase().contains('verifikasi') == true ||
                res.message?.toLowerCase().contains('verification') == true ||
                res.message?.toLowerCase().contains('otp') == true);

        final bool isRegister201 = res.statusCode == 201 && rawUserId != null;
        final bool isOtpDelivery503 =
            res.statusCode == 503 && rawUserId != null;

        final reqOtpRaw = dataMap?['requires_otp'];
        final bool requiresOtp =
            reqOtpRaw == true ||
            reqOtpRaw == 1 ||
            reqOtpRaw?.toString().trim().toLowerCase() == 'true' ||
            reqOtpRaw?.toString().trim() == '1' ||
            isRegister201 ||
            isOtpDelivery503 ||
            (isUnverified && rawUserId != null);

        final rawWarning = dataMap?['warning']?.toString().trim();
        lastGoogleWarning = (rawWarning != null && rawWarning.isNotEmpty)
            ? rawWarning
            : null;

        if (requiresOtp && rawUserId != null) {
          lastGoogleRequiresOtp = true;
          lastGoogleOtpDeliveryFailed = isOtpDelivery503;
          lastGoogleUserId = (rawUserId is num)
              ? rawUserId.toInt()
              : int.tryParse(rawUserId.toString().trim());

          final backendEmail =
              dataMap?['email']?.toString() ??
              (userObj is Map ? userObj['email']?.toString() : null);
          lastGoogleEmail = (backendEmail != null && backendEmail.isNotEmpty)
              ? backendEmail
              : email;

          lastLoginError = isOtpDelivery503
              ? (res.message ??
                    'Account created, but verification code failed to send. Please request a new code.')
              : null;
          return null;
        }

        if (res.success && dataMap != null) {
          final sanctumToken = dataMap['token']?.toString();
          final user = dataMap['user'];

          if (sanctumToken != null && sanctumToken.isNotEmpty) {
            DummyData.reset();
            AdminDummyData.reset();
            await _storage.write(key: _tokenKey, value: sanctumToken);
            await _storage.write(
              key: _userKey,
              value: (user is Map ? user['email']?.toString() : null) ?? email,
            );

            final userName =
                (user is Map
                    ? (user['nama'] ?? user['name'])?.toString()
                    : null) ??
                account.displayName;
            if (userName != null) {
              await _storage.write(key: _userNameKey, value: userName);
            }

            final role =
                (user is Map ? user['role']?.toString() : null) ?? 'user';
            await _storage.write(key: _roleKey, value: role);
            await _storage.write(key: _loginMethodKey, value: 'google');

            if (user is Map && user['mata_uang'] != null) {
              final curr = user['mata_uang'].toString().toUpperCase();
              if (supportedCurrencies.contains(curr)) {
                preferredCurrency.value = curr;
              }
            }

            final avatar = (user is Map)
                ? (user['avatar_url'] ?? user['avatar_path'] ?? user['avatar'])
                      ?.toString()
                : account.photoUrl;
            if (avatar != null && avatar.isNotEmpty) {
              final resolved = ProfileService.resolveAvatarUrl(avatar);
              if (resolved != null && resolved.isNotEmpty) {
                await saveAvatarUrl(resolved);
              }
            }

            lastGoogleAccount = null;
            return sanctumToken;
          }
        }

        // Penanganan error jika tidak ada token dan bukan flow OTP
        final raw = res.message ?? '';
        final rawLower = raw.toLowerCase();
        final bool isNotFound =
            res.statusCode == 404 ||
            rawLower.contains('tidak ditemukan') ||
            rawLower.contains('registrasi terlebih dahulu') ||
            rawLower.contains('belum terdaftar') ||
            rawLower.contains('belum tertaut') ||
            rawLower.contains('not linked') ||
            rawLower.contains('not found');
        if (isNotFound) {
          lastGoogleAccountNotFound = true;
          lastLoginError = raw.trim().isNotEmpty ? raw : 'Google is not registered to a Finance account yet. Sign in using your existing account method, or sign up if you do not have an account.';
        } else if (res.statusCode == 429) {
          lastLoginError = raw.trim().isNotEmpty ? raw : 'Too many sign-in attempts. Please wait a moment before trying again.';
        } else {
          lastLoginError = raw.trim().isNotEmpty
              ? raw
              : 'Google authentication failed on server.';
        }
        return null;
      } catch (e) {
        // Backend endpoint tidak dapat dihubungi
        lastLoginError = 'Connection failed: ${e.toString()}';
        return null;
      }
    } catch (e) {
      return null;
    }
  }

  /// Login langsung menggunakan akun Google (mode = 'login')
  static Future<bool> loginWithGoogle() async {
    final token = await signInWithGoogle(mode: 'login');
    return token != null;
  }

  /// Registrasi akun baru langsung menggunakan akun Google (mode = 'register')
  static Future<bool> registerWithGoogle() async {
    final token = await signInWithGoogle(mode: 'register');
    return token != null;
  }

  /// Pilih akun Google baru melalui Google Account Picker untuk mengambil `id_token`
  /// verifikasi ganti email (`google_id_token`) tanpa memanggil `/api/auth/google`.
  static Future<GoogleContactTokenResult> pickGoogleIdTokenForEmailChange({
    String? expectedEmail,
  }) async {
    try {
      try {
        await _googleSignIn.signOut();
      } catch (_) {}

      final GoogleSignInAccount? account = await _googleSignIn.signIn();
      if (account == null) {
        return const GoogleContactTokenResult(success: false, canceled: true);
      }

      final selectedEmail = account.email.trim();
      final cleanExpected = expectedEmail?.trim() ?? '';
      if (cleanExpected.isNotEmpty &&
          selectedEmail.toLowerCase() != cleanExpected.toLowerCase()) {
        return GoogleContactTokenResult(
          success: false,
          email: selectedEmail,
          message:
              'Selected Google account ($selectedEmail) does not match the new email ($cleanExpected). Please choose the Google account for $cleanExpected.',
        );
      }

      final GoogleSignInAuthentication auth = await account.authentication;
      final idToken = auth.idToken;
      if (idToken == null || idToken.trim().isEmpty) {
        return GoogleContactTokenResult(
          success: false,
          email: selectedEmail,
          message: 'Failed to obtain Google ID Token from device. Please ensure Google Play Services is active and try again.',
        );
      }

      return GoogleContactTokenResult(
        success: true,
        idToken: idToken,
        email: selectedEmail,
      );
    } catch (e) {
      return GoogleContactTokenResult(
        success: false,
        message: 'Google Sign-In error: ${e.toString()}',
      );
    }
  }

  /// Login dengan email atau nomor telepon dan password.
  /// Memanggil RESTful API backend /api/login Laravel Sanctum.
  static Future<bool> login(
    String identifier,
    String password, {
    bool isPhone = false,
  }) async {
    if (identifier.isEmpty || password.isEmpty) return false;
    if (password.length < 6) return false;

    lastLoginError = null;
    final cleanId = identifier.trim().toLowerCase();

    try {
      final body = <String, dynamic>{'password': password};
      if (isPhone) {
        body['phone'] = identifier.trim();
      } else {
        body['email'] = identifier.trim();
      }

      final res = await ApiService.post(
        ApiConfig.loginEndpoint,
        body: body,
        requiresAuth: false,
      );

      if (res.success && res.data is Map) {
        final dataMap = res.data as Map;
        final token = dataMap['token']?.toString();
        final user = dataMap['user'];

        if (token != null && token.isNotEmpty) {
          DummyData.reset();
          AdminDummyData.reset();
          await _storage.write(key: _tokenKey, value: token);
          final userEmail =
              ProfileService.cleanString(user is Map ? user['email'] : null) ??
              (isPhone ? null : identifier.trim());
          if (userEmail != null && userEmail.isNotEmpty) {
            await _storage.write(key: _userKey, value: userEmail);
          } else {
            await _storage.delete(key: _userKey);
          }

          final userName = ProfileService.cleanString(
            user is Map ? (user['nama'] ?? user['name']) : null,
          );
          if (userName != null) {
            await _storage.write(key: _userNameKey, value: userName);
          }

          final userPhone =
              ProfileService.cleanString(
                user is Map ? (user['nomor_telepon'] ?? user['phone']) : null,
              ) ??
              (isPhone ? identifier.trim() : null);
          if (userPhone != null && userPhone.isNotEmpty) {
            await _storage.write(key: _phoneKey, value: userPhone);
          } else {
            await _storage.delete(key: _phoneKey);
          }

          final role =
              (user is Map ? user['role']?.toString() : null) ??
              ((cleanId == 'admin@finance.test' ||
                      cleanId == 'admin@finance.app')
                  ? 'admin'
                  : 'user');
          await _storage.write(key: _roleKey, value: role);
          final isGoogle = _hasGoogleId(user);
          await _storage.write(
            key: _loginMethodKey,
            value: isGoogle ? 'google' : (isPhone ? 'phone' : 'email'),
          );

          if (user is Map && user['mata_uang'] != null) {
            final curr = user['mata_uang'].toString().toUpperCase();
            if (supportedCurrencies.contains(curr)) {
              preferredCurrency.value = curr;
            }
          }

          final avatar = (user is Map)
              ? (user['avatar_url'] ?? user['avatar_path'] ?? user['avatar'])
                    ?.toString()
              : null;
          if (avatar != null && avatar.isNotEmpty) {
            final resolved = ProfileService.resolveAvatarUrl(avatar);
            if (resolved != null && resolved.isNotEmpty) {
              await saveAvatarUrl(resolved);
            }
          }

          return true;
        }
      }

      final isNetworkFailure =
          res.message != null && res.message!.startsWith('Connection failed:');
      if (!isNetworkFailure) {
        final raw = res.message ?? '';
        if (raw.toLowerCase().contains('tidak ditemukan') ||
            raw.toLowerCase().contains('registrasi terlebih dahulu') ||
            raw.toLowerCase().contains('belum terdaftar') ||
            raw.toLowerCase().contains('not found')) {
          lastLoginError = 'Account not found. Please sign up first.';
        } else {
          lastLoginError = res.message ?? 'Invalid email or password.';
        }
        return false;
      }
    } catch (e) {
      // Backend tidak dapat dihubungi
      lastLoginError = 'Connection failed: ${e.toString()}';
      return false;
    }

    return false;
  }

  /// Ambil data profil user dari Laravel Sanctum API (/api/user)
  static Future<Map<String, dynamic>?> fetchCurrentUser() async {
    final res = await ApiService.get(ApiConfig.userEndpoint);
    if (res.success && res.data is Map) {
      return Map<String, dynamic>.from(res.data as Map);
    }
    return null;
  }

  /// Kirim kode OTP ke nomor telepon (WhatsApp) atau email.
  /// Meniru OtpService / FonnteService di Laravel.
  static Future<bool> sendOtp(String phone) async {
    if (phone.trim().isEmpty) return false;
    await Future.delayed(const Duration(milliseconds: 500));
    return true;
  }

  /// Verifikasi 6-digit kode OTP.
  /// Meniru OtpVerificationController@verify di Laravel.
  static Future<bool> verifyOtp(String phone, String code) async {
    if (code.length != 6) return false;
    await Future.delayed(const Duration(milliseconds: 500));

    await _storage.write(key: _tokenKey, value: _dummyToken);
    await _storage.write(key: _phoneKey, value: phone);
    await _storage.write(key: _roleKey, value: 'user');
    await _storage.write(key: _loginMethodKey, value: 'phone');
    return true;
  }

  /// Kirim ulang kode OTP.
  static Future<bool> resendOtp(String phone) async {
    await Future.delayed(const Duration(milliseconds: 400));
    return true;
  }

  static bool _isGoogleLoginRequired(ApiResponse res) {
    if (res.statusCode != 409) return false;
    final dataMap = res.data is Map ? res.data as Map : null;
    final loginMethod = dataMap?['login_method']
        ?.toString()
        .trim()
        .toLowerCase();
    return loginMethod == 'google' ||
        (res.message?.toLowerCase().contains('google') ?? false);
  }

  /// Request kode OTP 6 digit untuk reset password email melalui Backend API (/api/forgot-password).
  static Future<bool> forgotPassword(String email) async {
    lastForgotPasswordError = null;
    lastForgotPasswordRequiresGoogle = false;
    final cleanEmail = email.trim().toLowerCase();
    if (cleanEmail.isEmpty || !cleanEmail.contains('@')) {
      lastForgotPasswordError = 'A valid email address is required.';
      return false;
    }

    try {
      final res = await ApiService.post(
        ApiConfig.forgotPasswordEndpoint,
        body: {'email': cleanEmail},
        requiresAuth: false,
      );

      if (res.success) {
        return true;
      }

      if (_isGoogleLoginRequired(res)) {
        lastForgotPasswordRequiresGoogle = true;
        lastForgotPasswordError = res.message ?? 'This account uses Google Sign-In. Please continue with Google instead.';
        return false;
      }

      if (res.statusCode == 422) {
        lastForgotPasswordError =
            res.message ?? 'Please enter a valid email address.';
      } else if (res.statusCode == 429) {
        lastForgotPasswordError =
            res.message ??
            'Too many OTP requests. Please wait a moment before trying again.';
      } else if (res.statusCode == 503) {
        lastForgotPasswordError =
            res.message ??
            'Failed to send email OTP code. Please try again later.';
      } else {
        lastForgotPasswordError =
            res.message ??
            'Failed to request password reset OTP. Please try again.';
      }
      return false;
    } catch (e) {
      lastForgotPasswordError = 'Connection failed: ${e.toString()}';
      return false;
    }
  }

  /// Reset password dengan kode OTP 6 digit dari email melalui Backend API (/api/reset-password).
  static Future<bool> resetPassword({
    required String email,
    required String code,
    required String newPassword,
    required String confirmPassword,
  }) async {
    lastResetPasswordError = null;
    lastResetPasswordRequiresGoogle = false;
    final cleanEmail = email.trim().toLowerCase();
    final cleanCode = code.trim();

    if (cleanEmail.isEmpty || !cleanEmail.contains('@')) {
      lastResetPasswordError = 'A valid email address is required.';
      return false;
    }
    if (!RegExp(r'^\d{6}$').hasMatch(cleanCode)) {
      lastResetPasswordError = 'Please enter a valid 6-digit OTP code.';
      return false;
    }
    if (newPassword.length < 8) {
      lastResetPasswordError = 'Password must be at least 8 characters.';
      return false;
    }
    if (newPassword != confirmPassword) {
      lastResetPasswordError = 'Passwords do not match.';
      return false;
    }

    try {
      final res = await ApiService.post(
        ApiConfig.resetPasswordEndpoint,
        body: {
          'email': cleanEmail,
          'code': cleanCode,
          'password': newPassword,
          'password_confirmation': confirmPassword,
        },
        requiresAuth: false,
      );

      if (res.success) {
        return true;
      }

      if (_isGoogleLoginRequired(res)) {
        lastResetPasswordRequiresGoogle = true;
        lastResetPasswordError = res.message ?? 'This account uses Google Sign-In. Please continue with Google instead.';
        return false;
      }

      if (res.statusCode == 422) {
        lastResetPasswordError =
            res.message ??
            'Invalid or expired OTP code, or password validation failed.';
      } else if (res.statusCode == 429) {
        lastResetPasswordError =
            res.message ??
            'Too many attempts. Please wait a moment before trying again.';
      } else if (res.statusCode == 503) {
        lastResetPasswordError = res.message ?? 'Password reset service is temporarily unavailable. Please try again later.';
      } else {
        lastResetPasswordError = res.message ?? 'Failed to reset password. Please check your OTP code and try again.';
      }
      return false;
    } catch (e) {
      lastResetPasswordError = 'Connection failed: ${e.toString()}';
      return false;
    }
  }

  /// Request kode OTP pemulihan password ke nomor WhatsApp melalui Backend API (/api/forgot-password/phone).
  static Future<bool> requestPhonePasswordResetOtp(String phone) async {
    lastForgotPasswordPhoneError = null;
    final cleanPhone = phone.trim();
    final digits = cleanPhone.replaceAll(RegExp(r'\D'), '');

    if (cleanPhone.isEmpty || digits.length < 8 || digits.length > 15) {
      lastForgotPasswordPhoneError =
          'Please enter a valid phone number (8-15 digits).';
      return false;
    }

    try {
      final res = await ApiService.post(
        ApiConfig.forgotPasswordPhoneEndpoint,
        body: {'phone': cleanPhone},
        requiresAuth: false,
      );

      if (res.success) {
        return true;
      }

      if (res.message != null && res.message!.isNotEmpty) {
        lastForgotPasswordPhoneError = res.message;
      } else {
        lastForgotPasswordPhoneError =
            'Failed to send recovery OTP. Please try again.';
      }
      return false;
    } catch (e) {
      lastForgotPasswordPhoneError = 'Connection failed: ${e.toString()}';
      return false;
    }
  }

  /// Verifikasi kode OTP 6-digit untuk pemulihan password via WhatsApp (/api/forgot-password/phone/verify).
  /// Mengembalikan reset_token (String) jika verifikasi berhasil, atau null jika gagal.
  static Future<String?> verifyPhonePasswordResetOtp(
    String phone,
    String code,
  ) async {
    lastForgotPasswordPhoneError = null;
    final cleanPhone = phone.trim();
    final cleanCode = code.trim();

    if (cleanPhone.isEmpty) {
      lastForgotPasswordPhoneError = 'Phone number is required.';
      return null;
    }
    if (cleanCode.length != 6 || int.tryParse(cleanCode) == null) {
      lastForgotPasswordPhoneError =
          'Please enter a valid 6-digit verification code.';
      return null;
    }

    try {
      final res = await ApiService.post(
        ApiConfig.forgotPasswordPhoneVerifyEndpoint,
        body: {'phone': cleanPhone, 'code': cleanCode},
        requiresAuth: false,
      );

      if (res.success && res.data is Map) {
        final data = res.data as Map;
        final token = data['reset_token']?.toString();
        if (token != null && token.isNotEmpty) {
          return token;
        }
      }

      if (res.message != null && res.message!.isNotEmpty) {
        if (res.message!.contains('tidak valid') ||
            res.message!.contains('kedaluwarsa')) {
          lastForgotPasswordPhoneError =
              'Recovery code is invalid or has expired.';
        } else {
          lastForgotPasswordPhoneError = res.message;
        }
      } else {
        lastForgotPasswordPhoneError = 'Invalid or expired verification code.';
      }
      return null;
    } catch (e) {
      lastForgotPasswordPhoneError = 'Connection failed: ${e.toString()}';
      return null;
    }
  }

  /// Reset password baru dengan nomor telepon dan reset_token via Backend API (/api/reset-password/phone).
  static Future<bool> resetPasswordWithPhone({
    required String phone,
    required String resetToken,
    required String newPassword,
    required String confirmPassword,
  }) async {
    lastResetPasswordPhoneError = null;
    final cleanPhone = phone.trim();
    final cleanToken = resetToken.trim();

    if (cleanPhone.isEmpty) {
      lastResetPasswordPhoneError = 'Phone number is required.';
      return false;
    }
    if (cleanToken.isEmpty) {
      lastResetPasswordPhoneError = 'Reset token is required.';
      return false;
    }
    if (newPassword.length < 8) {
      lastResetPasswordPhoneError = 'Password must be at least 8 characters.';
      return false;
    }
    if (newPassword != confirmPassword) {
      lastResetPasswordPhoneError = 'Passwords do not match.';
      return false;
    }

    try {
      final res = await ApiService.post(
        ApiConfig.resetPasswordPhoneEndpoint,
        body: {
          'phone': cleanPhone,
          'reset_token': cleanToken,
          'password': newPassword,
          'password_confirmation': confirmPassword,
        },
        requiresAuth: false,
      );

      if (res.success) {
        return true;
      }

      if (res.message != null && res.message!.isNotEmpty) {
        if (res.message!.contains('tidak valid') ||
            res.message!.contains('kedaluwarsa')) {
          lastResetPasswordPhoneError =
              'Recovery token is invalid or has expired. Please try again.';
        } else {
          lastResetPasswordPhoneError = res.message;
        }
      } else {
        lastResetPasswordPhoneError =
            'Failed to reset password. Please try again.';
      }
      return false;
    } catch (e) {
      lastResetPasswordPhoneError = 'Connection failed: ${e.toString()}';
      return false;
    }
  }

  /// Registrasi akun baru ke REST API backend Laravel (/api/register).
  /// Menerima nama, email dan/atau nomor telepon, dan password.
  /// Mengembalikan userId (int) jika registrasi berhasil dan kode OTP dikirim.
  /// Mengembalikan null jika validasi gagal atau terjadi error.
  static Future<int?> registerUser({
    required String name,
    String? email,
    String? phone,
    required String password,
  }) async {
    lastRegisterError = null;
    final cleanName = name.trim();
    final cleanEmail = email?.trim().toLowerCase();
    final cleanPhone = phone?.trim();

    if (cleanName.isEmpty) {
      lastRegisterError = 'Full name is required.';
      return null;
    }

    final hasEmail = cleanEmail != null && cleanEmail.isNotEmpty;
    final hasPhone = cleanPhone != null && cleanPhone.isNotEmpty;

    if (!hasEmail && !hasPhone) {
      lastRegisterError = 'An email address or phone number is required.';
      return null;
    }

    if (hasEmail && !cleanEmail.contains('@')) {
      lastRegisterError = 'A valid email address is required.';
      return null;
    }

    if (password.length < 8) {
      lastRegisterError = 'Password must be at least 8 characters.';
      return null;
    }

    try {
      final body = <String, dynamic>{
        'nama': cleanName,
        'password': password,
        'password_confirmation': password,
      };

      if (hasPhone) {
        body['phone'] = cleanPhone;
        body['nomor_telepon'] = cleanPhone;
      }
      if (hasEmail) {
        body['email'] = cleanEmail;
      }

      final res = await ApiService.post(
        ApiConfig.registerEndpoint,
        body: body,
        requiresAuth: false,
      );

      if (res.success && res.data is Map) {
        final dataMap = res.data as Map;
        final rawUserId = dataMap['user_id'];
        if (rawUserId != null) {
          final userId = (rawUserId is num)
              ? rawUserId.toInt()
              : int.tryParse(rawUserId.toString());
          if (userId != null) {
            return userId;
          }
        }
      }

      if (res.message != null && res.message!.isNotEmpty) {
        final raw = res.message!;
        if (raw.toLowerCase().contains('target class') ||
            raw.toLowerCase().contains('does not exist')) {
          lastRegisterError = 'Server error: Registration controller is not configured on backend. Please report to the backend developer.';
        } else {
          lastRegisterError = raw;
        }
      } else {
        lastRegisterError =
            'Registration failed. Please check your data and try again.';
      }
      return null;
    } catch (e) {
      lastRegisterError = 'Connection error: ${e.toString()}';
      return null;
    }
  }

  /// Verifikasi kode OTP 6-digit untuk aktivasi akun registrasi email.
  /// Endpoint: POST /api/register/verify-otp
  /// Mengembalikan true dan menyimpan Sanctum Bearer token jika berhasil.
  static Future<bool> verifyRegisterOtp({
    required int userId,
    required String code,
  }) async {
    lastRegisterError = null;
    final cleanCode = code.trim();

    if (cleanCode.length != 6) {
      lastRegisterError = 'Please enter the 6-digit verification code.';
      return false;
    }

    try {
      final res = await ApiService.post(
        ApiConfig.registerVerifyOtpEndpoint,
        body: {'user_id': userId, 'kode': cleanCode},
        requiresAuth: false,
      );

      if (res.success && res.data is Map) {
        final dataMap = res.data as Map;
        final token = dataMap['token']?.toString();
        final user = dataMap['user'];

        if (token != null && token.isNotEmpty) {
          DummyData.reset();
          AdminDummyData.reset();
          await _storage.write(key: _tokenKey, value: token);
          final userEmail = ProfileService.cleanString(
            user is Map ? user['email'] : null,
          );
          if (userEmail != null) {
            await _storage.write(key: _userKey, value: userEmail);
          } else {
            await _storage.delete(key: _userKey);
          }
          final userPhone = ProfileService.cleanString(
            user is Map ? (user['nomor_telepon'] ?? user['phone']) : null,
          );
          if (userPhone != null) {
            await _storage.write(key: _phoneKey, value: userPhone);
          } else {
            await _storage.delete(key: _phoneKey);
          }
          final userName = ProfileService.cleanString(
            user is Map ? (user['nama'] ?? user['name']) : null,
          );
          if (userName != null) {
            await _storage.write(key: _userNameKey, value: userName);
          }
          final role =
              ProfileService.cleanString(user is Map ? user['role'] : null) ??
              'user';
          await _storage.write(key: _roleKey, value: role);
          final isGoogle = _hasGoogleId(user);
          final resolvedMethod = isGoogle
              ? 'google'
              : (userEmail == null && userPhone != null ? 'phone' : 'email');
          await _storage.write(key: _loginMethodKey, value: resolvedMethod);

          if (user is Map && user['mata_uang'] != null) {
            final curr = user['mata_uang'].toString().toUpperCase();
            if (supportedCurrencies.contains(curr)) {
              preferredCurrency.value = curr;
            }
          }

          final avatar = (user is Map)
              ? (user['avatar_url'] ?? user['avatar_path'] ?? user['avatar'])
                    ?.toString()
              : null;
          if (avatar != null && avatar.isNotEmpty) {
            final resolved = ProfileService.resolveAvatarUrl(avatar);
            if (resolved != null && resolved.isNotEmpty) {
              await saveAvatarUrl(resolved);
            }
          }

          return true;
        }
      }

      if (res.message != null && res.message!.isNotEmpty) {
        lastRegisterError = res.message;
      } else {
        lastRegisterError =
            'Invalid verification code. Please check and try again.';
      }
      return false;
    } catch (e) {
      lastRegisterError = 'Connection error: ${e.toString()}';
      return false;
    }
  }

  /// Kirim ulang kode OTP aktivasi akun registrasi email/Google.
  /// Endpoint: POST /api/register/resend-otp
  static Future<bool> resendRegisterOtp(int userId) async {
    lastRegisterError = null;
    try {
      final res = await ApiService.post(
        ApiConfig.registerResendOtpEndpoint,
        body: {'user_id': userId},
        requiresAuth: false,
      );

      if (res.success) {
        return true;
      }

      if (res.message != null && res.message!.isNotEmpty) {
        lastRegisterError = res.message;
      } else {
        lastRegisterError = 'Failed to resend verification code.';
      }
      return false;
    } catch (e) {
      lastRegisterError = 'Connection error: ${e.toString()}';
      return false;
    }
  }

  /// Simpan sesi user lokal (fallback offline testing)
  static Future<void> saveLocalUser({
    required String name,
    required String email,
  }) async {
    await _storage.write(key: _tokenKey, value: _dummyToken);
    await _storage.write(key: _userKey, value: email);
    await _storage.write(key: _userNameKey, value: name);
    await _storage.write(key: _roleKey, value: 'user');
    await _storage.write(key: _loginMethodKey, value: 'email');
    AdminDummyData.registerUser(name: name, email: email);
  }

  /// Register dengan nama, email, dan password.
  static Future<bool> register(
    String name,
    String email,
    String password,
  ) async {
    final userId = await registerUser(
      name: name,
      email: email,
      password: password,
    );
    if (userId != null) {
      AdminDummyData.registerUser(name: name, email: email);
      return true;
    }
    return false;
  }

  /// Logout (sekaligus mencabut Sanctum token di backend dan membersihkan sesi Google Sign-In jika ada).
  static Future<void> logout() async {
    try {
      final token = await getToken();
      if (token != null && token.isNotEmpty && token != _dummyToken) {
        await ApiService.post(ApiConfig.logoutEndpoint);
      }
    } catch (_) {}

    try {
      if (await _googleSignIn.isSignedIn()) {
        await _googleSignIn.signOut();
      }
    } catch (_) {}

    await _storage.delete(key: _tokenKey);
    await _storage.delete(key: _userKey);
    await _storage.delete(key: _userNameKey);
    await _storage.delete(key: _phoneKey);
    await _storage.delete(key: _roleKey);
    await _storage.delete(key: _avatarKey);
    await _storage.delete(key: _loginMethodKey);

    // Bersihkan data profil & foto dari RAM agar tidak bocor ke akun berikutnya
    DummyData.reset();
    AdminDummyData.reset();
    NotificationService.reset();
    lastGoogleAccount = null;
    lastGoogleRequiresOtp = false;
    lastGoogleAccountNotFound = false;
    lastGoogleOtpDeliveryFailed = false;
    lastGoogleUserId = null;
    lastGoogleEmail = null;
  }

  /// Cek apakah user sudah login.
  static Future<bool> isLoggedIn() async {
    final token = await _storage.read(key: _tokenKey);
    return token != null && token.isNotEmpty;
  }

  /// Cek apakah akun yang sedang login adalah Admin.
  static Future<bool> isAdmin() async {
    final role = await _storage.read(key: _roleKey);
    if (role == 'admin') return true;
    final email = await getUserEmail();
    if (email != null) {
      final clean = email.trim().toLowerCase();
      if (clean == 'admin@finance.test' || clean == 'admin@finance.app') {
        return true;
      }
    }
    return false;
  }

  /// Ambil token yang disimpan.
  static Future<String?> getToken() async {
    return await _storage.read(key: _tokenKey);
  }

  static bool _hasGoogleId(dynamic user) {
    if (user is! Map) return false;
    final rawGoogleId = user['google_id'];
    return rawGoogleId != null &&
        rawGoogleId.toString().trim().isNotEmpty &&
        rawGoogleId.toString().trim().toLowerCase() != 'null';
  }

  /// Cek apakah akun yang sedang login menggunakan Google Sign-In langsung.
  static Future<bool> isGoogleUser() async {
    final method = await _storage.read(key: _loginMethodKey);
    if (method == 'google') return true;
    if (method == 'email' || method == 'phone') return false;
    try {
      if (await _googleSignIn.isSignedIn()) {
        return true;
      }
    } catch (_) {}
    return false;
  }

  /// Sinkronisasi status Google Sign-In dari respons profil backend
  /// (`User::usesGoogleSignIn()` pada backend memeriksa `google_id !== null`).
  static Future<bool> syncGoogleUserFromProfile(
    Map<dynamic, dynamic> userData, [
    Map<dynamic, dynamic>? rootData,
  ]) async {
    final hasGoogleIdField =
        userData.containsKey('google_id') ||
        (rootData?.containsKey('google_id') ?? false);
    final rawGoogleId = userData['google_id'] ?? rootData?['google_id'];
    final hasGoogleId =
        rawGoogleId != null &&
        rawGoogleId.toString().trim().isNotEmpty &&
        rawGoogleId.toString().trim().toLowerCase() != 'null';

    if (hasGoogleId) {
      await setLoginMethod('google');
      return true;
    }

    if (hasGoogleIdField) {
      if ((await getLoginMethod()) == 'google') {
        final hasPhone = (await getUserPhone())?.trim().isNotEmpty ?? false;
        await setLoginMethod(hasPhone ? 'phone' : 'email');
      }
      return false;
    }

    return await isGoogleUser();
  }

  /// Validasi aturan password sesuai backend (`Password::min(8)->letters()->numbers()`).
  static String? validatePasswordStrength(String password) {
    if (password.length < 8 ||
        !RegExp(r'[A-Za-z]').hasMatch(password) ||
        !RegExp(r'[0-9]').hasMatch(password)) {
      return 'New password must be at least 8 characters and contain both letters and numbers.';
    }
    return null;
  }

  /// Simpan metode login akun (misal: 'google', 'email', 'phone').
  static Future<void> setLoginMethod(String method) async {
    await _storage.write(key: _loginMethodKey, value: method);
  }

  /// Ambil metode login akun yang sedang aktif.
  static Future<String?> getLoginMethod() async {
    return await _storage.read(key: _loginMethodKey);
  }

  /// Ambil email user yang login.
  static Future<String?> getUserEmail() async {
    return await _storage.read(key: _userKey);
  }

  /// Ambil nama user yang login.
  static Future<String?> getUserName() async {
    return await _storage.read(key: _userNameKey);
  }

  /// Ambil nomor telepon user yang login.
  static Future<String?> getUserPhone() async {
    return await _storage.read(key: _phoneKey);
  }

  /// Perbarui email atau nomor telepon tersimpan setelah backend memverifikasi OTP,
  /// sekaligus memindahkan cache foto profil lokal ke identifier baru.
  static Future<void> updateStoredContact({
    String? email,
    String? phone,
  }) async {
    final oldKey = await _getAvatarCacheKey();
    final oldEncoded = oldKey != null ? await _storage.read(key: oldKey) : null;

    if (email != null) {
      final cleanedEmail = ProfileService.cleanString(email);
      if (cleanedEmail != null) {
        await _storage.write(key: _userKey, value: cleanedEmail);
      }
    }
    if (phone != null) {
      final cleanedPhone = ProfileService.cleanString(phone);
      if (cleanedPhone != null) {
        await _storage.write(key: _phoneKey, value: cleanedPhone);
      }
    }

    final newKey = await _getAvatarCacheKey();
    if (oldEncoded != null &&
        oldEncoded.isNotEmpty &&
        newKey != null &&
        oldKey != null &&
        newKey != oldKey) {
      await _storage.write(key: newKey, value: oldEncoded);
      await _storage.delete(key: oldKey);
    }
  }

  /// Ambil URL foto profil user yang login.
  static Future<String?> getAvatarUrl() async {
    return await _storage.read(key: _avatarKey);
  }

  /// Simpan URL foto profil user yang login ke storage lokal.
  static Future<void> saveAvatarUrl(String url) async {
    if (url.isEmpty) {
      await _storage.delete(key: _avatarKey);
    } else {
      await _storage.write(key: _avatarKey, value: url);
    }
  }

  static Future<String?> _getAvatarCacheKey() async {
    final identifier = (await getUserEmail()) ?? (await getUserPhone());
    if (identifier == null || identifier.trim().isEmpty) return null;
    final clean = identifier.trim().toLowerCase().replaceAll(
      RegExp(r'[^a-z0-9_@.-]'),
      '_',
    );
    return 'user_avatar_bytes_$clean';
  }

  /// Simpan bytes foto profil terikat pada akun aktif sebagai fallback lokal
  /// apabila URL `/storage/` backend tidak dapat diakses (mis. 403/404).
  static Future<void> saveLocalAvatarBytes(Uint8List bytes) async {
    if (bytes.isEmpty || bytes.lengthInBytes > 1500 * 1024) return;
    final key = await _getAvatarCacheKey();
    if (key == null) return;
    await _storage.write(key: key, value: base64Encode(bytes));
  }

  /// Ambil bytes foto profil fallback milik akun yang sedang login.
  static Future<Uint8List?> getLocalAvatarBytes() async {
    final key = await _getAvatarCacheKey();
    if (key == null) return null;
    final encoded = await _storage.read(key: key);
    if (encoded == null || encoded.isEmpty) return null;
    try {
      return base64Decode(encoded);
    } catch (_) {
      return null;
    }
  }

  /// Hapus cache bytes foto profil milik akun yang sedang login (dipanggil saat Remove photo).
  static Future<void> clearLocalAvatarBytes() async {
    final key = await _getAvatarCacheKey();
    if (key == null) return;
    await _storage.delete(key: key);
  }

  /// Sinkronisasikan mata uang user ke database backend Laravel (/api/account/currency)
  static Future<bool> syncCurrencyToBackend([String currency = 'IDR']) async {
    try {
      final token = await getToken();
      if (token != null && token.isNotEmpty) {
        final res = await ApiService.patch(
          ApiConfig.switchCurrencyEndpoint,
          body: {'mata_uang': currency},
        );
        return res.success;
      }
      return false;
    } catch (_) {
      return false;
    }
  }
}
