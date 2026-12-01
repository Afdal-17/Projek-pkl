import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:finance_app_mobile/screens/login_screen.dart';
import 'package:finance_app_mobile/screens/otp_verification_screen.dart';
import 'package:finance_app_mobile/screens/profile_screen.dart';
import 'package:finance_app_mobile/services/auth_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AuthService Google vs Local Account & Password Rules', () {
    setUp(() {
      FlutterSecureStorage.setMockInitialValues(<String, String>{});
    });

    test('validatePasswordStrength mengikuti aturan backend min 8 huruf + angka', () {
      expect(AuthService.validatePasswordStrength('short1'), isNotNull);
      expect(AuthService.validatePasswordStrength('onlyletters'), isNotNull);
      expect(AuthService.validatePasswordStrength('12345678'), isNotNull);
      expect(AuthService.validatePasswordStrength('Password123'), isNull);
    });

    test('syncGoogleUserFromProfile menandai akun dengan google_id sebagai Google user', () async {
      final isGoogle = await AuthService.syncGoogleUserFromProfile({
        'id_user': 10,
        'email': 'google.user@gmail.com',
        'google_id': '109876543210987654321',
      });

      expect(isGoogle, isTrue);
      expect(await AuthService.isGoogleUser(), isTrue);
      expect(await AuthService.getLoginMethod(), 'google');
    });

    test('syncGoogleUserFromProfile mengembalikan false untuk akun register manual (google_id null)', () async {
      FlutterSecureStorage.setMockInitialValues(<String, String>{
        'login_method': 'google',
      });

      final isGoogle = await AuthService.syncGoogleUserFromProfile({
        'id_user': 11,
        'email': 'local.user@gmail.com',
        'google_id': null,
      });

      expect(isGoogle, isFalse);
      expect(await AuthService.isGoogleUser(), isFalse);
      expect(await AuthService.getLoginMethod(), 'email');
    });

    test('syncGoogleUserFromProfile fallback ke storage lokal jika key google_id tidak ada', () async {
      FlutterSecureStorage.setMockInitialValues(<String, String>{
        'login_method': 'google',
      });

      expect(await AuthService.syncGoogleUserFromProfile({'id_user': 12}), isTrue);

      FlutterSecureStorage.setMockInitialValues(<String, String>{
        'login_method': 'email',
      });

      expect(await AuthService.syncGoogleUserFromProfile({'id_user': 13}), isFalse);
    });
  });

  group('ProfileScreen Security / Change Password visibility', () {
    testWidgets('menyembunyikan tab Security dan Change Password untuk user Google', (tester) async {
      FlutterSecureStorage.setMockInitialValues(<String, String>{
        'auth_token': 'dummy-google-token',
        'user_email': 'google.user@gmail.com',
        'user_name': 'Google User',
        'login_method': 'google',
      });

      await tester.pumpWidget(
        MaterialApp(
          home: ProfileScreen(onLogout: () {}),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Security'), findsNothing);
      expect(find.text('Security / Change Password'), findsNothing);
      expect(find.text('Update Password'), findsNothing);
      expect(find.text('Manage your profile and finance preferences.'), findsOneWidget);
    });

    testWidgets('menampilkan tab Security dan Change Password untuk user register email', (tester) async {
      FlutterSecureStorage.setMockInitialValues(<String, String>{
        'auth_token': 'dummy-email-token',
        'user_email': 'registered@gmail.com',
        'user_name': 'Registered User',
        'login_method': 'email',
      });

      await tester.pumpWidget(
        MaterialApp(
          home: ProfileScreen(onLogout: () {}),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Security'), findsOneWidget);
      await tester.tap(find.text('Security'));
      await tester.pump();

      expect(find.text('Security / Change Password'), findsOneWidget);
      expect(find.text('Update Password'), findsOneWidget);
    });
  });

  group('Google 404 redirect to Sign Up & OTP 503 recovery UI', () {
    testWidgets('RegisterScreen menampilkan pesan arahan Sign Up saat redirect dari Login Google 404', (tester) async {
      const redirectMsg =
          'No account found for fresh.google@gmail.com. Please sign up first using the form below or tap "Sign up with Google".';

      await tester.pumpWidget(
        MaterialApp(
          home: RegisterScreen(
            initialName: 'Fresh User',
            initialEmail: 'fresh.google@gmail.com',
            initialInfoMessage: redirectMsg,
            onRegisterSuccess: () {},
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Create an account'), findsOneWidget);
      expect(find.text(redirectMsg), findsOneWidget);
      expect(find.text('Sign up with Google'), findsOneWidget);
    });

    testWidgets('OtpVerificationScreen mendukung resend langsung saat 503 gagal kirim OTP', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: OtpVerificationScreen(
            userId: 99,
            targetEmail: 'fresh.google@gmail.com',
            isWhatsApp: false,
            initialErrorMessage:
                'Account created, but verification code failed to send. Please request a new code.',
            canResendImmediately: true,
            onVerificationSuccess: () {},
          ),
        ),
      );
      await tester.pump();

      expect(
        find.text(
          'Account created, but verification code failed to send. Please request a new code.',
        ),
        findsOneWidget,
      );
      expect(find.text("Didn't get the code? Resend"), findsOneWidget);
      expect(find.text('Wrong email? Change email'), findsOneWidget);
    });
  });
}
