import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../data/admin_dummy_data.dart';
import '../../services/api_config.dart';
import '../../services/api_service.dart';
import '../../services/auth_service.dart';
import '../../services/profile_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/feedback.dart';
import '../../widgets/admin_header.dart';
import '../../widgets/app_card.dart';
import '../../widgets/account_contact_widgets.dart';
import '../contact_otp_verification_screen.dart';
import '../login_screen.dart' show ForgotPasswordScreen;

/// Halaman Admin Profile.
/// Tampilannya disamakan persis seperti tampilan Account/Profile User:
/// - Menu list kartu: Profile, Security, About, Sign out (tanpa notifikasi & tukar uang).
/// - Ada fitur Tambah Foto, Ganti Foto, dan Hapus Foto.
/// - Fitur About & Update Password lengkap.
class AdminProfileScreen extends StatefulWidget {
  const AdminProfileScreen({super.key, required this.onExitAdmin});

  final VoidCallback onExitAdmin;

  @override
  State<AdminProfileScreen> createState() => _AdminProfileScreenState();
}

class _AdminProfileScreenState extends State<AdminProfileScreen> {
  String _activeTab = 'profile';
  bool _isGoogleUser = false;
  String _loginMethod = 'email';
  bool _profileLoadedFromBackend = false;

  late final TextEditingController _nameCtrl;
  late final TextEditingController _emailCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _locationCtrl;

  String _committedEmail = '';
  String _committedPhone = '';
  String? _emailVerifiedAt;
  String? _phoneVerifiedAt;
  String? _googleSignInDisabledEmail;
  List<PendingContactVerification> _pendingVerifications =
      const <PendingContactVerification>[];

  final TextEditingController _currentPassCtrl = TextEditingController();
  final TextEditingController _newPassCtrl = TextEditingController();
  final TextEditingController _confirmPassCtrl = TextEditingController();

  bool _obscureCurrent = true;
  bool _obscureNew = true;
  bool _obscureConfirm = true;

  Uint8List? _avatarFile;
  Uint8List? _cachedAvatarBytes;
  Uint8List? _pendingAvatarBytes;
  String? _pendingAvatarFilename;
  bool _pendingRemoveAvatar = false;
  String? _avatarUrl;
  final _picker = ImagePicker();

  bool get _hasActivePhoto {
    if (_pendingRemoveAvatar) return false;
    if (_pendingAvatarBytes != null) return true;
    return _avatarFile != null ||
        _cachedAvatarBytes != null ||
        (_avatarUrl != null && _avatarUrl!.isNotEmpty);
  }

  bool get _showEmailField => AccountContactVisibility.showEmailField(
    committedEmail: _committedEmail,
    committedPhone: _committedPhone,
    loginMethod: _loginMethod,
  );

  bool get _showPhoneField => AccountContactVisibility.showPhoneField(
    committedEmail: _committedEmail,
    committedPhone: _committedPhone,
    loginMethod: _loginMethod,
  );

  bool get _isEmailVerified =>
      _emailVerifiedAt != null && _emailVerifiedAt!.trim().isNotEmpty;

  bool get _isPhoneVerified =>
      _phoneVerifiedAt != null && _phoneVerifiedAt!.trim().isNotEmpty;

  PendingContactVerification? _pendingFor(String type) {
    for (final item in _pendingVerifications) {
      if (item.type == type) return item;
    }
    return null;
  }

