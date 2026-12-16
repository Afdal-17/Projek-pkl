import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../data/dummy_data.dart';
import '../services/auth_service.dart';
import '../services/profile_service.dart';
import '../theme/app_colors.dart';
import '../utils/currency.dart';
import '../utils/feedback.dart';
import '../utils/refresh_notifier.dart';
import '../widgets/app_card.dart';
import '../widgets/app_header.dart';
import '../widgets/account_contact_widgets.dart';
import 'contact_otp_verification_screen.dart';
import 'notifications_screen.dart';
import '../services/api_config.dart';
import '../services/api_service.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    required this.onLogout,
    this.profileLoader,
    this.profileUpdater,
    this.contactVerificationRequester,
    this.contactOtpVerifier,
    this.contactOtpResender,
    this.googleIdTokenPicker,
    this.initialLoginMethod,
  });

  final VoidCallback onLogout;
  final Future<ApiResponse> Function()? profileLoader;
  final Future<ApiResponse> Function({
    String? name,
    String? phone,
    String? location,
    String? currency,
    String? email,
  })?
  profileUpdater;
  final Future<ApiResponse> Function({required String type, String? value})?
  contactVerificationRequester;
  final Future<ApiResponse> Function({
    required String type,
    required String code,
    String? googleIdToken,
  })?
  contactOtpVerifier;
  final Future<ApiResponse> Function({required String type})?
  contactOtpResender;
  final Future<GoogleContactTokenResult> Function({String? expectedEmail})?
  googleIdTokenPicker;
  final String? initialLoginMethod;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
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
  List<PendingContactVerification> _pendingVerifications =
      const <PendingContactVerification>[];

  final TextEditingController _currentPassCtrl = TextEditingController();
  final TextEditingController _newPassCtrl = TextEditingController();
  final TextEditingController _confirmPassCtrl = TextEditingController();

  bool _obscureCurrent = true;
  bool _obscureNew = true;
  bool _obscureConfirm = true;
  bool _isUpdatingPassword = false;
  bool _isPasswordUpdated = false;
  String? _requestingOtpType;

  late String _selectedCurrency;
  bool _isCurrencyDropdownOpen = false;

  Uint8List? _profileImage;
  Uint8List? _cachedAvatarBytes;
  Uint8List? _pendingAvatarBytes;
  String? _pendingAvatarFilename;
  bool _pendingRemoveAvatar = false;
  String? _avatarUrl;
  final _picker = ImagePicker();

  bool get _hasActivePhoto {
    if (_pendingRemoveAvatar) return false;
    if (_pendingAvatarBytes != null) return true;
    return _profileImage != null ||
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

  bool _isPreferencesSaving = false;
  bool _isPreferencesSaved = false;

  @override
  void initState() {
    super.initState();
    _loginMethod = widget.initialLoginMethod ?? 'email';
    _nameCtrl = TextEditingController();
    _emailCtrl = TextEditingController();
    _phoneCtrl = TextEditingController();
    _locationCtrl = TextEditingController();
    _selectedCurrency = preferredCurrency.value;
    if (DummyData.userAvatarFile is Uint8List) {
      _profileImage = DummyData.userAvatarFile as Uint8List;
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
    bool isGoogle = _loginMethod == 'google';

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
      storedMethod =
          widget.initialLoginMethod ?? await AuthService.getLoginMethod();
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
    await _loadProfile();
  }

  Future<void> _loadProfile() async {
    try {
      final res =
          await (widget.profileLoader?.call() ?? ProfileService.fetchProfile());
      if (!mounted) return;
      if (res.success && res.data != null && res.data is Map) {
        final rootData = res.data as Map;
        final data = (rootData['user'] is Map)
            ? rootData['user'] as Map
            : rootData;
        final name =
            ProfileService.cleanString(data['nama'] ?? data['name']) ?? '';
        final email = ProfileService.cleanString(data['email']) ?? '';
        final phone =
            ProfileService.cleanString(
              data['nomor_telepon'] ?? data['phone'] ?? data['no_hp'],
            ) ??
            '';
        final location =
            ProfileService.cleanString(
              data['lokasi'] ?? data['location'] ?? data['alamat'],
            ) ??
            '';
        final currency =
            ProfileService.cleanString(data['mata_uang'] ?? data['currency']) ??
            '';
        final emailVerifiedAt = ProfileService.cleanString(
          data['email_verified_at'],
        );
        final phoneVerifiedAt = ProfileService.cleanString(
          data['nomor_telepon_verified_at'] ?? data['phone_verified_at'],
        );
        final googleId = ProfileService.cleanString(
          data['google_id'] ?? rootData['google_id'],
        );
        final pending = ProfileService.parsePendingVerifications(
          rootData['pending_contact_verifications'] ??
              data['pending_contact_verifications'] ??
              rootData['pending'],
        );

        final rawAvatar =
            rootData['avatar_url'] ?? data['avatar_url'] ?? data['avatar_path'];
        final resolvedAvatar = ProfileService.resolveAvatarUrl(rawAvatar);
        bool isGoogle = googleId != null && googleId.isNotEmpty;
        try {
          isGoogle = await AuthService.syncGoogleUserFromProfile(
            data,
            rootData,
          );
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
            rootData.containsKey('avatar_url') ||
            data.containsKey('avatar_url') ||
            data.containsKey('avatar_path');
        final serverClearedAvatar =
            serverHasAvatarField &&
            (resolvedAvatar == null || resolvedAvatar.isEmpty);

        if (!mounted) return;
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
            DummyData.userName = name;
          }
          _committedEmail = email;
          _emailCtrl.text = email;
          if (email.isNotEmpty || phone.isNotEmpty) {
            DummyData.userEmail = email;
          }
          _committedPhone = phone;
          _phoneCtrl.text = phone;
          DummyData.userPhone = phone;

          _locationCtrl.text = location;
          DummyData.userLocation = location;

          if (currency.isNotEmpty) {
            _selectedCurrency = currency;
            preferredCurrency.value = currency;
          }
        });

        try {
          if (resolvedAvatar != null && resolvedAvatar.isNotEmpty) {
            await AuthService.saveAvatarUrl(resolvedAvatar);
          } else if (serverClearedAvatar) {
            await AuthService.saveAvatarUrl('');
            await AuthService.clearLocalAvatarBytes();
          }
        } catch (_) {}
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
    await _loadProfile();
  }

  void _removePhoto() {
    final hadCommittedPhoto =
        _profileImage != null ||
        _cachedAvatarBytes != null ||
        (_avatarUrl != null && _avatarUrl!.isNotEmpty);
    setState(() {
      _pendingAvatarBytes = null;
      _pendingAvatarFilename = null;
      _pendingRemoveAvatar = hadCommittedPhoto;
    });
  }

  Future<void> _pickPhoto() async {
    final bool hasExistingPhoto = _hasActivePhoto;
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
              subtitle: const Text('Use your camera to take a new photo'),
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
            if (hasExistingPhoto) ...[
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
                subtitle: const Text('Go back to the default avatar'),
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

  Widget _buildAvatarImage() {
    if (_pendingRemoveAvatar) {
      return const Center(
        child: Icon(Icons.person_rounded, size: 52, color: Color(0xFF8C7E72)),
      );
    }
    if (_pendingAvatarBytes != null) {
      return Image.memory(
        _pendingAvatarBytes!,
        width: 86,
        height: 86,
        fit: BoxFit.cover,
      );
    }
    if (_profileImage != null) {
      return Image.memory(
        _profileImage!,
        width: 86,
        height: 86,
        fit: BoxFit.cover,
      );
    }
    if (_avatarUrl != null && _avatarUrl!.isNotEmpty) {
      return Image.network(
        _avatarUrl!,
        headers: const {ApiConfig.ngrokHeaderKey: ApiConfig.ngrokHeaderValue},
        width: 86,
        height: 86,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) {
          if (_cachedAvatarBytes != null) {
            return Image.memory(
              _cachedAvatarBytes!,
              width: 86,
              height: 86,
              fit: BoxFit.cover,
            );
          }
          return const Center(
            child: Icon(
              Icons.person_rounded,
              size: 52,
              color: Color(0xFF8C7E72),
            ),
          );
        },
      );
    }
    if (_cachedAvatarBytes != null) {
      return Image.memory(
        _cachedAvatarBytes!,
        width: 86,
        height: 86,
        fit: BoxFit.cover,
      );
    }
    return const Center(
      child: Icon(Icons.person_rounded, size: 52, color: Color(0xFF8C7E72)),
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

    setState(() {
      _isSaving = true;
    });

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
        _profileImage = uploadedBytes;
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
        _profileImage = null;
        _cachedAvatarBytes = null;
        _avatarUrl = null;
        _pendingRemoveAvatar = false;
      });
    }

    ApiResponse? res;
    try {
      final updater = widget.profileUpdater ?? ProfileService.updateProfile;
      res = await updater(
        name: nameInput,
        email: emailChanged ? emailInput : null,
        phone: phoneChanged ? phoneInput : null,
        location: locationInput,
        currency: _selectedCurrency,
      );
    } catch (_) {
      res = null;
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
        res?.message ?? 'Failed to save profile. Please try again.',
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
        DummyData.userName = nameInput.isEmpty ? DummyData.userName : nameInput;
        if (_committedEmail.isNotEmpty) {
          DummyData.userEmail = _committedEmail;
        }
        DummyData.userPhone = _committedPhone;
        DummyData.userLocation = locationInput;
        DummyData.userAvatarFile = _profileImage;
      });
      if (_selectedCurrency != preferredCurrency.value) {
        preferredCurrency.value = _selectedCurrency;
      }
      await _openContactOtpScreen(challenge, targetEmail: emailInput);
      return;
    }

    // Update local state hanya setelah backend berhasil
    setState(() {
      DummyData.userName = nameInput.isEmpty ? DummyData.userName : nameInput;
      if (_committedEmail.isNotEmpty) {
        DummyData.userEmail = _committedEmail;
      }
      DummyData.userPhone = _committedPhone;
      DummyData.userLocation = locationInput;
      DummyData.userAvatarFile = _profileImage;
    });

    if (_selectedCurrency != preferredCurrency.value) {
      preferredCurrency.value = _selectedCurrency;
    }

    await Future.delayed(const Duration(milliseconds: 300));
    if (mounted) {
      setState(() {
        _isSaving = false;
        _isSaved = true;
      });

      await Future.delayed(const Duration(milliseconds: 1500));
      if (mounted) {
        setState(() => _isSaved = false);
      }
    }
  }

  Future<void> _openContactOtpScreen(
    ContactVerificationChallenge challenge, {
    String? targetEmail,
  }) async {
    final resolvedTargetEmail =
        (targetEmail != null && targetEmail.trim().isNotEmpty)
        ? targetEmail.trim()
        : challenge.targetEmail;
    final result = await Navigator.of(context).push<ContactVerifyResult>(
      MaterialPageRoute<ContactVerifyResult>(
        builder: (_) => ContactOtpVerificationScreen(
          type: challenge.type,
          destinationMasked: challenge.destinationMasked,
          expiresInMinutes: challenge.expiresInMinutes,
          initialInfoMessage: challenge.message.isNotEmpty
              ? challenge.message
              : null,
          requireGoogleIdToken: _isGoogleUser && challenge.isEmail,
          targetEmail: resolvedTargetEmail,
          onPickGoogleIdToken: widget.googleIdTokenPicker,
          onVerify: widget.contactOtpVerifier,
          onResend: widget.contactOtpResender,
        ),
      ),
    );
    if (!mounted) return;

    if (result != null && result.verified) {
      await _applyVerifiedContactResult(result);
      if (!mounted) return;
      final fallbackMsg = result.googleSignInReplaced
          ? 'Email verified and Google Sign-In updated to your new Google account.'
          : 'Your new contact has been verified and saved.';
      showAppPopup(
        context,
        result.message.isNotEmpty ? result.message : fallbackMsg,
        type: PopupType.success,
      );
      return;
    }

    setState(() {
      _emailCtrl.text = _committedEmail;
      _phoneCtrl.text = _committedPhone;
    });
    await _loadProfile();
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

    if (result.googleSignInReplaced) {
      try {
        await AuthService.setLoginMethod('google');
      } catch (_) {}
    }

    if (!mounted) return;
    setState(() {
      if (newEmail != null && newEmail.isNotEmpty) {
        _committedEmail = newEmail;
        _emailCtrl.text = newEmail;
        DummyData.userEmail = newEmail;
      }
      if (result.emailVerifiedAt != null) {
        _emailVerifiedAt = result.emailVerifiedAt;
      }
      if (newPhone != null && newPhone.isNotEmpty) {
        _committedPhone = newPhone;
        _phoneCtrl.text = newPhone;
        DummyData.userPhone = newPhone;
      }
      if (result.phoneVerifiedAt != null) {
        _phoneVerifiedAt = result.phoneVerifiedAt;
      }
      if (result.googleSignInReplaced) {
        _isGoogleUser = true;
        _loginMethod = 'google';
      }
      _pendingVerifications = _pendingVerifications
          .where((item) => item.type != result.type)
          .toList();
    });

    await _loadProfile();
  }

  Future<void> _requestOtpForExistingContact(String type) async {
    if (_requestingOtpType != null || _isSaving) return;
    setState(() => _requestingOtpType = type);
    try {
      final requester =
          widget.contactVerificationRequester ??
          ProfileService.requestContactVerification;
      final res = await requester(type: type);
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
        await _loadProfile();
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

  Future<void> _savePreferences() async {
    setState(() {
      _isPreferencesSaving = true;
      _isCurrencyDropdownOpen = false;
    });

    final previousCurrency = preferredCurrency.value;
    final success = await AuthService.syncCurrencyToBackend(_selectedCurrency);

    if (mounted) {
      if (success) {
        await DummyData.fetchLiveRates();
        preferredCurrency.value = _selectedCurrency;
        AppRefreshNotifier.notifyDataChanged(immediate: true);

        setState(() {
          _isPreferencesSaving = false;
          _isPreferencesSaved = true;
        });

        await Future.delayed(const Duration(milliseconds: 2000));
        if (mounted) {
          setState(() => _isPreferencesSaved = false);
        }
      } else {
        setState(() {
          _isPreferencesSaving = false;
          _selectedCurrency = previousCurrency;
        });
        showAppPopup(
          context,
          'Failed to update currency preference. Please try again.',
          type: PopupType.error,
        );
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
          'Are you sure you want to sign out of your account?',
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
              widget.onLogout();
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.page,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const AppHeader(),
          Expanded(
            child: RefreshIndicator(
              color: AppColors.brand,
              backgroundColor: Colors.white,
              strokeWidth: 3.0,
              displacement: 40.0,
              onRefresh: _handleRefresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
                children: [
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
                        ? 'Manage your profile and finance preferences.'
                        : 'Manage your profile, security, and finance preferences.',
                    style: const TextStyle(
                      fontSize: 14,
                      color: AppColors.muted,
                    ),
                  ),
                  const SizedBox(height: 18),

                  // ─── Navigation Tabs Card ───
                  AppCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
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
                          tabKey: 'preferences',
                          icon: Icons.settings_outlined,
                          label: 'Finance preferences',
                          isSelected: _activeTab == 'preferences',
                          onTap: () =>
                              setState(() => _activeTab = 'preferences'),
                        ),
                        _navItem(
                          tabKey: 'notifications',
                          icon: Icons.notifications_none_rounded,
                          label: 'Notifications',
                          isSelected: false,
                          onTap: () {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const NotificationsScreen(),
                              ),
                            );
                          },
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

                  // ─── Active Tab Content ───
                  if (_activeTab == 'profile') ...[
                    _buildProfileSection(),
                  ] else if (_activeTab == 'security' && !_isGoogleUser) ...[
                    _buildSecuritySection(),
                  ] else if (_activeTab == 'preferences') ...[
                    _buildFinancePreferencesSection(),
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

  // ─── Tab 1: Profile Section ───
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
          Center(
            child: Column(
              children: [
                GestureDetector(
                  onTap: _pickPhoto,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        width: 86,
                        height: 86,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: const Color(0xFFF3ECE4),
                          border: Border.all(
                            color: const Color(0xFFE5E7EB),
                            width: 3,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.05),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: ClipOval(child: _buildAvatarImage()),
                      ),
                      // Camera badge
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
                  _nameCtrl.text.isEmpty ? DummyData.userName : _nameCtrl.text,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 8),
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

          // Form fields data profile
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

  // ─── Tab: About Section ───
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
                      'Application & system details',
                      style: TextStyle(fontSize: 13, color: AppColors.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          _aboutItem('Application Name', 'Finance App'),
          _aboutItem('App Version', '2.0.0'),
          _aboutItem('Platform', 'Mobile App (Flutter)'),
          _aboutItem('Developer', 'PKL Madtive Studio'),
          _aboutItem('Backend API', 'Laravel Framework'),
          const SizedBox(height: 12),
          const Divider(color: Color(0xFFF3F4F6), height: 1),
          const SizedBox(height: 14),
          const Text(
            'Finance App is a personal finance management application that helps you track expenses, manage wallets, set saving targets, and monitor your financial health with ease.',
            style: TextStyle(fontSize: 13, color: AppColors.muted, height: 1.5),
          ),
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

  // ─── Tab 2: Security Section ───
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
                      'Update your password to keep your account secure.',
                      style: TextStyle(fontSize: 13, color: AppColors.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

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

  // ─── Tab 3: Finance Preferences Section ───
  Widget _buildFinancePreferencesSection() {
    final currencyDetails = <String, Map<String, String>>{
      'IDR': {'symbol': 'Rp', 'title': 'IDR (Rp)', 'name': 'Indonesian Rupiah'},
      'USD': {'symbol': r'$', 'title': 'USD (\$)', 'name': 'US Dollar'},
      'EUR': {'symbol': '€', 'title': 'EUR (€)', 'name': 'Euro'},
    };

    final currentInfo =
        currencyDetails[_selectedCurrency] ??
        {'symbol': _selectedCurrency, 'title': _selectedCurrency, 'name': ''};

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
                  Icons.settings_outlined,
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
                      'Finance preferences',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Set your reporting currency',
                      style: TextStyle(fontSize: 13, color: AppColors.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),

          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFE5E7EB)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Default currency',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Primary currency for transactions and balances',
                  style: TextStyle(fontSize: 13, color: AppColors.muted),
                ),
                const SizedBox(height: 14),

                // Currency selector trigger button
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() {
                    _isCurrencyDropdownOpen = !_isCurrencyDropdownOpen;
                  }),
                  child: Container(
                    height: 48,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: _isCurrencyDropdownOpen
                            ? AppColors.brand
                            : const Color(0xFFE5E7EB),
                        width: _isCurrencyDropdownOpen ? 1.5 : 1,
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEEF2FF),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            currentInfo['symbol']!,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AppColors.brand,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            currentInfo['title']!,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: AppColors.ink,
                            ),
                          ),
                        ),
                        Icon(
                          _isCurrencyDropdownOpen
                              ? Icons.keyboard_arrow_up_rounded
                              : Icons.keyboard_arrow_down_rounded,
                          color: AppColors.muted,
                        ),
                      ],
                    ),
                  ),
                ),

                // Currency dropdown popup
                if (_isCurrencyDropdownOpen) ...[
                  const SizedBox(height: 8),
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFE5E7EB)),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.08),
                          blurRadius: 16,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(
                          padding: EdgeInsets.fromLTRB(16, 6, 16, 8),
                          child: Text(
                            'SELECT CURRENCY',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.5,
                              color: Color(0xFF9CA3AF),
                            ),
                          ),
                        ),
                        for (final entry in currencyDetails.entries) ...[
                          _currencyOption(
                            code: entry.key,
                            symbol: entry.value['symbol']!,
                            title: entry.value['title']!,
                            name: entry.value['name']!,
                            isSelected: _selectedCurrency == entry.key,
                            onTap: () {
                              setState(() {
                                _selectedCurrency = entry.key;
                                _isCurrencyDropdownOpen = false;
                              });
                              _savePreferences();
                            },
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton(
              onPressed: _isPreferencesSaving ? null : _savePreferences,
              style: ElevatedButton.styleFrom(
                backgroundColor: _isPreferencesSaved
                    ? const Color(0xFF10B981)
                    : AppColors.dark,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: _isPreferencesSaving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (_isPreferencesSaved) ...[
                          const Icon(
                            Icons.check_circle_rounded,
                            size: 18,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 8),
                        ],
                        Text(
                          _isPreferencesSaved
                              ? 'Saved successfully'
                              : 'Save preferences',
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

  Widget _currencyOption({
    required String code,
    required String symbol,
    required String title,
    required String name,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        color: isSelected ? const Color(0xFFF0F3FF) : Colors.transparent,
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: isSelected ? AppColors.brand : const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Center(
                child: Text(
                  symbol,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: isSelected ? Colors.white : AppColors.ink,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: isSelected ? AppColors.brand : AppColors.ink,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    name,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.muted,
                    ),
                  ),
                ],
              ),
            ),
            if (isSelected)
              const Icon(Icons.check_rounded, size: 20, color: AppColors.brand),
          ],
        ),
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
    void Function(String)? onChanged,
  }) {
    return Container(
      height: 48,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: TextField(
        controller: controller,
        keyboardType: keyboardType,
        onChanged: onChanged,
        style: const TextStyle(fontSize: 15, color: AppColors.ink),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: const TextStyle(color: AppColors.muted),
          border: InputBorder.none,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(vertical: 13),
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
