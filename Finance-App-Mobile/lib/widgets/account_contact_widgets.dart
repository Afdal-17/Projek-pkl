import 'package:flutter/material.dart';

import '../services/profile_service.dart';
import '../theme/app_colors.dart';
import 'google_logo.dart';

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

/// Shared card for real Google OAuth account linking (`POST /api/account/google/link`).
/// Reflects backend `google_id` state without fabricating linked status.
class GoogleOAuthLinkCard extends StatelessWidget {
  final bool statusLoaded;
  final bool hasGoogleLinked;
  final bool isLinking;
  final VoidCallback onLinkGoogle;

  const GoogleOAuthLinkCard({
    super.key,
    required this.statusLoaded,
    required this.hasGoogleLinked,
    required this.isLinking,
    required this.onLinkGoogle,
  });

  @override
  Widget build(BuildContext context) {
    final statusLabel = hasGoogleLinked
        ? 'Linked'
        : (statusLoaded ? 'Not linked' : 'Syncing...');
    final statusBg = hasGoogleLinked
        ? AppColors.incomeSoft
        : const Color(0xFFF3F4F6);
    final statusFg = hasGoogleLinked ? AppColors.income : AppColors.muted;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF9FAFB),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const GoogleLogo(size: 18),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Google Account (OAuth)',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: statusBg,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  statusLabel,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: statusFg,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            hasGoogleLinked
                ? 'Your account is linked with Google OAuth sign-in.'
                : 'Connect your Google identity using Google OAuth. Entering a Gmail address alone does not link Google.',
            style: const TextStyle(
              fontSize: 12.5,
              color: AppColors.muted,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 44,
            child: OutlinedButton(
              onPressed: isLinking ? null : onLinkGoogle,
              style: OutlinedButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: AppColors.ink,
                side: const BorderSide(color: AppColors.line),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: isLinking
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const GoogleLogo(size: 18),
                        const SizedBox(width: 10),
                        Text(
                          hasGoogleLinked
                              ? 'Switch Google Account'
                              : 'Link Google Account',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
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
}
