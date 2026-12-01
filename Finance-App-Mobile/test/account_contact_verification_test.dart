import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:finance_app_mobile/screens/contact_otp_verification_screen.dart';
import 'package:finance_app_mobile/screens/profile_screen.dart';
import 'package:finance_app_mobile/services/api_service.dart';
import 'package:finance_app_mobile/services/auth_service.dart';
import 'package:finance_app_mobile/services/profile_service.dart';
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

    test(
      'parseChallengeResponse returns challenge only on 202 verification_required',
      () {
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
      },
    );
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

    test(
      'shows only Phone for phone-registered accounts (even after linking Google)',
      () {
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
      },
    );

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
                              onVerify: ({required type, required code}) async {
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

  group('ProfileScreen contact visibility, OTP flow, and Google OAuth link', () {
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
        expect(find.text('Not linked'), findsOneWidget);
        expect(find.text('Link Google Account'), findsOneWidget);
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
        expect(find.text('Not linked'), findsOneWidget);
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
              profileUpdater: ({name, phone, location, currency, email}) async {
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

        expect(find.text('Got it'), findsOneWidget);
        await tester.tap(find.text('Got it'));
        await _pumpUi(tester);

        expect(
          find.widgetWithText(TextField, 'old@example.com'),
          findsOneWidget,
        );
        expect(find.widgetWithText(TextField, 'new@example.com'), findsNothing);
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
              profileUpdater: ({name, phone, location, currency, email}) async {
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
              contactOtpVerifier: ({required type, required code}) async {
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

        expect(find.text('Got it'), findsOneWidget);
        await tester.tap(find.text('Got it'));
        await _pumpUi(tester);

        expect(find.widgetWithText(TextField, '+62899999999'), findsOneWidget);
        expect(await AuthService.getUserPhone(), '+62899999999');
      },
    );

    testWidgets(
      'Link Google Account uses Google OAuth callback and syncs backend google_id',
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

        String? backendGoogleId;
        bool oauthCalled = false;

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
                    'nomor_telepon': '+6281234567890',
                    'nomor_telepon_verified_at': '2026-11-30T08:00:00Z',
                    'google_id': backendGoogleId,
                  },
                  'pending_contact_verifications': [],
                },
              ),
              googleLinker: () async {
                oauthCalled = true;
                backendGoogleId = 'google-sub-999';
                return const GoogleLinkResult(
                  success: true,
                  status: 'linked',
                  googleId: 'google-sub-999',
                  message: 'Akun Google berhasil ditautkan.',
                );
              },
            ),
          ),
        );
        await _pumpUi(tester);

        expect(find.text('Not linked'), findsOneWidget);
        final linkBtn = find.text('Link Google Account');
        expect(linkBtn, findsOneWidget);

        await tester.ensureVisible(linkBtn);
        await tester.pump();
        await tester.tap(linkBtn);
        await _pumpUi(tester);

        expect(oauthCalled, isTrue);
        expect(find.text('Got it'), findsOneWidget);
        await tester.tap(find.text('Got it'));
        await _pumpUi(tester);

        expect(find.text('Linked'), findsOneWidget);
        expect(find.text('Switch Google Account'), findsOneWidget);
        expect(find.text('Phone number'), findsOneWidget);
        expect(find.text('Email address'), findsNothing);
      },
    );
  });
}
