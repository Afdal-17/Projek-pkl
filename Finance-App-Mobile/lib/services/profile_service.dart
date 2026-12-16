import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'api_config.dart';
import 'api_service.dart';
import 'auth_service.dart';

/// Represents a pending contact verification returned by `/api/account`
/// or `/api/account/contact-verifications`.
class PendingContactVerification {
  final String type;
  final String destinationMasked;
  final String? targetEmail;
  final DateTime? expiresAt;

  const PendingContactVerification({
    required this.type,
    required this.destinationMasked,
    this.targetEmail,
    this.expiresAt,
  });

  bool get isEmail => type == 'email';
  bool get isPhone => type == 'phone';

  ContactVerificationChallenge toChallenge() {
    final minutes = expiresAt != null
        ? expiresAt!.difference(DateTime.now()).inMinutes.clamp(1, 60)
        : 10;
    return ContactVerificationChallenge(
      type: type,
      destinationMasked: destinationMasked,
      targetEmail: targetEmail,
      expiresInMinutes: minutes,
      expiresAt: expiresAt,
    );
  }

  factory PendingContactVerification.fromJson(Map<String, dynamic> json) {
    final rawType = (json['type'] ?? '').toString().trim().toLowerCase();
    final rawDest = (json['destination_masked'] ?? json['destination'] ?? '')
        .toString()
        .trim();
    final rawTarget = ProfileService.cleanString(
      json['target_value'] ?? json['target_email'] ?? json['email'],
    );
    final unmaskedDest = (!rawDest.contains('*') && rawDest.contains('@'))
        ? rawDest
        : null;
    final rawExpires = ProfileService.cleanString(json['expires_at']);
    return PendingContactVerification(
      type: rawType,
      destinationMasked: rawDest,
      targetEmail: rawType == 'email' ? (rawTarget ?? unmaskedDest) : null,
      expiresAt: rawExpires != null ? DateTime.tryParse(rawExpires) : null,
    );
  }
}

/// Represents a `202 verification_required` challenge returned after
/// updating a contact or requesting/resending contact OTP.
class ContactVerificationChallenge {
  final String type;
  final String destinationMasked;
  final String? targetEmail;
  final int expiresInMinutes;
  final DateTime? expiresAt;
  final String message;

  const ContactVerificationChallenge({
    required this.type,
    required this.destinationMasked,
    this.targetEmail,
    required this.expiresInMinutes,
    this.expiresAt,
    this.message = '',
  });

  bool get isEmail => type == 'email';
  bool get isPhone => type == 'phone';
}

/// Result returned when `POST /api/account/contact-verifications/verify` succeeds (`200`).
class ContactVerifyResult {
  final bool verified;
  final String type;
  final String? email;
  final String? emailVerifiedAt;
  final String? phone;
  final String? phoneVerifiedAt;
  final bool googleSignInDisabled;
  final bool googleSignInReplaced;
  final String message;

  const ContactVerifyResult({
    required this.verified,
    required this.type,
    this.email,
    this.emailVerifiedAt,
    this.phone,
    this.phoneVerifiedAt,
    this.googleSignInDisabled = false,
    this.googleSignInReplaced = false,
    this.message = '',
  });