  bool _isSaving = false;
  bool _isSaved = false;
  bool _isUpdatingPassword = false;
  bool _isPasswordUpdated = false;
  String? _requestingOtpType;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController();
    _emailCtrl = TextEditingController();
    _phoneCtrl = TextEditingController();
    _locationCtrl = TextEditingController();
    if (AdminDummyData.adminAvatarFile is Uint8List) {
      _avatarFile = AdminDummyData.adminAvatarFile as Uint8List;
    }
    _initLocalAndLoad();
  }

  Future<void> _initLocalAndLoad() async {
    String? storedName;
    String? storedEmail;
    String? storedPhone;
    String? storedAvatar;
    String? storedMethod;
    Uint8List? cachedAvatarBytes;
    bool isGoogle = false;

    try {
      storedName = ProfileService.cleanString(await AuthService.getUserName());
      storedEmail = ProfileService.cleanString(
        await AuthService.getUserEmail(),
      );
      if (storedEmail != null && !storedEmail.contains('@')) {
        storedEmail = null;
      }
      storedPhone = ProfileService.cleanString(
        await AuthService.getUserPhone(),
      );
      storedAvatar = await AuthService.getAvatarUrl();
      cachedAvatarBytes = await AuthService.getLocalAvatarBytes();
      storedMethod = await AuthService.getLoginMethod();
      isGoogle = await AuthService.isGoogleUser();
    } catch (_) {}

    if (mounted) {
      setState(() {
        _isGoogleUser = isGoogle;
        if (storedMethod != null && storedMethod.isNotEmpty) {
          _loginMethod = storedMethod;
        } else if (isGoogle) {
          _loginMethod = 'google';
        } else if ((storedEmail == null || storedEmail.isEmpty) &&
            storedPhone != null &&
            storedPhone.isNotEmpty) {
          _loginMethod = 'phone';
        }
        if (isGoogle && _activeTab == 'security') {
          _activeTab = 'profile';
        }
        if (storedName != null && storedName.isNotEmpty) {
          _nameCtrl.text = storedName;
        }
        if (storedEmail != null && storedEmail.isNotEmpty) {
          _committedEmail = storedEmail;
          _emailCtrl.text = storedEmail;
        }
        if (storedPhone != null && storedPhone.isNotEmpty) {
          _committedPhone = storedPhone;
          _phoneCtrl.text = storedPhone;
        }
        if (storedAvatar != null && storedAvatar.isNotEmpty)
          _avatarUrl = storedAvatar;
        if (cachedAvatarBytes != null && cachedAvatarBytes.isNotEmpty) {
          _cachedAvatarBytes = cachedAvatarBytes;
        }
      });
    }
    await _loadProfileFromApi();
  }

  Future<void> _loadProfileFromApi() async {
    try {
      final res = await ProfileService.fetchProfile();
      if (!mounted) return;
      if (res.success && res.data is Map) {
        final map = res.data as Map;
        final rootUser = (map['user'] is Map) ? map['user'] as Map : map;
        final name =
            ProfileService.cleanString(rootUser['nama'] ?? rootUser['name']) ??
            '';
        final email = ProfileService.cleanString(rootUser['email']) ?? '';
        final phone =
            ProfileService.cleanString(
              rootUser['nomor_telepon'] ??
                  rootUser['phone'] ??
                  rootUser['no_hp'],
            ) ??
            '';
        final loc =
            ProfileService.cleanString(
              rootUser['lokasi'] ?? rootUser['location'] ?? rootUser['alamat'],
            ) ??
            '';
        final emailVerifiedAt = ProfileService.cleanString(
          rootUser['email_verified_at'],
        );
        final phoneVerifiedAt = ProfileService.cleanString(
          rootUser['nomor_telepon_verified_at'] ??
              rootUser['phone_verified_at'],
        );
        final googleId = ProfileService.cleanString(
          rootUser['google_id'] ?? map['google_id'],
        );
        final pending = ProfileService.parsePendingVerifications(
          map['pending_contact_verifications'] ??
              rootUser['pending_contact_verifications'] ??
              map['pending'],
        );

        final rawAvatar =
            map['avatar_url'] ??
            rootUser['avatar_url'] ??
            rootUser['avatar_path'];
        final resolvedAvatar = ProfileService.resolveAvatarUrl(rawAvatar);
        bool isGoogle = googleId != null && googleId.isNotEmpty;
        try {
          isGoogle = await AuthService.syncGoogleUserFromProfile(rootUser, map);
        } catch (_) {}

        String resolvedMethod = _loginMethod;
        if (isGoogle) {
          resolvedMethod = 'google';
        } else if (email.isEmpty && phone.isNotEmpty) {
          resolvedMethod = 'phone';
        } else if (email.isNotEmpty) {
          resolvedMethod = 'email';
        }

        try {
          await AuthService.setLoginMethod(resolvedMethod);
          await AuthService.updateStoredContact(
            email: email.isNotEmpty ? email : null,
            phone: phone.isNotEmpty ? phone : null,
          );
        } catch (_) {}

        final serverHasAvatarField =
            map.containsKey('avatar_url') ||
            rootUser.containsKey('avatar_url') ||
            rootUser.containsKey('avatar_path');
        final serverClearedAvatar =
            serverHasAvatarField &&
            (resolvedAvatar == null || resolvedAvatar.isEmpty);

        if (mounted) {
          setState(() {
            _profileLoadedFromBackend = true;
            _isGoogleUser = isGoogle;
            _loginMethod = resolvedMethod;
            _emailVerifiedAt = emailVerifiedAt;
            _phoneVerifiedAt = phoneVerifiedAt;
            _pendingVerifications = pending;

            if (isGoogle && _activeTab == 'security') {
              _activeTab = 'profile';
            }
            if (!_pendingRemoveAvatar && _pendingAvatarBytes == null) {
              if (resolvedAvatar != null && resolvedAvatar.isNotEmpty) {
                _avatarUrl = resolvedAvatar;
              } else if (serverClearedAvatar) {
                _avatarUrl = null;
                _cachedAvatarBytes = null;
              }
            }
            if (name.isNotEmpty) {
              _nameCtrl.text = name;
              AdminDummyData.adminName = name;
            }
            _committedEmail = email;
            _emailCtrl.text = email;
            if (email.isNotEmpty || phone.isNotEmpty) {
              AdminDummyData.adminEmail = email;
            }
            _committedPhone = phone;
            _phoneCtrl.text = phone;
            AdminDummyData.adminPhone = phone;
            _locationCtrl.text = loc;
            AdminDummyData.adminLocation = loc;
          });
        }

        if (resolvedAvatar != null && resolvedAvatar.isNotEmpty) {
          AuthService.saveAvatarUrl(resolvedAvatar);
        } else if (serverClearedAvatar) {
          AuthService.saveAvatarUrl('');
          AuthService.clearLocalAvatarBytes();
        }
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _locationCtrl.dispose();
    _currentPassCtrl.dispose();
    _newPassCtrl.dispose();
    _confirmPassCtrl.dispose();
    super.dispose();
  }

  Future<void> _handleRefresh() async {
    await _loadProfileFromApi();
  }

  Future<void> _pickPhoto() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Change profile photo',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(height: 16),
            ListTile(
              leading: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: const Color(0xFFEEF2FF),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.photo_camera_outlined,
                  color: AppColors.brand,
                ),
              ),
              title: const Text(
                'Take a photo',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: const Text('Use camera to take a new photo'),
              contentPadding: EdgeInsets.zero,
              onTap: () => Navigator.of(ctx).pop(ImageSource.camera),
            ),
            ListTile(
              leading: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: const Color(0xFFEEF2FF),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.photo_library_outlined,
                  color: AppColors.brand,
                ),
              ),
              title: const Text(
                'Choose from gallery',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: const Text('Select a photo from your gallery'),
              contentPadding: EdgeInsets.zero,
              onTap: () => Navigator.of(ctx).pop(ImageSource.gallery),
            ),
            if (_hasActivePhoto) ...[
              ListTile(
                leading: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEE2E2),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.delete_outline_rounded,
                    color: AppColors.expense,
                  ),
                ),
                title: const Text(
                  'Remove photo',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: AppColors.expense,
                  ),
                ),
                subtitle: const Text('Reset back to default avatar'),
                contentPadding: EdgeInsets.zero,
                onTap: () {
                  Navigator.of(ctx).pop();
                  _removePhoto();
                },
              ),
            ],
          ],
        ),
      ),
    );

    if (source == null) return;
    final picked = await _picker.pickImage(
      source: source,
      maxWidth: 800,
      maxHeight: 800,
      imageQuality: 85,
    );
    if (picked != null && mounted) {
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      setState(() {
        _pendingAvatarBytes = bytes;
        _pendingAvatarFilename = picked.name;
        _pendingRemoveAvatar = false;
      });
    }
  }

  void _removePhoto() {
    final hadCommittedPhoto =
        _avatarFile != null ||
        _cachedAvatarBytes != null ||
        (_avatarUrl != null && _avatarUrl!.isNotEmpty);
    setState(() {
      _pendingAvatarBytes = null;
      _pendingAvatarFilename = null;
      _pendingRemoveAvatar = hadCommittedPhoto;
    });
  }

  Widget _buildAvatarImage() {
    if (_pendingRemoveAvatar) {
      return const Center(
        child: Text(
          'A',
          style: TextStyle(
            fontSize: 34,
            fontWeight: FontWeight.w800,
            color: AppColors.brand,
          ),
        ),
      );
    }
    if (_pendingAvatarBytes != null) {
      return Image.memory(
        _pendingAvatarBytes!,
        width: 88,
        height: 88,
        fit: BoxFit.cover,
      );
    }
    if (_avatarFile != null) {
      return Image.memory(
        _avatarFile!,
        width: 88,
        height: 88,
        fit: BoxFit.cover,
      );
    }
    if (_avatarUrl != null && _avatarUrl!.isNotEmpty) {
      return Image.network(
        _avatarUrl!,
        headers: const {ApiConfig.ngrokHeaderKey: ApiConfig.ngrokHeaderValue},
        width: 88,
        height: 88,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) {
          if (_cachedAvatarBytes != null) {
            return Image.memory(
              _cachedAvatarBytes!,
              width: 88,
              height: 88,
              fit: BoxFit.cover,
            );
          }
          return const Center(
            child: Text(
              'A',
              style: TextStyle(
                fontSize: 34,
                fontWeight: FontWeight.w800,
                color: AppColors.brand,
              ),
            ),
          );
        },
      );
    }
    if (_cachedAvatarBytes != null) {
      return Image.memory(
        _cachedAvatarBytes!,
        width: 88,
        height: 88,
        fit: BoxFit.cover,
      );
    }
    return const Center(
      child: Text(
        'A',
        style: TextStyle(
          fontSize: 34,
          fontWeight: FontWeight.w800,
          color: AppColors.brand,
        ),
      ),
    );
  }

  Future<void> _saveProfile() async {
    final nameInput = _nameCtrl.text.trim();
    final emailInput = _emailCtrl.text.trim();
    final phoneInput = _phoneCtrl.text.trim();
    final locationInput = _locationCtrl.text.trim();

    final bool emailChanged =
        _showEmailField &&
        emailInput.toLowerCase() != _committedEmail.toLowerCase();
    final bool phoneChanged = _showPhoneField && phoneInput != _committedPhone;

    if (_showEmailField && _committedEmail.isNotEmpty && emailInput.isEmpty) {
      setState(() => _emailCtrl.text = _committedEmail);
      showAppPopup(
        context,
        'Connected email cannot be removed. Enter a new email address to replace it.',
        type: PopupType.warning,
      );
      return;
    }

    if (_showPhoneField && _committedPhone.isNotEmpty && phoneInput.isEmpty) {
      setState(() => _phoneCtrl.text = _committedPhone);
      showAppPopup(
        context,
        'Connected phone number cannot be removed. Enter a new phone number to replace it.',
        type: PopupType.warning,
      );
      return;
    }

    if (emailChanged && phoneChanged) {
      showAppPopup(
        context,
        'Please change and verify one contact method at a time (either email or phone number).',
        type: PopupType.warning,
      );
      return;
    }

    setState(() => _isSaving = true);

    final uploadedBytes = _pendingAvatarBytes;
    final avatarSync = await ProfileService.syncAvatarOnSave(
      pendingBytes: uploadedBytes,
      pendingFilename: _pendingAvatarFilename,
      pendingRemove: _pendingRemoveAvatar,
    );
    if (!mounted) return;
    if (!avatarSync.success) {
      setState(() => _isSaving = false);
      showAppPopup(
        context,
        avatarSync.errorMessage ?? 'Failed to update profile photo.',
        type: PopupType.error,
      );
      return;
    }

    if (uploadedBytes != null) {
      setState(() {
        _avatarFile = uploadedBytes;
        _cachedAvatarBytes = uploadedBytes;
        if (avatarSync.resolvedUrl != null &&
            avatarSync.resolvedUrl!.isNotEmpty) {
          _avatarUrl = avatarSync.resolvedUrl;
        }
        _pendingAvatarBytes = null;
        _pendingAvatarFilename = null;
        _pendingRemoveAvatar = false;
      });
    } else if (avatarSync.cleared) {
      setState(() {
        _avatarFile = null;
        _cachedAvatarBytes = null;
        _avatarUrl = null;
        _pendingRemoveAvatar = false;
      });
    }

    ApiResponse? res;
    String? apiMsg;
    try {
      res = await ProfileService.updateProfile(
        name: nameInput,
        email: emailChanged ? emailInput : null,
        phone: phoneChanged ? phoneInput : null,
        location: locationInput,
      );
      apiMsg = res.message;
    } catch (e) {
      res = null;
      apiMsg = e.toString();
    }

    if (!mounted) return;

    if (res == null || !res.success) {
      setState(() {
        _isSaving = false;
        _emailCtrl.text = _committedEmail;
        _phoneCtrl.text = _committedPhone;
      });
      showAppPopup(
        context,
        apiMsg ?? 'Failed to save profile. Please try again.',
        type: PopupType.error,
      );
      return;
    }

    final challenge = ProfileService.parseChallengeResponse(
      res,
      fallbackType: emailChanged ? 'email' : (phoneChanged ? 'phone' : null),
    );

    if (challenge != null) {
      setState(() {
        _isSaving = false;
        _emailCtrl.text = _committedEmail;
        _phoneCtrl.text = _committedPhone;
        AdminDummyData.adminName = nameInput.isEmpty ? 'Admin' : nameInput;
        if (_committedEmail.isNotEmpty) {
          AdminDummyData.adminEmail = _committedEmail;
        }
        AdminDummyData.adminPhone = _committedPhone;
        AdminDummyData.adminLocation = locationInput;
        AdminDummyData.adminAvatarFile = _avatarFile;
      });
      await _openContactOtpScreen(challenge);
      return;
    }

    AdminDummyData.adminName = nameInput.isEmpty ? 'Admin' : nameInput;
    if (_committedEmail.isNotEmpty) {
      AdminDummyData.adminEmail = _committedEmail;
    }
    AdminDummyData.adminPhone = _committedPhone;
    AdminDummyData.adminLocation = locationInput;
    AdminDummyData.adminAvatarFile = _avatarFile;

    if (mounted) {
      setState(() {
        _isSaving = false;
        _isSaved = true;
      });
      showAppPopup(
        context,
        'Profile updated successfully',
        type: PopupType.success,
      );

      await Future.delayed(const Duration(milliseconds: 1500));
      if (mounted) {
        setState(() => _isSaved = false);
      }
    }
  }

  Future<void> _openContactOtpScreen(
    ContactVerificationChallenge challenge,
  ) async {
    final result = await Navigator.of(context).push<ContactVerifyResult>(
      MaterialPageRoute<ContactVerifyResult>(
        builder: (_) => ContactOtpVerificationScreen(
          type: challenge.type,
          destinationMasked: challenge.destinationMasked,
          expiresInMinutes: challenge.expiresInMinutes,
          initialInfoMessage: challenge.message.isNotEmpty
              ? challenge.message
              : null,
        ),
      ),
    );
    if (!mounted) return;

    if (result != null && result.verified) {
      await _applyVerifiedContactResult(result);
      if (!mounted) return;
      final fallbackMsg = result.googleSignInDisabled
          ? 'Email verified. Your old Google Sign-In has been disabled; use Forgot Password with your new email to create a password.'
          : 'Your new contact has been verified and saved.';
      showAppPopup(
        context,
        result.message.isNotEmpty ? result.message : fallbackMsg,
        type: result.googleSignInDisabled
            ? PopupType.warning
            : PopupType.success,
        duration: result.googleSignInDisabled
            ? const Duration(seconds: 6)
            : null,
      );
      return;
    }

    setState(() {
      _emailCtrl.text = _committedEmail;
      _phoneCtrl.text = _committedPhone;
    });
    await _loadProfileFromApi();
    if (!mounted) return;
    showAppPopup(
      context,
      'Verification was canceled. Your existing contact remains unchanged.',
      type: PopupType.info,
    );
  }

  Future<void> _applyVerifiedContactResult(ContactVerifyResult result) async {
    final newEmail = result.email;
    final newPhone = result.phone;
    try {
      await AuthService.updateStoredContact(email: newEmail, phone: newPhone);
    } catch (_) {}

    final resolvedEmail = (newEmail != null && newEmail.isNotEmpty)
        ? newEmail
        : _committedEmail;
    final nonGoogleMethod = (resolvedEmail.isEmpty && _committedPhone.isNotEmpty)
        ? 'phone'
        : 'email';
    if (result.googleSignInDisabled) {
      try {
        await AuthService.setLoginMethod(nonGoogleMethod);
      } catch (_) {}
    }

    if (!mounted) return;
    setState(() {
      if (newEmail != null && newEmail.isNotEmpty) {
        _committedEmail = newEmail;
        _emailCtrl.text = newEmail;
        AdminDummyData.adminEmail = newEmail;
      }
      if (result.emailVerifiedAt != null) {
        _emailVerifiedAt = result.emailVerifiedAt;
      }
      if (newPhone != null && newPhone.isNotEmpty) {
        _committedPhone = newPhone;
        _phoneCtrl.text = newPhone;
        AdminDummyData.adminPhone = newPhone;
      }
      if (result.phoneVerifiedAt != null) {
        _phoneVerifiedAt = result.phoneVerifiedAt;
      }
      if (result.googleSignInDisabled) {
        _isGoogleUser = false;
        _loginMethod = nonGoogleMethod;
        _googleSignInDisabledEmail = resolvedEmail;
      }
      _pendingVerifications = _pendingVerifications
          .where((item) => item.type != result.type)
          .toList();
    });

    await _loadProfileFromApi();
  }

  Future<void> _openForgotPasswordWithEmail(String email) async {
    final targetEmail =
        email.trim().isNotEmpty ? email.trim() : _committedEmail;
    final resetDone = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => ForgotPasswordScreen(initialEmail: targetEmail),
      ),
    );
    if (!mounted) return;
    if (resetDone == true) {
      setState(() => _googleSignInDisabledEmail = null);
      showAppPopup(
        context,
        'Password reset successfully. You can now sign in with your new email and password.',
        type: PopupType.success,
      );
    }
  }

  Future<void> _requestOtpForExistingContact(String type) async {
    if (_requestingOtpType != null || _isSaving) return;
    setState(() => _requestingOtpType = type);
    try {
      final res = await ProfileService.requestContactVerification(type: type);
      if (!mounted) return;
      final challenge = ProfileService.parseChallengeResponse(
        res,
        fallbackType: type,
      );
      if (challenge != null) {
        setState(() => _requestingOtpType = null);
        await _openContactOtpScreen(challenge);
        return;
      }
      if (res.success) {
        await _loadProfileFromApi();
        if (!mounted) return;
        showAppPopup(
          context,
          res.message ?? 'Your contact is already verified.',
          type: PopupType.success,
        );
      } else {
        showAppPopup(
          context,
          res.message ?? 'Failed to request verification code.',
          type: PopupType.error,
        );
      }
    } catch (e) {
      if (mounted) {
        showAppPopup(
          context,
          'Connection error: ${e.toString()}',
          type: PopupType.error,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _requestingOtpType = null);
      }
    }
  }

  Future<void> _updatePassword() async {
    if (_isGoogleUser) return;
    final cur = _currentPassCtrl.text;
    final np = _newPassCtrl.text;
    final cp = _confirmPassCtrl.text;

    if (cur.isEmpty) {
      showAppPopup(
        context,
        'Please enter your current password.',
        type: PopupType.warning,
      );
      return;
    }
    final passwordError = AuthService.validatePasswordStrength(np);
    if (passwordError != null) {
      showAppPopup(context, passwordError, type: PopupType.warning);
      return;
    }
    if (np != cp) {
      showAppPopup(
        context,
        'New passwords do not match.',
        type: PopupType.warning,
      );
      return;
    }

    setState(() => _isUpdatingPassword = true);

    try {
      final res = await ApiService.put(
        ApiConfig.passwordEndpoint,
        body: {
          'current_password': cur,
          'password': np,
          'password_confirmation': cp,
        },
      );

      if (!mounted) return;

      if (res.success) {
        setState(() {
          _isUpdatingPassword = false;
          _isPasswordUpdated = true;
          _currentPassCtrl.clear();
          _newPassCtrl.clear();
          _confirmPassCtrl.clear();
        });

        await Future.delayed(const Duration(milliseconds: 1500));
        if (mounted) {
          setState(() => _isPasswordUpdated = false);
        }
      } else {
        setState(() => _isUpdatingPassword = false);
        showAppPopup(
          context,
          res.message ??
              'Failed to update password. Please check your current password.',
          type: PopupType.error,
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isUpdatingPassword = false);
        showAppPopup(context, 'Error: ${e.toString()}', type: PopupType.error);
      }
    }
  }

  void _confirmLogout() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'Sign out',
          style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.ink),
        ),
        content: const Text(
          'Are you sure you want to sign out of the Admin panel?',
          style: TextStyle(fontSize: 14, color: AppColors.muted),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text(
              'Cancel',
              style: TextStyle(
                color: AppColors.muted,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              widget.onExitAdmin();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.expense,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text(
              'Sign out',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.page,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const AdminHeader(),
          Expanded(
            child: RefreshIndicator(
              color: AppColors.brand,
              backgroundColor: Colors.white,
              strokeWidth: 3.0,
              displacement: 40.0,
              onRefresh: _handleRefresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 36),
                children: [
                  // Title & Subtitle (sama persis formatnya dengan user account screen)
                  const Text(
                    'Account',
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _isGoogleUser
                        ? 'Manage your profile and administrative settings.'
                        : 'Manage your profile, security, and administrative settings.',
                    style: const TextStyle(
                      fontSize: 14,
                      color: AppColors.muted,
                    ),
                  ),
                  const SizedBox(height: 18),

                  // Card Navigasi Menu Vertikal (Style persis user: Profile, Security, About, Sign Out)
                  AppCard(
                    padding: const EdgeInsets.symmetric(
                      vertical: 8,
                      horizontal: 8,
                    ),
                    child: Column(
                      children: [
                        _navItem(
                          tabKey: 'profile',
                          icon: Icons.person_outline_rounded,
                          label: 'Profile',
                          isSelected: _activeTab == 'profile',
                          onTap: () => setState(() => _activeTab = 'profile'),
                        ),
                        if (!_isGoogleUser)
                          _navItem(
                            tabKey: 'security',
                            icon: Icons.shield_outlined,
                            label: 'Security',
                            isSelected: _activeTab == 'security',
                            onTap: () =>
                                setState(() => _activeTab = 'security'),
                          ),
                        _navItem(
                          tabKey: 'about',
                          icon: Icons.info_outline_rounded,
                          label: 'About',
                          isSelected: _activeTab == 'about',
                          onTap: () => setState(() => _activeTab = 'about'),
                        ),
                        _navItem(
                          tabKey: 'signout',
                          icon: Icons.logout_rounded,
                          label: 'Sign out',
                          isSelected: false,
                          isDestructive: true,
                          onTap: _confirmLogout,
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 18),

                  // Konten Tab Aktif
                  if (_activeTab == 'profile') ...[
                    _buildProfileSection(),
                  ] else if (_activeTab == 'security' && !_isGoogleUser) ...[
                    _buildSecuritySection(),
                  ] else if (_activeTab == 'about') ...[
                    _buildAboutSection(),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _navItem({
    required String tabKey,
    required IconData icon,
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
    bool isDestructive = false,
  }) {
    final color = isDestructive
        ? const Color(0xFFEF4444)
        : isSelected
        ? AppColors.brand
        : const Color(0xFF4B5563);

    final bgColor = isSelected ? const Color(0xFFEEF2FF) : Colors.transparent;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Material(
        color: bgColor,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Icon(icon, size: 20, color: color),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: isSelected
                          ? FontWeight.w700
                          : FontWeight.w500,
                      color: color,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ─── TAB 1: Profile Section ───
  Widget _buildProfileSection() {
    return AppCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: const [
              Text(
                'Profile',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                ),
              ),
              Text(
                'Your public account details',
                style: TextStyle(fontSize: 13, color: AppColors.muted),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Avatar Header dengan Foto, Tambah Foto & Hapus Foto
          Center(
            child: Column(
              children: [
                GestureDetector(
                  onTap: _pickPhoto,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        width: 88,
                        height: 88,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: const Color(0xFFF3ECE4),
                          border: Border.all(
                            color: const Color(0xFFE5E7EB),
                            width: 3,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.06),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        alignment: Alignment.center,
                        child: ClipOval(child: _buildAvatarImage()),
                      ),
                      // Camera badge kecil di sudut avatar
                      Positioned(
                        bottom: 0,
                        right: 0,
                        child: Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: AppColors.dark,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2),
                          ),
                          child: const Icon(
                            Icons.camera_alt_rounded,
                            size: 14,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  _nameCtrl.text.isEmpty
                      ? AdminDummyData.adminName
                      : _nameCtrl.text,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 8),

                // Tombol aksi Tambah/Ganti Foto dan Hapus Foto
                Builder(
                  builder: (context) {
                    final bool hasPhoto = _hasActivePhoto;
                    return Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        GestureDetector(
                          onTap: _pickPhoto,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFEEF2FF),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  hasPhoto
                                      ? Icons.edit_outlined
                                      : Icons.add_a_photo_outlined,
                                  size: 14,
                                  color: AppColors.brand,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  hasPhoto ? 'Change photo' : 'Add photo',
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.brand,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (hasPhoto) ...[
                          const SizedBox(width: 8),
                          GestureDetector(
                            onTap: _removePhoto,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 7,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFEE2E2),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.delete_outline_rounded,
                                    size: 14,
                                    color: AppColors.expense,
                                  ),
                                  SizedBox(width: 4),
                                  Text(
                                    'Remove',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.expense,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ],
                    );
                  },
                ),
                const SizedBox(height: 6),
                const Text(
                  'JPG or PNG. Maximum file size 2 MB.',
                  style: TextStyle(fontSize: 12, color: AppColors.muted),
                ),
              ],
            ),
          ),

          const SizedBox(height: 24),
          const Divider(color: Color(0xFFF3F4F6), height: 1),
          const SizedBox(height: 20),

          if (_googleSignInDisabledEmail != null) ...[
            GoogleSignInDisabledNotice(
              email: _googleSignInDisabledEmail!,
              onForgotPassword: () =>
                  _openForgotPasswordWithEmail(_googleSignInDisabledEmail!),
              onDismiss: () =>
                  setState(() => _googleSignInDisabledEmail = null),
            ),
            const SizedBox(height: 16),
          ],

          // Form fields data admin
          _formLabel('Full name'),
          const SizedBox(height: 8),
          _inputField(
            _nameCtrl,
            'Full name',
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 16),

          if (_showEmailField) ...[
            ContactVerificationField(
              type: 'email',
              label: 'Email address',
              hint: 'Email address',
              controller: _emailCtrl,
              keyboardType: TextInputType.emailAddress,
              committedValue: _committedEmail,
              statusLoaded: _profileLoadedFromBackend,
              isVerified: _isEmailVerified,
              pending: _pendingFor('email'),
              isBusy: _requestingOtpType == 'email',
              onChanged: (_) => setState(() {}),
              onRequestVerification: () =>
                  _requestOtpForExistingContact('email'),
              onOpenPendingOtp: () {
                final pending = _pendingFor('email');
                if (pending != null) {
                  _openContactOtpScreen(pending.toChallenge());
                }
              },
            ),
            const SizedBox(height: 16),
          ],

          if (_showPhoneField) ...[
            ContactVerificationField(
              type: 'phone',
              label: 'Phone number',
              hint: 'Phone Number',
              controller: _phoneCtrl,
              keyboardType: TextInputType.phone,
              committedValue: _committedPhone,
              statusLoaded: _profileLoadedFromBackend,
              isVerified: _isPhoneVerified,
              pending: _pendingFor('phone'),
              isBusy: _requestingOtpType == 'phone',
              onChanged: (_) => setState(() {}),
              onRequestVerification: () =>
                  _requestOtpForExistingContact('phone'),
              onOpenPendingOtp: () {
                final pending = _pendingFor('phone');
                if (pending != null) {
                  _openContactOtpScreen(pending.toChallenge());
                }
              },
            ),
            const SizedBox(height: 16),
          ],

          _formLabel('Location'),
          const SizedBox(height: 8),
          _inputField(_locationCtrl, 'Location'),
          const SizedBox(height: 24),

          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton(
              onPressed: _isSaving ? null : _saveProfile,
              style: ElevatedButton.styleFrom(
                backgroundColor: _isSaved
                    ? const Color(0xFF10B981)
                    : AppColors.dark,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: _isSaving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (_isSaved) ...[
                          const Icon(
                            Icons.check_circle_rounded,
                            size: 18,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 8),
                        ],
                        Text(
                          _isSaved ? 'Saved successfully' : 'Save changes',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }

  // ─── TAB 2: Security / Update Password Section ───
  Widget _buildSecuritySection() {
    if (_isGoogleUser) {
      return const SizedBox.shrink();
    }
    return AppCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: const Color(0xFFEEF2FF),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.shield_outlined,
                  color: AppColors.brand,
                  size: 22,
                ),
              ),
              const SizedBox(width: 14),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Security / Change Password',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Update your password to keep your admin account secure.',
                      style: TextStyle(fontSize: 13, color: AppColors.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          if (_googleSignInDisabledEmail != null) ...[
            GoogleSignInDisabledNotice(
              email: _googleSignInDisabledEmail!,
              onForgotPassword: () =>
                  _openForgotPasswordWithEmail(_googleSignInDisabledEmail!),
              onDismiss: () =>
                  setState(() => _googleSignInDisabledEmail = null),
            ),
            const SizedBox(height: 16),
          ],

          // Form Update Password
          _formLabel('Current Password'),
          const SizedBox(height: 8),
          _passwordField(
            _currentPassCtrl,
            'Enter current password',
            _obscureCurrent,
            () => setState(() => _obscureCurrent = !_obscureCurrent),
          ),
          const SizedBox(height: 16),

          _formLabel('New Password'),
          const SizedBox(height: 8),
          _passwordField(
            _newPassCtrl,
            'Enter new password',
            _obscureNew,
            () => setState(() => _obscureNew = !_obscureNew),
          ),
          const SizedBox(height: 16),

          _formLabel('Confirm New Password'),
          const SizedBox(height: 8),
          _passwordField(
            _confirmPassCtrl,
            'Confirm new password',
            _obscureConfirm,
            () => setState(() => _obscureConfirm = !_obscureConfirm),
          ),
          const SizedBox(height: 24),

          SizedBox(
            width: double.infinity,
            height: 46,
            child: ElevatedButton(
              onPressed: _isUpdatingPassword ? null : _updatePassword,
              style: ElevatedButton.styleFrom(
                backgroundColor: _isPasswordUpdated
                    ? const Color(0xFF10B981)
                    : AppColors.dark,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: _isUpdatingPassword
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          _isPasswordUpdated
                              ? Icons.check_circle_rounded
                              : Icons.lock_outline_rounded,
                          size: 16,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _isPasswordUpdated
                              ? 'Password updated!'
                              : 'Update Password',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }

  // ─── TAB 3: About Section ───
  Widget _buildAboutSection() {
    return AppCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: const Color(0xFFEEF2FF),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.info_outline_rounded,
                  color: AppColors.brand,
                  size: 22,
                ),
              ),
              const SizedBox(width: 14),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'About Application',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'System & administrative details',
                      style: TextStyle(fontSize: 13, color: AppColors.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          _aboutItem('Application Name', 'Finance App'),
          _aboutItem('System Role', 'Super Administrator'),
          _aboutItem('App Version', '2.0.0'),
          _aboutItem('Platform', 'Mobile App (Flutter)'),
          _aboutItem('Backend API', 'Laravel Framework'),
          _aboutItem('Organization', 'PKL Madtive Studio'),
        ],
      ),
    );
  }

  Widget _aboutItem(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 14,
              color: AppColors.muted,
              fontWeight: FontWeight.w500,
            ),
          ),
          Text(
            value,
            style: const TextStyle(
              fontSize: 14,
              color: AppColors.ink,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  // ─── Helper Form Widgets ───
  Widget _formLabel(String label) {
    return Text(
      label,
      style: const TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w700,
        color: AppColors.ink,
      ),
    );
  }

  Widget _inputField(
    TextEditingController controller,
    String hint, {
    TextInputType keyboardType = TextInputType.text,
    ValueChanged<String>? onChanged,
  }) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      onChanged: onChanged,
      style: const TextStyle(
        fontSize: 14,
        color: AppColors.ink,
        fontWeight: FontWeight.w500,
      ),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(fontSize: 14, color: AppColors.muted),
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: AppColors.brand, width: 1.5),
        ),
      ),
    );
  }

  Widget _passwordField(
    TextEditingController controller,
    String hint,
    bool obscure,
    VoidCallback onToggle,
  ) {
    return TextField(
      controller: controller,
      obscureText: obscure,
      style: const TextStyle(
        fontSize: 14,
        color: AppColors.ink,
        fontWeight: FontWeight.w500,
      ),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(fontSize: 14, color: AppColors.muted),
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
        suffixIcon: IconButton(
          icon: Icon(
            obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
            color: AppColors.muted,
            size: 20,
          ),
          onPressed: onToggle,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: AppColors.brand, width: 1.5),
        ),
      ),
    );
  }
}
