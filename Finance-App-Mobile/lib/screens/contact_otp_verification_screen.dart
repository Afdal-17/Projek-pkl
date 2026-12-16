import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/api_service.dart';
import '../services/auth_service.dart';
import '../services/profile_service.dart';
import '../theme/app_colors.dart';

/// OTP verification screen used right after updating an account contact
/// (`PATCH /api/account` -> `202`) or restarting verification from the Account page.
///
/// Email OTPs are delivered via Email; Phone OTPs are delivered via WhatsApp.
/// Canceling or pressing Back returns `null`, leaving the existing contact unchanged.
class ContactOtpVerificationScreen extends StatefulWidget {
  final String type; // 'email' | 'phone'
  final String destinationMasked;
  final int expiresInMinutes;
  final String? initialInfoMessage;
  final String? initialErrorMessage;
  final bool requireGoogleIdToken;
  final String? targetEmail;
  final Future<GoogleContactTokenResult> Function({String? expectedEmail})?
  onPickGoogleIdToken;
  final Future<ApiResponse> Function({
    required String type,
    required String code,
    String? googleIdToken,
  })?
  onVerify;
  final Future<ApiResponse> Function({required String type})? onResend;

  const ContactOtpVerificationScreen({
    super.key,
    required this.type,
    required this.destinationMasked,
    this.expiresInMinutes = 10,
    this.initialInfoMessage,
    this.initialErrorMessage,
    this.requireGoogleIdToken = false,
    this.targetEmail,
    this.onPickGoogleIdToken,
    this.onVerify,
    this.onResend,
  });

  @override
  State<ContactOtpVerificationScreen> createState() =>
      _ContactOtpVerificationScreenState();
}