  factory ContactVerifyResult.fromResponse(
    ApiResponse res, {
    required String fallbackType,
  }) {
    final data = res.data is Map
        ? Map<String, dynamic>.from(res.data as Map)
        : const <String, dynamic>{};
    final contact = data['contact'] is Map
        ? Map<String, dynamic>.from(data['contact'] as Map)
        : const <String, dynamic>{};
    final rawType = (data['type'] ?? fallbackType)
        .toString()
        .trim()
        .toLowerCase();
    final rawDisabled = data['google_sign_in_disabled'];
    final googleSignInDisabled =
        rawDisabled == true ||
        rawDisabled == 1 ||
        rawDisabled?.toString().trim().toLowerCase() == 'true' ||
        rawDisabled?.toString().trim() == '1';
    final rawReplaced = data['google_sign_in_replaced'];
    final googleSignInReplaced =
        rawReplaced == true ||
        rawReplaced == 1 ||
        rawReplaced?.toString().trim().toLowerCase() == 'true' ||
        rawReplaced?.toString().trim() == '1';
    return ContactVerifyResult(
      verified: res.success,
      type: rawType,
      email: ProfileService.cleanString(contact['email']),
      emailVerifiedAt: ProfileService.cleanString(contact['email_verified_at']),
      phone: ProfileService.cleanString(
        contact['nomor_telepon'] ?? contact['phone'],
      ),
      phoneVerifiedAt: ProfileService.cleanString(
        contact['nomor_telepon_verified_at'] ?? contact['phone_verified_at'],
      ),
      googleSignInDisabled: googleSignInDisabled,
      googleSignInReplaced: googleSignInReplaced,
      message: res.message ?? '',
    );
  }
}

/// Service untuk pengelolaan profil user melalui RESTful API backend Laravel
class ProfileService {
  ProfileService._();

  /// Mengonversi avatar_path atau avatar_url dari backend ke URL publik yang valid untuk diakses mobile
  static String? resolveAvatarUrl(dynamic avatarUrlOrPath) {
    if (avatarUrlOrPath == null) return null;
    final str = avatarUrlOrPath.toString().trim();
    if (str.isEmpty || str == 'null') return null;

    final baseUri = Uri.parse(ApiConfig.baseUrl);
    final portStr = baseUri.hasPort ? ':${baseUri.port}' : '';
    final origin = '${baseUri.scheme}://${baseUri.host}$portStr';

    if (str.startsWith('http://') || str.startsWith('https://')) {
      final uri = Uri.tryParse(str);
      if (uri != null) {
        // Biarkan URL gambar Google eksternal apa adanya
        if (uri.host.contains('googleusercontent.com')) {
          return str;
        }
        // Jika URL menuju storage backend lokal/LAN/ngrok, selalu arahkan melalui origin aktif
        if (uri.path.contains('/storage/')) {
          return '$origin${uri.path}';
        }
        if (uri.host == 'localhost' || uri.host == '127.0.0.1') {
          return '$origin${uri.path}';
        }
      }
      return str;
    }

    final cleanPath = str.startsWith('/')
        ? str
        : (str.startsWith('storage/') ? '/$str' : '/storage/$str');
    return '$origin$cleanPath';
  }

  /// Mengambil data profil user yang sedang login (`GET /api/account` atau `GET /api/user`)
  static Future<ApiResponse> fetchProfile() async {
    final res = await ApiService.get(ApiConfig.accountEndpoint);
    if (res.success) return res;
    // Fallback ke /api/user
    return await ApiService.get(ApiConfig.userEndpoint);
  }

  /// Memperbarui profil user (`PATCH /api/account`)
  /// ProfileUpdateRequest Laravel menerima:
  /// - nama (string)
  /// - nomor_telepon / phone (string)
  /// - lokasi / location (string)
  /// - mata_uang / currency ('IDR' / 'USD' / 'EUR')
  /// - email (string)
  static Future<ApiResponse> updateProfile({
    String? name,
    String? phone,
    String? location,
    String? currency,
    String? email,
  }) async {
    final body = <String, dynamic>{
      'nama': ?name,
      'nomor_telepon': ?phone,
      'lokasi': ?location,
      'mata_uang': ?currency,
      'email': ?email,
    };
    return await ApiService.patch(ApiConfig.accountEndpoint, body: body);
  }

  /// Normalizes optional JSON fields, treating empty strings or literal `"null"` as `null`.
  static String? cleanString(dynamic value) {
    if (value == null) return null;
    final text = value.toString().trim();
    if (text.isEmpty || text.toLowerCase() == 'null') return null;
    return text;
  }

