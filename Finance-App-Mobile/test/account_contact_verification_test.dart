import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:finance_app_mobile/screens/contact_otp_verification_screen.dart';
import 'package:finance_app_mobile/screens/profile_screen.dart';
import 'package:finance_app_mobile/services/api_service.dart';
import 'package:finance_app_mobile/services/auth_service.dart';
import 'package:finance_app_mobile/services/profile_service.dart';
import 'package:finance_app_mobile/utils/feedback.dart';
import 'package:finance_app_mobile/widgets/account_contact_widgets.dart';

Future<void> _pumpUi(WidgetTester tester) async {
  for (int i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
  });

  group('ProfileService contact verification helpers', () {
    test('parsePendingVerifications parses valid backend pending entries', () {
      final parsed = ProfileService.parsePendingVerifications([
        {
          'type': 'email',
          'destination_masked': 'jo***@example.com',
          'expires_at': '2026-12-01T12:00:00Z',
        },
        {
          'type': 'phone',
          'destination_masked': '+62812****890',
          'expires_at': null,
        },
        'invalid-entry',
      ]);

      expect(parsed.length, 2);
      expect(parsed[0].isEmail, isTrue);
      expect(parsed[0].destinationMasked, 'jo***@example.com');
      expect(parsed[0].expiresAt, isNotNull);
      expect(parsed[1].isPhone, isTrue);
      expect(parsed[1].destinationMasked, '+62812****890');
      expect(parsed[1].expiresAt, isNull);
    });

    test('parseChallengeResponse returns challenge only on 202 verification_required', () {
      final challenge202 = ProfileService.parseChallengeResponse(
        ApiResponse(
          success: true,
          statusCode: 202,
          message: 'Verification code sent.',
          data: {
            'status': 'verification_required',
            'type': 'phone',
            'destination_masked': '+62812****999',
            'expires_in_minutes': 10,
          },
        ),
      );
      expect(challenge202, isNotNull);
      expect(challenge202!.isPhone, isTrue);
      expect(challenge202.destinationMasked, '+62812****999');
      expect(challenge202.expiresInMinutes, 10);

      final normal200 = ProfileService.parseChallengeResponse(
        ApiResponse(
          success: true,
          statusCode: 200,
          message: 'Profile updated.',
          data: {
            'user': {'nama': 'A'},
          },
        ),
      );
      expect(normal200, isNull);
    });

    test('ContactVerifyResult.fromResponse parses google_sign_in_replaced and defaults to false', () {
      final replacedTrue = ContactVerifyResult.fromResponse(
        ApiResponse(
          success: true,
          statusCode: 200,
          message: 'Email verified.',
          data: {
            'status': 'verified',
            'type': 'email',
            'google_sign_in_replaced': true,
            'contact': {
              'email': 'next@example.test',
              'email_verified_at': '2026-12-08T09:50:00Z',
            },
          },
        ),
        fallbackType: 'email',
      );
      expect(replacedTrue.verified, isTrue);
      expect(replacedTrue.googleSignInReplaced, isTrue);
      expect(replacedTrue.email, 'next@example.test');

      final omittedField = ContactVerifyResult.fromResponse(
        ApiResponse(
          success: true,
          statusCode: 200,
          message: 'Contact verified.',
          data: {
            'status': 'verified',
            'type': 'phone',
            'contact': {
              'nomor_telepon': '+6281234567890',
              'nomor_telepon_verified_at': '2026-12-08T09:50:00Z',
            },
          },
        ),
        fallbackType: 'phone',
      );
      expect(omittedField.verified, isTrue);
      expect(omittedField.googleSignInDisabled, isFalse);

      final explicitFalse = ContactVerifyResult.fromResponse(
        ApiResponse(
          success: true,
          statusCode: 200,
          message: 'Contact verified.',
          data: {
            'status': 'verified',
            'type': 'email',
            'google_sign_in_disabled': false,
            'contact': {
              'email': 'same@example.test',
              'email_verified_at': '2026-12-08T09:50:00Z',
            },
          },
        ),
        fallbackType: 'email',
      );
      expect(explicitFalse.googleSignInDisabled, isFalse);
    });
  });

  group('AccountContactVisibility rules', () {
    test('shows only Email for email and Google accounts without phone', () {
      expect(
        AccountContactVisibility.showEmailField(
          committedEmail: 'user@example.com',
          committedPhone: '',
          loginMethod: 'email',
        ),
        isTrue,
      );
      expect(
        AccountContactVisibility.showPhoneField(
          committedEmail: 'user@example.com',
          committedPhone: '',
          loginMethod: 'email',
        ),
        isFalse,
      );

      expect(
        AccountContactVisibility.showEmailField(
          committedEmail: 'user@gmail.com',
          committedPhone: '',
          loginMethod: 'google',
        ),
        isTrue,
      );
      expect(
        AccountContactVisibility.showPhoneField(
          committedEmail: 'user@gmail.com',
          committedPhone: '',
          loginMethod: 'google',
        ),
        isFalse,
      );
    });

    test('shows only Phone for phone-registered accounts (even after linking Google)', () {
      expect(
        AccountContactVisibility.showEmailField(
          committedEmail: '',
          committedPhone: '+628123456789',
          loginMethod: 'phone',
        ),
        isFalse,
      );
      expect(
        AccountContactVisibility.showPhoneField(
          committedEmail: '',
          committedPhone: '+628123456789',
          loginMethod: 'phone',
        ),
        isTrue,
      );

      expect(
        AccountContactVisibility.showEmailField(
          committedEmail: '',
          committedPhone: '+628123456789',
          loginMethod: 'google',
        ),
        isFalse,
      );
      expect(
        AccountContactVisibility.showPhoneField(
          committedEmail: '',
          committedPhone: '+628123456789',
          loginMethod: 'google',
        ),
        isTrue,
      );
    });

    test(
      'shows both Email and Phone when account already has both contacts',
      () {
        expect(
          AccountContactVisibility.showEmailField(
            committedEmail: 'user@example.com',
            committedPhone: '+628123456789',
            loginMethod: 'email',
          ),
          isTrue,
        );
        expect(
          AccountContactVisibility.showPhoneField(
            committedEmail: 'user@example.com',
            committedPhone: '+628123456789',
            loginMethod: 'email',
          ),
          isTrue,
        );
      },
    );
  });

  group('AuthService.updateStoredContact', () {
    test(
      'updates verified contact without wiping unrelated contact fields',
      () async {
        FlutterSecureStorage.setMockInitialValues(<String, String>{
          'auth_token': 'tok-1',
          'user_email': 'old@example.com',
          'user_phone': '+62811111111',
        });

        await AuthService.updateStoredContact(email: 'new@example.com');
        expect(await AuthService.getUserEmail(), 'new@example.com');
        expect(await AuthService.getUserPhone(), '+62811111111');
      },
    );
  });

  group('ContactOtpVerificationScreen widget behavior', () {
    testWidgets(
      'shows Email OTP instructions, verifies 6-digit code, and returns result',
      (tester) async {
        ContactVerifyResult? capturedResult;
        String? sentType;
        String? sentCode;

        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: ElevatedButton(
                  onPressed: () async {
                    capturedResult = await Navigator.of(context)
                        .push<ContactVerifyResult>(
                          MaterialPageRoute<ContactVerifyResult>(
                            builder: (_) => ContactOtpVerificationScreen(
                              type: 'email',
                              destinationMasked: 'ne***@example.com',
                              expiresInMinutes: 10,
                              onVerify:
                                  ({
                                    required type,
                                    required code,
                                    String? googleIdToken,
                                  }) async {
                                    sentType = type;
                                    sentCode = code;
                                    return ApiResponse(
                                      success: true,
                                      statusCode: 200,
                                      message: 'Email verified successfully.',
                                      data: {
                                        'status': 'verified',
                                        'type': 'email',
                                        'contact': {
                                          'email': 'new@example.com',
                                          'email_verified_at':
                                              '2026-12-01T10:00:00Z',
                                        },
                                      },
                                    );
                                  },
                            ),
                          ),
                        );
                  },
                  child: const Text('Open OTP'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open OTP'));
        await _pumpUi(tester);

        expect(find.text('Verify Email OTP'), findsOneWidget);
        expect(
          find.textContaining('sent via Email to ne***@example.com'),
          findsOneWidget,
        );

        await tester.enterText(find.byType(TextField), '481926');
        final verifyBtn = find.text('Verify & Update');
        await tester.ensureVisible(verifyBtn);
        await tester.pump();
        await tester.tap(verifyBtn);
        await _pumpUi(tester);

        expect(sentType, 'email');
        expect(sentCode, '481926');
        expect(capturedResult, isNotNull);
        expect(capturedResult!.verified, isTrue);
        expect(capturedResult!.email, 'new@example.com');
        expect(capturedResult!.emailVerifiedAt, '2026-12-01T10:00:00Z');
      },
    );

    testWidgets(
      'shows WhatsApp OTP instructions and returns null when canceled',
      (tester) async {
        ContactVerifyResult? capturedResult = const ContactVerifyResult(
          verified: true,
          type: 'phone',
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: ElevatedButton(
                  onPressed: () async {
                    capturedResult = await Navigator.of(context)
                        .push<ContactVerifyResult>(
                          MaterialPageRoute<ContactVerifyResult>(
                            builder: (_) => const ContactOtpVerificationScreen(
                              type: 'phone',
                              destinationMasked: '+62812****890',
                              expiresInMinutes: 10,
                            ),
                          ),
                        );
                  },
                  child: const Text('Open Phone OTP'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open Phone OTP'));
        await _pumpUi(tester);

        expect(find.text('Verify WhatsApp OTP'), findsOneWidget);
        expect(
          find.textContaining('sent via WhatsApp to +62812****890'),
          findsOneWidget,
        );

        final cancelBtn = find.text('Cancel & keep existing contact');
        await tester.ensureVisible(cancelBtn);
        await tester.pump();
        await tester.tap(cancelBtn);
        await _pumpUi(tester);

        expect(capturedResult, isNull);
      },
    );
  });

  group(
    'ProfileScreen contact visibility, OTP flow, and Google OAuth link',
    () {
      testWidgets(
        'email user sees ONLY Email column with real Unverified & Not linked states',
        (tester) async {
          tester.view.physicalSize = const Size(800, 1600);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);

          FlutterSecureStorage.setMockInitialValues(<String, String>{
            'auth_token': 'tok-email',
            'user_email': 'alice@example.com',
            'user_name': 'Alice',
            'login_method': 'email',
          });

          await tester.pumpWidget(
            MaterialApp(
              home: ProfileScreen(
                onLogout: () {},
                initialLoginMethod: 'email',
                profileLoader: () async => ApiResponse(
                  success: true,
                  statusCode: 200,
                  data: {
                    'user': {
                      'nama': 'Alice',
                      'email': 'alice@example.com',
                      'email_verified_at': null,
                      'nomor_telepon': null,
                      'nomor_telepon_verified_at': null,
                      'google_id': null,
                    },
                    'pending_contact_verifications': [],
                  },
                ),
              ),
            ),
          );
          await _pumpUi(tester);

          expect(find.text('Email address'), findsAtLeastNWidgets(1));
          expect(find.text('Phone number'), findsNothing);
          expect(find.text('Unverified'), findsOneWidget);
          expect(find.text('Verify email'), findsOneWidget);
          expect(find.text('Verified'), findsNothing);
          expect(find.text('Link Google Account'), findsNothing);
          expect(find.text('Switch Google Account'), findsNothing);
        },
      );

      testWidgets(
        'phone user sees ONLY Phone column and Verified status from backend',
        (tester) async {
          tester.view.physicalSize = const Size(800, 1600);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);

          FlutterSecureStorage.setMockInitialValues(<String, String>{
            'auth_token': 'tok-phone',
            'user_phone': '+6281234567890',
            'user_name': 'Budi',
            'login_method': 'phone',
          });

          await tester.pumpWidget(
            MaterialApp(
              home: ProfileScreen(
                onLogout: () {},
                initialLoginMethod: 'phone',
                profileLoader: () async => ApiResponse(
                  success: true,
                  statusCode: 200,
                  data: {
                    'user': {
                      'nama': 'Budi',
                      'email': null,
                      'email_verified_at': null,
                      'nomor_telepon': '+6281234567890',
                      'nomor_telepon_verified_at': '2026-11-30T08:00:00Z',
                      'google_id': null,
                    },
                    'pending_contact_verifications': [],
                  },
                ),
              ),
            ),
          );
          await _pumpUi(tester);

          expect(find.text('Email address'), findsNothing);
          expect(find.text('Phone number'), findsOneWidget);
          expect(find.text('Verified'), findsOneWidget);
          expect(find.text('Link Google Account'), findsNothing);
        },
      );

      testWidgets(
        'saving changed email opens Email OTP and keeps old email if canceled',
        (tester) async {
          tester.view.physicalSize = const Size(800, 1600);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);

          FlutterSecureStorage.setMockInitialValues(<String, String>{
            'auth_token': 'tok-email',
            'user_email': 'old@example.com',
            'user_name': 'Alice',
            'login_method': 'email',
          });

          String? sentEmail;

          await tester.pumpWidget(
            MaterialApp(
              home: ProfileScreen(
                onLogout: () {},
                initialLoginMethod: 'email',
                profileLoader: () async => ApiResponse(
                  success: true,
                  statusCode: 200,
                  data: {
                    'user': {
                      'nama': 'Alice',
                      'email': 'old@example.com',
                      'email_verified_at': '2026-11-29T10:00:00Z',
                      'nomor_telepon': null,
                      'google_id': null,
                    },
                    'pending_contact_verifications': [],
                  },
                ),
                profileUpdater:
                    ({name, phone, location, currency, email}) async {
                      sentEmail = email;
                      return ApiResponse(
                        success: true,
                        statusCode: 202,
                        message: 'Kode verifikasi telah dikirim.',
                        data: {
                          'status': 'verification_required',
                          'type': 'email',
                          'destination_masked': 'ne***@example.com',
                          'expires_in_minutes': 10,
                        },
                      );
                    },
              ),
            ),
          );
          await _pumpUi(tester);

          await tester.enterText(
            find.widgetWithText(TextField, 'old@example.com'),
            'new@example.com',
          );
          final saveBtn = find.text('Save changes');
          await tester.ensureVisible(saveBtn);
          await tester.pump();
          await tester.tap(saveBtn);
          await _pumpUi(tester);

          expect(sentEmail, 'new@example.com');
          expect(find.text('Verify Email OTP'), findsOneWidget);
          expect(
            find.textContaining('sent via Email to ne***@example.com'),
            findsOneWidget,
          );

          final cancelBtn = find.text('Cancel & keep existing contact');
          await tester.ensureVisible(cancelBtn);
          await tester.pump();
          await tester.tap(cancelBtn);
          await _pumpUi(tester);
          await tester.pump(const Duration(milliseconds: 500));

          expect(find.byType(SnackBar), findsAtLeastNWidgets(1));
          expect(
            find.text(
              'Verification was canceled. Your existing contact remains unchanged.',
            ),
            findsAtLeastNWidgets(1),
          );

          expect(
            find.widgetWithText(TextField, 'old@example.com'),
            findsOneWidget,
          );
          expect(
            find.widgetWithText(TextField, 'new@example.com'),
            findsNothing,
          );
        },
      );

      testWidgets(
        'saving changed phone verifies via WhatsApp OTP and commits new phone only after 200',
        (tester) async {
          tester.view.physicalSize = const Size(800, 1600);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);

          FlutterSecureStorage.setMockInitialValues(<String, String>{
            'auth_token': 'tok-phone',
            'user_phone': '+62811111111',
            'user_name': 'Budi',
            'login_method': 'phone',
          });

          String backendPhone = '+62811111111';

          await tester.pumpWidget(
            MaterialApp(
              home: ProfileScreen(
                onLogout: () {},
                initialLoginMethod: 'phone',
                profileLoader: () async => ApiResponse(
                  success: true,
                  statusCode: 200,
                  data: {
                    'user': {
                      'nama': 'Budi',
                      'email': null,
                      'nomor_telepon': backendPhone,
                      'nomor_telepon_verified_at': '2026-11-30T08:00:00Z',
                      'google_id': null,
                    },
                    'pending_contact_verifications': [],
                  },
                ),
                profileUpdater:
                    ({name, phone, location, currency, email}) async {
                      expect(email, isNull);
                      expect(phone, '+62899999999');
                      return ApiResponse(
                        success: true,
                        statusCode: 202,
                        message: 'OTP WhatsApp dikirim.',
                        data: {
                          'status': 'verification_required',
                          'type': 'phone',
                          'destination_masked': '+62899****999',
                          'expires_in_minutes': 10,
                        },
                      );
                    },
                contactOtpVerifier:
                    ({
                      required type,
                      required code,
                      String? googleIdToken,
                    }) async {
                      expect(type, 'phone');
                      expect(code, '123456');
                      backendPhone = '+62899999999';
                      return ApiResponse(
                        success: true,
                        statusCode: 200,
                        message: 'Kontak berhasil diverifikasi.',
                        data: {
                          'status': 'verified',
                          'type': 'phone',
                          'contact': {
                            'nomor_telepon': '+62899999999',
                            'nomor_telepon_verified_at': '2026-12-01T10:30:00Z',
                          },
                        },
                      );
                    },
              ),
            ),
          );
          await _pumpUi(tester);

          await tester.enterText(
            find.widgetWithText(TextField, '+62811111111'),
            '+62899999999',
          );
          final saveBtn = find.text('Save changes');
          await tester.ensureVisible(saveBtn);
          await tester.pump();
          await tester.tap(saveBtn);
          await _pumpUi(tester);

          expect(find.text('Verify WhatsApp OTP'), findsOneWidget);
          await tester.enterText(
            find.descendant(
              of: find.byType(ContactOtpVerificationScreen),
              matching: find.byType(TextField),
            ),
            '123456',
          );
          final verifyBtn = find.text('Verify & Update');
          await tester.ensureVisible(verifyBtn);
          await tester.pump();
          await tester.tap(verifyBtn);
          await _pumpUi(tester);
          await tester.pump(const Duration(milliseconds: 500));

          expect(find.byType(SnackBar), findsAtLeastNWidgets(1));
          expect(
            find.text('Kontak berhasil diverifikasi.'),
            findsAtLeastNWidgets(1),
          );

          expect(
            find.widgetWithText(TextField, '+62899999999'),
            findsOneWidget,
          );
          expect(await AuthService.getUserPhone(), '+62899999999');
          expect(find.byType(GoogleSignInDisabledNotice), findsNothing);
        },
      );

      testWidgets(
        'Google account email change sends google_id_token, keeps Google login status, and does not open ForgotPasswordScreen',
        (tester) async {
          tester.view.physicalSize = const Size(800, 1600);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);

          FlutterSecureStorage.setMockInitialValues(<String, String>{
            'auth_token': 'tok-google',
            'user_email': 'old-google@gmail.com',
            'user_name': 'Gina',
            'login_method': 'google',
          });

          String backendEmail = 'old-google@gmail.com';
          String? backendGoogleId = 'google-sub-123';
          String? capturedGoogleIdToken;
          String? capturedExpectedEmail;
          bool verifierCalled = false;

          await tester.pumpWidget(
            MaterialApp(
              home: ProfileScreen(
                onLogout: () {},
                initialLoginMethod: 'google',
                profileLoader: () async => ApiResponse(
                  success: true,
                  statusCode: 200,
                  data: {
                    'user': {
                      'nama': 'Gina',
                      'email': backendEmail,
                      'email_verified_at': '2026-12-01T08:00:00Z',
                      'nomor_telepon': null,
                      'google_id': backendGoogleId,
                    },
                    'pending_contact_verifications': [],
                  },
                ),
                profileUpdater:
                    ({name, phone, location, currency, email}) async {
                      expect(email, 'new-google@gmail.com');
                      return ApiResponse(
                        success: true,
                        statusCode: 202,
                        message: 'Kode verifikasi telah dikirim.',
                        data: {
                          'status': 'verification_required',
                          'type': 'email',
                          'destination_masked': 'ne***@gmail.com',
                          'expires_in_minutes': 10,
                        },
                      );
                    },
                googleIdTokenPicker: ({String? expectedEmail}) async {
                  capturedExpectedEmail = expectedEmail;
                  return const GoogleContactTokenResult(
                    success: true,
                    idToken: 'new-google-id-token-456',
                    email: 'new-google@gmail.com',
                  );
                },
                contactOtpVerifier:
                    ({
                      required type,
                      required code,
                      String? googleIdToken,
                    }) async {
                      verifierCalled = true;
                      expect(type, 'email');
                      expect(code, '654321');
                      capturedGoogleIdToken = googleIdToken;
                      backendEmail = 'new-google@gmail.com';
                      backendGoogleId = 'google-sub-456';
                      return ApiResponse(
                        success: true,
                        statusCode: 200,
                        message: 'Email berhasil diverifikasi dan login Google diperbarui ke akun Google baru.',
                        data: {
                          'status': 'verified',
                          'type': 'email',
                          'google_sign_in_replaced': true,
                          'google_sign_in_disabled': false,
                          'contact': {
                            'email': 'new-google@gmail.com',
                            'email_verified_at': '2026-12-08T10:00:00Z',
                          },
                        },
                      );
                    },
              ),
            ),
          );
          await _pumpUi(tester);

          await tester.enterText(
            find.widgetWithText(TextField, 'old-google@gmail.com'),
            'new-google@gmail.com',
          );
          final saveBtn = find.text('Save changes');
          await tester.ensureVisible(saveBtn);
          await tester.pump();
          await tester.tap(saveBtn);
          await _pumpUi(tester);

          expect(find.text('Verify Email OTP'), findsOneWidget);
          await tester.enterText(
            find.descendant(
              of: find.byType(ContactOtpVerificationScreen),
              matching: find.byType(TextField),
            ),
            '654321',
          );
          final verifyBtn = find.text('Verify & Update');
          await tester.ensureVisible(verifyBtn);
          await tester.pump();
          await tester.tap(verifyBtn);
          await _pumpUi(tester);
          await tester.pump(const Duration(milliseconds: 500));

          expect(capturedExpectedEmail, 'new-google@gmail.com');
          expect(verifierCalled, isTrue);
          expect(capturedGoogleIdToken, 'new-google-id-token-456');
          expect(await AuthService.getUserEmail(), 'new-google@gmail.com');
          expect(await AuthService.getLoginMethod(), 'google');
          expect(await AuthService.isGoogleUser(), isTrue);
          expect(find.byType(GoogleSignInDisabledNotice), findsNothing);
        },
      );

      testWidgets(
        'Google account email change with mismatched Google email shows error and does not call verifier',
        (tester) async {
          tester.view.physicalSize = const Size(800, 1600);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);

          FlutterSecureStorage.setMockInitialValues(<String, String>{
            'auth_token': 'tok-google',
            'user_email': 'old-google@gmail.com',
            'user_name': 'Gina',
            'login_method': 'google',
          });

          bool verifierCalled = false;

          await tester.pumpWidget(
            MaterialApp(
              home: ProfileScreen(
                onLogout: () {},
                initialLoginMethod: 'google',
                profileLoader: () async => ApiResponse(
                  success: true,
                  statusCode: 200,
                  data: {
                    'user': {
                      'nama': 'Gina',
                      'email': 'old-google@gmail.com',
                      'email_verified_at': '2026-12-01T08:00:00Z',
                      'nomor_telepon': null,
                      'google_id': 'google-sub-123',
                    },
                    'pending_contact_verifications': [],
                  },
                ),
                profileUpdater:
                    ({name, phone, location, currency, email}) async {
                      return ApiResponse(
                        success: true,
                        statusCode: 202,
                        message: 'Kode verifikasi telah dikirim.',
                        data: {
                          'status': 'verification_required',
                          'type': 'email',
                          'destination_masked': 'ne***@gmail.com',
                          'expires_in_minutes': 10,
                        },
                      );
                    },
                googleIdTokenPicker: ({String? expectedEmail}) async {
                  return const GoogleContactTokenResult(
                    success: false,
                    message: 'Selected Google account (other@gmail.com) must match your new email (new-google@gmail.com).',
                  );
                },
                contactOtpVerifier:
                    ({
                      required type,
                      required code,
                      String? googleIdToken,
                    }) async {
                      verifierCalled = true;
                      return ApiResponse(success: true, statusCode: 200);
                    },
              ),
            ),
          );
          await _pumpUi(tester);

          await tester.enterText(
            find.widgetWithText(TextField, 'old-google@gmail.com'),
            'new-google@gmail.com',
          );
          final saveBtn = find.text('Save changes');
          await tester.ensureVisible(saveBtn);
          await tester.pump();
          await tester.tap(saveBtn);
          await _pumpUi(tester);

          await tester.enterText(
            find.descendant(
              of: find.byType(ContactOtpVerificationScreen),
              matching: find.byType(TextField),
            ),
            '654321',
          );
          final verifyBtn = find.text('Verify & Update');
          await tester.ensureVisible(verifyBtn);
          await tester.pump();
          await tester.tap(verifyBtn);
          await _pumpUi(tester);

          expect(verifierCalled, isFalse);
          expect(
            find.textContaining('must match your new email'),
            findsOneWidget,
          );
          expect(find.byType(ContactOtpVerificationScreen), findsOneWidget);
        },
      );

      testWidgets(
        'Finance-password account email change uses OTP only without google_id_token',
        (tester) async {
          tester.view.physicalSize = const Size(800, 1600);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);

          FlutterSecureStorage.setMockInitialValues(<String, String>{
            'auth_token': 'tok-email',
            'user_email': 'old-user@example.com',
            'user_name': 'Budi',
            'login_method': 'email',
          });

          String backendEmail = 'old-user@example.com';
          String? capturedGoogleIdToken = 'sentinel';

          await tester.pumpWidget(
            MaterialApp(
              home: ProfileScreen(
                onLogout: () {},
                initialLoginMethod: 'email',
                profileLoader: () async => ApiResponse(
                  success: true,
                  statusCode: 200,
                  data: {
                    'user': {
                      'nama': 'Budi',
                      'email': backendEmail,
                      'email_verified_at': '2026-12-01T08:00:00Z',
                      'nomor_telepon': null,
                      'google_id': null,
                    },
                    'pending_contact_verifications': [],
                  },
                ),
                profileUpdater:
                    ({name, phone, location, currency, email}) async {
                      return ApiResponse(
                        success: true,
                        statusCode: 202,
                        message: 'Kode verifikasi telah dikirim.',
                        data: {
                          'status': 'verification_required',
                          'type': 'email',
                          'destination_masked': 'ne***@example.com',
                          'expires_in_minutes': 10,
                        },
                      );
                    },
                contactOtpVerifier:
                    ({
                      required type,
                      required code,
                      String? googleIdToken,
                    }) async {
                      capturedGoogleIdToken = googleIdToken;
                      backendEmail = 'new-user@example.com';
                      return ApiResponse(
                        success: true,
                        statusCode: 200,
                        message: 'Email berhasil diverifikasi.',
                        data: {
                          'status': 'verified',
                          'type': 'email',
                          'contact': {
                            'email': 'new-user@example.com',
                            'email_verified_at': '2026-12-08T10:00:00Z',
                          },
                        },
                      );
                    },
              ),
            ),
          );
          await _pumpUi(tester);

          await tester.enterText(
            find.widgetWithText(TextField, 'old-user@example.com'),
            'new-user@example.com',
          );
          final saveBtn = find.text('Save changes');
          await tester.ensureVisible(saveBtn);
          await tester.pump();
          await tester.tap(saveBtn);
          await _pumpUi(tester);

          await tester.enterText(
            find.descendant(
              of: find.byType(ContactOtpVerificationScreen),
              matching: find.byType(TextField),
            ),
            '112233',
          );
          final verifyBtn = find.text('Verify & Update');
          await tester.ensureVisible(verifyBtn);
          await tester.pump();
          await tester.tap(verifyBtn);
          await _pumpUi(tester);
          await tester.pump(const Duration(milliseconds: 500));

          expect(capturedGoogleIdToken, isNull);
          expect(await AuthService.getUserEmail(), 'new-user@example.com');
          expect(await AuthService.getLoginMethod(), 'email');
        },
      );

      testWidgets(
        'resuming pending email OTP from banner uses pending target email instead of old email',
        (tester) async {
          tester.view.physicalSize = const Size(800, 1600);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);

          FlutterSecureStorage.setMockInitialValues(<String, String>{
            'auth_token': 'tok-google',
            'user_email': 'old-google@gmail.com',
            'user_name': 'Gina',
            'login_method': 'google',
          });

          String backendEmail = 'old-google@gmail.com';
          String? capturedExpectedEmail;
          String? capturedGoogleIdToken;

          await tester.pumpWidget(
            MaterialApp(
              home: ProfileScreen(
                onLogout: () {},
                initialLoginMethod: 'google',
                profileLoader: () async => ApiResponse(
                  success: true,
                  statusCode: 200,
                  data: {
                    'user': {
                      'nama': 'Gina',
                      'email': backendEmail,
                      'email_verified_at': '2026-12-01T08:00:00Z',
                      'nomor_telepon': null,
                      'google_id': 'google-sub-123',
                    },
                    'pending_contact_verifications': [
                      {
                        'type': 'email',
                        'destination_masked': 'ne***@gmail.com',
                        'target_value': 'new-google@gmail.com',
                        'expires_at': '2026-12-10T13:00:00Z',
                      },
                    ],
                  },
                ),
                googleIdTokenPicker: ({String? expectedEmail}) async {
                  capturedExpectedEmail = expectedEmail;
                  return const GoogleContactTokenResult(
                    success: true,
                    idToken: 'new-google-id-token-789',
                    email: 'new-google@gmail.com',
                  );
                },
                contactOtpVerifier:
                    ({
                      required type,
                      required code,
                      String? googleIdToken,
                    }) async {
                      capturedGoogleIdToken = googleIdToken;
                      backendEmail = 'new-google@gmail.com';
                      return ApiResponse(
                        success: true,
                        statusCode: 200,
                        message: 'Email berhasil diverifikasi dan login Google diperbarui ke akun Google baru.',
                        data: {
                          'status': 'verified',
                          'type': 'email',
                          'google_sign_in_replaced': true,
                          'google_sign_in_disabled': false,
                          'contact': {
                            'email': 'new-google@gmail.com',
                            'email_verified_at': '2026-12-10T12:40:00Z',
                          },
                        },
                      );
                    },
              ),
            ),
          );
          await _pumpUi(tester);

          final enterOtpBtn = find.text('Enter OTP');
          await tester.ensureVisible(enterOtpBtn);
          await tester.pump();
          await tester.tap(enterOtpBtn);
          await _pumpUi(tester);

          expect(find.text('Verify Email OTP'), findsOneWidget);
          await tester.enterText(
            find.descendant(
              of: find.byType(ContactOtpVerificationScreen),
              matching: find.byType(TextField),
            ),
            '654321',
          );
          final verifyBtn = find.text('Verify & Update');
          await tester.ensureVisible(verifyBtn);
          await tester.pump();
          await tester.tap(verifyBtn);
          await _pumpUi(tester);
          await tester.pump(const Duration(milliseconds: 500));

          expect(capturedExpectedEmail, 'new-google@gmail.com');
          expect(capturedGoogleIdToken, 'new-google-id-token-789');
          expect(await AuthService.getUserEmail(), 'new-google@gmail.com');
          expect(await AuthService.isGoogleUser(), isTrue);
        },
      );

      testWidgets(
        'reverifying same email on Google account keeps Google Sign-In enabled',
        (tester) async {
          tester.view.physicalSize = const Size(800, 1600);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);

          FlutterSecureStorage.setMockInitialValues(<String, String>{
            'auth_token': 'tok-google-same',
            'user_email': 'gina@gmail.com',
            'user_name': 'Gina',
            'login_method': 'google',
          });

          await tester.pumpWidget(
            MaterialApp(
              home: ProfileScreen(
                onLogout: () {},
                initialLoginMethod: 'google',
                profileLoader: () async => ApiResponse(
                  success: true,
                  statusCode: 200,
                  data: {
                    'user': {
                      'nama': 'Gina',
                      'email': 'gina@gmail.com',
                      'email_verified_at': null,
                      'nomor_telepon': null,
                      'google_id': 'google-sub-123',
                    },
                    'pending_contact_verifications': [],
                  },
                ),
                contactVerificationRequester: ({required type, value}) async {
                  return ApiResponse(
                    success: true,
                    statusCode: 202,
                    message: 'Kode verifikasi telah dikirim.',
                    data: {
                      'status': 'verification_required',
                      'type': 'email',
                      'destination_masked': 'gi***@gmail.com',
                      'expires_in_minutes': 10,
                    },
                  );
                },
                contactOtpVerifier:
                    ({
                      required type,
                      required code,
                      String? googleIdToken,
                    }) async {
                      return ApiResponse(
                        success: true,
                        statusCode: 200,
                        message: 'Kontak berhasil diverifikasi.',
                        data: {
                          'status': 'verified',
                          'type': 'email',
                          'google_sign_in_disabled': false,
                          'contact': {
                            'email': 'gina@gmail.com',
                            'email_verified_at': '2026-12-08T10:00:00Z',
                          },
                        },
                      );
                    },
              ),
            ),
          );
          await _pumpUi(tester);

          await tester.tap(find.text('Verify email'));
          await _pumpUi(tester);

          await tester.enterText(
            find.descendant(
              of: find.byType(ContactOtpVerificationScreen),
              matching: find.byType(TextField),
            ),
            '111222',
          );
          final verifyBtn = find.text('Verify & Update');
          await tester.ensureVisible(verifyBtn);
          await tester.pump();
          await tester.tap(verifyBtn);
          await _pumpUi(tester);

          expect(await AuthService.getLoginMethod(), 'google');
          expect(await AuthService.isGoogleUser(), isTrue);
          expect(find.byType(GoogleSignInDisabledNotice), findsNothing);
        },
      );
    },
  );

  group('showAppPopup SnackBar feedback', () {
    testWidgets(
      'displays bottom floating SnackBar and auto-dismisses after duration',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: ElevatedButton(
                  onPressed: () {
                    showAppPopup(
                      context,
                      'Saved successfully.',
                      type: PopupType.success,
                    );
                  },
                  child: const Text('Trigger'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Trigger'));
        await tester.pumpAndSettle();

        expect(find.byType(Dialog), findsNothing);
        expect(find.byType(SnackBar), findsOneWidget);
        expect(find.text('Saved successfully.'), findsOneWidget);

        await tester.pump(const Duration(seconds: 4));
        await tester.pumpAndSettle();

        expect(find.byType(SnackBar), findsNothing);
      },
    );
  });
}