class _ContactOtpVerificationScreenState
    extends State<ContactOtpVerificationScreen> {
  final TextEditingController _codeCtrl = TextEditingController();

  bool _isVerifying = false;
  bool _isResending = false;
  late String _destinationMasked;
  late int _expiresInMinutes;
  String? _errorMessage;
  String? _infoMessage;

  Timer? _cooldownTimer;
  int _resendSecondsRemaining = 60;

  bool get _isEmail => widget.type.trim().toLowerCase() == 'email';

  @override
  void initState() {
    super.initState();
    _destinationMasked = widget.destinationMasked;
    _expiresInMinutes = widget.expiresInMinutes;
    _errorMessage = widget.initialErrorMessage;
    _infoMessage = widget.initialInfoMessage;

    if (widget.initialErrorMessage != null &&
        widget.initialErrorMessage!.isNotEmpty) {
      _resendSecondsRemaining = 0;
    } else {
      _startCooldown();
    }
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _codeCtrl.dispose();
    super.dispose();
  }

  void _startCooldown([int seconds = 60]) {
    _cooldownTimer?.cancel();
    setState(() => _resendSecondsRemaining = seconds);
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_resendSecondsRemaining <= 1) {
        timer.cancel();
        setState(() => _resendSecondsRemaining = 0);
      } else {
        setState(() => _resendSecondsRemaining -= 1);
      }
    });
  }

  Future<void> _submitVerify() async {
    final code = _codeCtrl.text.trim();
    if (code.length != 6 || !RegExp(r'^\d{6}$').hasMatch(code)) {
      setState(() {
        _errorMessage = 'Please enter the 6-digit verification code.';
      });
      return;
    }

    setState(() {
      _isVerifying = true;
      _errorMessage = null;
      _infoMessage = null;
    });

    try {
      String? googleIdToken;
      if (widget.requireGoogleIdToken && _isEmail) {
        final pickFn =
            widget.onPickGoogleIdToken ??
            AuthService.pickGoogleIdTokenForEmailChange;
        final pickRes = await pickFn(expectedEmail: widget.targetEmail);
        if (!mounted) return;
        if (pickRes.canceled || !pickRes.success || pickRes.idToken == null) {
          setState(() {
            _errorMessage = pickRes.message ?? 'Google verification is required to complete this email change.';
          });
          return;
        }
        googleIdToken = pickRes.idToken;
      }

      final verifyFn =
          widget.onVerify ?? ProfileService.verifyContactVerification;
      final res = await verifyFn(
        type: widget.type,
        code: code,
        googleIdToken: googleIdToken,
      );
      if (!mounted) return;

      if (res.success) {
        final result = ContactVerifyResult.fromResponse(
          res,
          fallbackType: widget.type,
        );
        Navigator.of(context).pop(result);
        return;
      }

      setState(() {
        _errorMessage =
            res.message ??
            'Verification failed. Check your code or request a new OTP.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Connection error while verifying OTP: ${e.toString()}';
      });
    } finally {
      if (mounted) {
        setState(() => _isVerifying = false);
      }
    }
  }

  Future<void> _handleResend() async {
    if (_resendSecondsRemaining > 0 || _isResending || _isVerifying) return;

    setState(() {
      _isResending = true;
      _errorMessage = null;
      _infoMessage = null;
    });

    try {
      final resendFn =
          widget.onResend ?? ProfileService.resendContactVerification;
      final res = await resendFn(type: widget.type);
      if (!mounted) return;

      if (res.success) {
        final challenge = ProfileService.parseChallengeResponse(
          res,
          fallbackType: widget.type,
        );
        setState(() {
          if (challenge != null) {
            if (challenge.destinationMasked.isNotEmpty) {
              _destinationMasked = challenge.destinationMasked;
            }
            _expiresInMinutes = challenge.expiresInMinutes;
          }
          _infoMessage =
              res.message ??
              (_isEmail
                  ? 'A new 6-digit verification code has been sent to your email.'
                  : 'A new 6-digit verification code has been sent via WhatsApp.');
        });
        _startCooldown();
      } else {
        setState(() {
          _errorMessage =
              res.message ??
              'Could not resend verification code. Please try again.';
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Connection error while resending OTP: ${e.toString()}';
      });
    } finally {
      if (mounted) {
        setState(() => _isResending = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final channelLabel = _isEmail ? 'Email' : 'WhatsApp';
    final contactLabel = _isEmail ? 'email address' : 'phone number';
    final destinationDisplay = _destinationMasked.isNotEmpty
        ? _destinationMasked
        : contactLabel;

    return Scaffold(
      backgroundColor: AppColors.page,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.white,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: AppColors.ink),
          onPressed: _isVerifying
              ? null
              : () => Navigator.of(context).pop(null),
        ),
        title: Text(
          _isEmail ? 'Verify Email OTP' : 'Verify WhatsApp OTP',
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: AppColors.ink,
          ),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.line),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          color: _isEmail
                              ? AppColors.brandSoft
                              : AppColors.incomeSoft,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Icon(
                          _isEmail
                              ? Icons.mark_email_read_outlined
                              : Icons.chat_bubble_outline_rounded,
                          color: _isEmail ? AppColors.brand : AppColors.income,
                          size: 28,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      _isEmail
                          ? 'Confirm your email address'
                          : 'Confirm your phone number',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Enter the 6-digit verification code sent via $channelLabel to $destinationDisplay. Code expires in $_expiresInMinutes minutes.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 13.5,
                        color: AppColors.muted,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEFF6FF),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFBFDBFE)),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.shield_outlined,
                            size: 18,
                            color: Color(0xFF1D4ED8),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Your existing $contactLabel stays active until this verification succeeds. Canceling keeps your account unchanged.',
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: Color(0xFF1E3A8A),
                                height: 1.4,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_infoMessage != null && _infoMessage!.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.incomeSoft,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFBBF7D0)),
                        ),
                        child: Text(
                          _infoMessage!,
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppColors.income,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                    if (_errorMessage != null && _errorMessage!.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.expenseSoft,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFFECACA)),
                        ),
                        child: Text(
                          _errorMessage!,
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppColors.expense,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    const Text(
                      '6-Digit OTP Code',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _codeCtrl,
                      keyboardType: TextInputType.number,
                      maxLength: 6,
                      textAlign: TextAlign.center,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 10,
                        color: AppColors.ink,
                      ),
                      decoration: InputDecoration(
                        counterText: '',
                        hintText: '------',
                        hintStyle: const TextStyle(
                          color: Color(0xFFCBD5E1),
                          letterSpacing: 10,
                        ),
                        filled: true,
                        fillColor: const Color(0xFFF9FAFB),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: AppColors.line),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(
                            color: AppColors.brand,
                            width: 1.5,
                          ),
                        ),
                      ),
                      onSubmitted: (_) => _submitVerify(),
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      height: 48,
                      child: ElevatedButton(
                        onPressed: _isVerifying ? null : _submitVerify,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.ink,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: _isVerifying
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Text(
                                'Verify & Update',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 44,
                      child: OutlinedButton(
                        onPressed:
                            (_resendSecondsRemaining > 0 ||
                                _isResending ||
                                _isVerifying)
                            ? null
                            : _handleResend,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.brand,
                          side: const BorderSide(color: AppColors.line),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: _isResending
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Text(
                                _resendSecondsRemaining > 0
                                    ? 'Resend OTP in ${_resendSecondsRemaining}s'
                                    : 'Resend OTP ($channelLabel)',
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: _isVerifying
                          ? null
                          : () => Navigator.of(context).pop(null),
                      child: const Text(
                        'Cancel & keep existing contact',
                        style: TextStyle(
                          fontSize: 13.5,
                          color: AppColors.muted,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