  /// Parses `pending_contact_verifications` / `pending` arrays returned by backend.
  static List<PendingContactVerification> parsePendingVerifications(
    dynamic rawList,
  ) {
    if (rawList is! List) return const <PendingContactVerification>[];
    final items = <PendingContactVerification>[];
    for (final entry in rawList) {
      if (entry is Map) {
        final parsed = PendingContactVerification.fromJson(
          Map<String, dynamic>.from(entry),
        );
        if (parsed.type.isNotEmpty) {
          items.add(parsed);
        }
      }
    }
    return items;
  }

  /// Extracts a [ContactVerificationChallenge] when backend responds `202`
  /// (`status: "verification_required"`). Returns `null` for normal saves.
  static ContactVerificationChallenge? parseChallengeResponse(
    ApiResponse res, {
    String? fallbackType,
  }) {
    final data = res.data is Map
        ? Map<String, dynamic>.from(res.data as Map)
        : const <String, dynamic>{};
    final status = cleanString(data['status'])?.toLowerCase();
    if (res.statusCode != 202 && status != 'verification_required') {
      return null;
    }

    final type = (cleanString(data['type']) ?? fallbackType ?? '')
        .toLowerCase();
    if (type.isEmpty) return null;

    final destinationMasked =
        cleanString(data['destination_masked'] ?? data['destination']) ?? '';
    final rawExpiresAt = cleanString(data['expires_at']);
    final expiresAt = rawExpiresAt != null
        ? DateTime.tryParse(rawExpiresAt)
        : null;

    int expiresInMinutes = 10;
    final rawMinutes = data['expires_in_minutes'];
    if (rawMinutes is int && rawMinutes > 0) {
      expiresInMinutes = rawMinutes;
    } else if (rawMinutes != null) {
      final parsed = int.tryParse(rawMinutes.toString());
      if (parsed != null && parsed > 0) {
        expiresInMinutes = parsed;
      }
    } else if (expiresAt != null) {
      final diff = expiresAt.difference(DateTime.now()).inMinutes;
      expiresInMinutes = diff.clamp(1, 60);
    }

    return ContactVerificationChallenge(
      type: type,
      destinationMasked: destinationMasked,
      expiresInMinutes: expiresInMinutes,
      expiresAt: expiresAt,
      message: res.message ?? '',
    );
  }

  /// Fetches currently active pending contact verifications (`GET /api/account/contact-verifications`).
  static Future<List<PendingContactVerification>>
  fetchPendingContactVerifications() async {
    final res = await ApiService.get(
      ApiConfig.accountContactVerificationsEndpoint,
    );
    if (!res.success || res.data is! Map) {
      return const <PendingContactVerification>[];
    }
    final data = Map<String, dynamic>.from(res.data as Map);
    return parsePendingVerifications(
      data['pending'] ?? data['pending_contact_verifications'],
    );
  }

  /// Requests or restarts a 6-digit contact verification OTP (`POST /api/account/contact-verifications`).
  static Future<ApiResponse> requestContactVerification({
    required String type,
    String? value,
  }) async {
    final cleanedValue = cleanString(value);
    final body = <String, dynamic>{
      'type': type.trim().toLowerCase(),
      'value': ?cleanedValue,
    };
    return await ApiService.post(
      ApiConfig.accountContactVerificationsEndpoint,
      body: body,
    );
  }

  /// Resends a 6-digit OTP for a pending contact verification (`POST /api/account/contact-verifications/resend`).
  static Future<ApiResponse> resendContactVerification({
    required String type,
  }) async {
    return await ApiService.post(
      ApiConfig.accountContactVerificationsResendEndpoint,
      body: {'type': type.trim().toLowerCase()},
    );
  }

  /// Verifies the 6-digit OTP and commits the new verified contact on backend (`POST /api/account/contact-verifications/verify`).
  static Future<ApiResponse> verifyContactVerification({
    required String type,
    required String code,
    String? googleIdToken,
  }) async {
    final body = <String, dynamic>{
      'type': type.trim().toLowerCase(),
      'code': code.trim(),
    };
    final cleanedToken = cleanString(googleIdToken);
    if (cleanedToken != null) {
      body['google_id_token'] = cleanedToken;
    }
    return await ApiService.post(
      ApiConfig.accountContactVerificationsVerifyEndpoint,
      body: body,
    );
  }

