import 'package:flutter/material.dart';

import '../services/profile_service.dart';
import '../theme/app_colors.dart';

/// Shared visibility rules for account contact columns.
///
/// - Users who registered with Email or Google see only Email (unless a phone
///   number is already attached on the backend).
/// - Users who registered with Phone see only Phone (unless an email is already
///   attached on the backend).
class AccountContactVisibility {
  AccountContactVisibility._();

  static bool showEmailField({
    required String committedEmail,
    required String committedPhone,
    required String loginMethod,
  }) {
    return committedEmail.trim().isNotEmpty ||
        (committedPhone.trim().isEmpty &&
            loginMethod.trim().toLowerCase() != 'phone');
  }

  static bool showPhoneField({
    required String committedEmail,
    required String committedPhone,
    required String loginMethod,
  }) {
    return committedPhone.trim().isNotEmpty ||
        (committedEmail.trim().isEmpty &&
            loginMethod.trim().toLowerCase() == 'phone');
  }
}

/// Shared contact input block (Email or Phone) with real backend verification
/// status badges and pending OTP entry action.
class ContactVerificationField extends StatelessWidget {
  final String type; // 'email' | 'phone'
  final String label;
  final String hint;
  final TextEditingController controller;
  final TextInputType keyboardType;
  final String committedValue;
  final bool statusLoaded;
  final bool isVerified;
  final PendingContactVerification? pending;
  final bool isBusy;
  final ValueChanged<String>? onChanged;
  final VoidCallback onRequestVerification;
  final VoidCallback onOpenPendingOtp;

  const ContactVerificationField({
    super.key,
    required this.type,
    required this.label,
    required this.hint,
    required this.controller,
    required this.keyboardType,
    required this.committedValue,
    required this.statusLoaded,
    required this.isVerified,
    required this.pending,
    required this.isBusy,
    this.onChanged,
    required this.onRequestVerification,
    required this.onOpenPendingOtp,
  });

  bool get _isEmail => type == 'email';

  @override
  Widget build(BuildContext context) {
    final hasCommitted = committedValue.trim().isNotEmpty;
    final showBadge = statusLoaded && (hasCommitted || pending != null);
    final channelLabel = _isEmail ? 'Email' : 'WhatsApp';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.ink,
                ),
              ),
            ),
            if (showBadge) _buildStatusPill(),
            if (statusLoaded &&
                hasCommitted &&
                !isVerified &&
                pending == null) ...[
              const SizedBox(width: 8),
              isBusy
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : GestureDetector(
                      onTap: onRequestVerification,
                      child: Text(
                        _isEmail ? 'Verify email' : 'Verify WhatsApp',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.brand,
                        ),
                      ),
                    ),
            ],
          ],
        ),
        const SizedBox(height: 8),
        Container(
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
        ),
        const SizedBox(height: 6),
        if (pending != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFFEFF6FF),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFBFDBFE)),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.mark_chat_unread_outlined,
                  size: 16,
                  color: Color(0xFF1D4ED8),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Pending $channelLabel OTP for ${pending!.destinationMasked}. Current contact stays active until verified.',
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF1E3A8A),
                      height: 1.35,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                TextButton(
                  onPressed: onOpenPendingOtp,
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    backgroundColor: Colors.white,
                    foregroundColor: const Color(0xFF1D4ED8),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                      side: const BorderSide(color: Color(0xFF93C5FD)),
                    ),
                  ),
                  child: const Text(
                    'Enter OTP',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          )
        else
          Text(
            _isEmail
                ? 'Changing email sends a 6-digit OTP to your new email address.'
                : 'Changing phone number sends a 6-digit OTP via WhatsApp.',
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.muted,
              height: 1.35,
            ),
          ),
      ],
    );
  }

  Widget _buildStatusPill() {
    if (pending != null) {
      return _pill(
        label: 'Pending OTP',
        bg: const Color(0xFFEFF6FF),
        fg: const Color(0xFF1D4ED8),
        icon: Icons.schedule_rounded,
      );
    }
    if (isVerified) {
      return _pill(
        label: 'Verified',
        bg: AppColors.incomeSoft,
        fg: AppColors.income,
        icon: Icons.verified_outlined,
      );
    }
    return _pill(
      label: 'Unverified',
      bg: AppColors.warnSoft,
      fg: AppColors.warn,
      icon: Icons.info_outline_rounded,
    );
  }

  Widget _pill({
    required String label,
    required Color bg,
    required Color fg,
    required IconData icon,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: fg),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}

/// Warning card shown after a Google account verifies a new email address and
/// backend revokes the previous `google_id` (`google_sign_in_disabled: true`).
class GoogleSignInDisabledNotice extends StatelessWidget {
  final String email;
  final VoidCallback onForgotPassword;
  final VoidCallback? onDismiss;

  const GoogleSignInDisabledNotice({
    super.key,
    required this.email,
    required this.onForgotPassword,
    this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final cleanEmail = email.trim();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFFDE68A)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 1),
                child: Icon(
                  Icons.warning_amber_rounded,
                  size: 18,
                  color: Color(0xFFB45309),
                ),
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Old Google Sign-In disabled',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF92400E),
                  ),
                ),
              ),
              if (onDismiss != null)
                GestureDetector(
                  onTap: onDismiss,
                  child: const Icon(
                    Icons.close_rounded,
                    size: 16,
                    color: Color(0xFF92400E),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            cleanEmail.isNotEmpty
                ? 'Your previous Google account can no longer be used to sign in. Use Forgot Password with $cleanEmail to set a local password before signing out.'
                : 'Your previous Google account can no longer be used to sign in. Use Forgot Password with your new email to set a local password before signing out.',
            style: const TextStyle(
              fontSize: 12.5,
              color: Color(0xFF78350F),
              height: 1.4,
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 36,
            child: ElevatedButton.icon(
              onPressed: onForgotPassword,
              icon: const Icon(Icons.lock_reset_rounded, size: 16),
              label: const Text(
                'Set password via Forgot Password',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF92400E),
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