  /// Upload foto avatar pengguna (`POST /api/account/avatar`) multipart/form-data
  static Future<ApiResponse> uploadAvatar(
    Uint8List bytes, {
    String filename = 'avatar.jpg',
  }) async {
    try {
      final token = await AuthService.getToken();
      final uri = Uri.parse(ApiConfig.accountAvatarEndpoint);
      final request = http.MultipartRequest('POST', uri);

      // Jangan sertakan Content-Type: application/json karena menimpa multipart/form-data
      final headers = <String, String>{
        'Accept': 'application/json',
        ApiConfig.ngrokHeaderKey: ApiConfig.ngrokHeaderValue,
      };
      if (token != null && token.isNotEmpty) {
        headers['Authorization'] = 'Bearer $token';
      }
      request.headers.addAll(headers);

      request.files.add(
        http.MultipartFile.fromBytes('avatar', bytes, filename: filename),
      );

      final streamedResponse = await request.send().timeout(
        const Duration(seconds: 30),
      );
      final response = await http.Response.fromStream(streamedResponse);
      final isSuccess = response.statusCode >= 200 && response.statusCode < 300;

      dynamic responseData;
      try {
        responseData = jsonDecode(response.body);
      } catch (_) {}

      return ApiResponse(
        success: isSuccess,
        statusCode: response.statusCode,
        message: isSuccess
            ? 'Avatar uploaded successfully'
            : (responseData is Map && responseData['message'] != null
                  ? responseData['message'].toString()
                  : 'Failed to upload avatar'),
        data: responseData,
      );
    } catch (e) {
      return ApiResponse(
        success: false,
        statusCode: 500,
        message: 'Connection failed: $e',
      );
    }
  }

  /// Hapus foto avatar pengguna (`DELETE /api/account/avatar`)
  static Future<ApiResponse> deleteAvatar() async {
    return await ApiService.delete(ApiConfig.accountAvatarEndpoint);
  }

  /// Sinkronisasikan perubahan foto profil (upload baru atau hapus) saat tombol
  /// Save Changes ditekan, sekaligus memperbarui cache avatar lokal milik akun.
  static Future<
    ({bool success, String? resolvedUrl, bool cleared, String? errorMessage})
  >
  syncAvatarOnSave({
    Uint8List? pendingBytes,
    String? pendingFilename,
    required bool pendingRemove,
  }) async {
    if (pendingBytes != null) {
      final res = await uploadAvatar(
        pendingBytes,
        filename: (pendingFilename != null && pendingFilename.isNotEmpty)
            ? pendingFilename
            : 'avatar.jpg',
      );
      if (!res.success) {
        return (
          success: false,
          resolvedUrl: null,
          cleared: false,
          errorMessage: res.message ?? 'Failed to upload photo to server',
        );
      }

      await AuthService.saveLocalAvatarBytes(pendingBytes);
      String? resolvedUrl;
      if (res.data is Map) {
        final resMap = res.data as Map;
        final rawUrl = resMap['avatar_url'] ?? resMap['avatar_path'];
        resolvedUrl = resolveAvatarUrl(rawUrl);
        if (resolvedUrl != null && resolvedUrl.isNotEmpty) {
          await AuthService.saveAvatarUrl(resolvedUrl);
        }
      }
      return (
        success: true,
        resolvedUrl: resolvedUrl,
        cleared: false,
        errorMessage: null,
      );
    }

    if (pendingRemove) {
      final res = await deleteAvatar();
      if (!res.success) {
        return (
          success: false,
          resolvedUrl: null,
          cleared: false,
          errorMessage: res.message ?? 'Failed to remove photo on server',
        );
      }
      await AuthService.saveAvatarUrl('');
      await AuthService.clearLocalAvatarBytes();
      return (
        success: true,
        resolvedUrl: null,
        cleared: true,
        errorMessage: null,
      );
    }

    return (
      success: true,
      resolvedUrl: null,
      cleared: false,
      errorMessage: null,
    );
  }
}
