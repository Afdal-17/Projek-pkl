/// Konfigurasi URL dan Endpoint REST API Finance App
class ApiConfig {
  ApiConfig._();

  /// URL Tunggal API Backend Ngrok
  static const String baseUrl = 'https://sinuous-fame-jazz.ngrok-free.dev/api';

  /// Header khusus untuk bypass halaman konfirmasi ngrok free tier
  static const String ngrokHeaderKey = 'ngrok-skip-browser-warning';
  static const String ngrokHeaderValue = 'true';

  /// Web Client ID resmi Google OAuth Backend (Google Cloud Console)
  static const String googleServerClientId =
      '247859906027-4bcrj4ec74evugic0ccb6brl775s56ft.apps.googleusercontent.com';

  /// Android Client ID terdaftar di Google Cloud Console (Package Name + SHA-1 Keystore)
  static const String googleAndroidClientId =
      '247859906027-8lr73kuv5ptb66v1r8ol9n5aba78esim.apps.googleusercontent.com';

  // ─── Endpoints ───────────────────────────────────────────────
  // Autentikasi & Akun
  static const String loginEndpoint = '$baseUrl/login';
  static const String logoutEndpoint = '$baseUrl/logout';
  static const String registerEndpoint = '$baseUrl/register';
  static const String registerVerifyOtpEndpoint =
      '$baseUrl/register/verify-otp';
  static const String registerResendOtpEndpoint =
      '$baseUrl/register/resend-otp';
  static const String forgotPasswordEndpoint = '$baseUrl/forgot-password';
  static const String resetPasswordEndpoint = '$baseUrl/reset-password';
  static const String forgotPasswordPhoneEndpoint =
      '$baseUrl/forgot-password/phone';
  static const String forgotPasswordPhoneVerifyEndpoint =
      '$baseUrl/forgot-password/phone/verify';
  static const String resetPasswordPhoneEndpoint =
      '$baseUrl/reset-password/phone';
  static const String passwordEndpoint = '$baseUrl/password';
  static const String userEndpoint = '$baseUrl/user';
  static const String accountEndpoint = '$baseUrl/account';
  static const String accountContactVerificationsEndpoint =
      '$baseUrl/account/contact-verifications';
  static const String accountContactVerificationsResendEndpoint =
      '$baseUrl/account/contact-verifications/resend';
  static const String accountContactVerificationsVerifyEndpoint =
      '$baseUrl/account/contact-verifications/verify';
  static const String accountAvatarEndpoint = '$baseUrl/account/avatar';
  static const String googleAuthEndpoint = '$baseUrl/auth/google';
  static const String switchCurrencyEndpoint = '$baseUrl/account/currency';

  // Dashboard
  static const String dashboardSummaryEndpoint = '$baseUrl/dashboard/summary';

  // Dompet
  static const String dompetEndpoint = '$baseUrl/dompet';
  static String toggleTransferEndpoint(dynamic id) =>
      '$baseUrl/dompet/$id/toggle-transfer';
  static String manageDompetEndpoint(dynamic id) =>
      '$baseUrl/dompet/$id/manage';

  // Transfer Antar User
  static const String searchRecipientsEndpoint =
      '$baseUrl/transfer/recipients/search';
  static const String transferEndpoint = '$baseUrl/transfer';

  // Transaksi & Tabungan
  static const String transactionsEndpoint = '$baseUrl/transactions';
  static String transactionEndpoint(dynamic id) => '$baseUrl/transactions/$id';
  static const String savingEndpoint = '$baseUrl/saving';
  static String savingGoalEndpoint(dynamic id) => '$baseUrl/saving/$id';

  // Kategori Transaksi
  static const String categoriesEndpoint = '$baseUrl/categories';
  static String categoryEndpoint(dynamic id) => '$baseUrl/categories/$id';

  // Notifikasi
  static const String notificationsEndpoint = '$baseUrl/notifications';
  static String readNotificationEndpoint(dynamic id) =>
      '$baseUrl/notifications/$id/read';
  static const String readAllNotificationsEndpoint =
      '$baseUrl/notifications/read-all';

  // Kurs Mata Uang Real-time
  static const String currencyRatesEndpoint = '$baseUrl/currency/rates';

  // Admin Endpoints
  static const String adminDashboardEndpoint = '$baseUrl/admin/dashboard';
  static const String adminUsersEndpoint = '$baseUrl/admin/users';
  static const String adminVerifyUsersEndpoint = '$baseUrl/admin/verify-users';
  static String adminUserStatusEndpoint(dynamic id) =>
      '$baseUrl/admin/users/$id/status';
  static String adminUserBanEndpoint(dynamic id) =>
      '$baseUrl/admin/users/$id/ban';
  static String adminUserVerifyEndpoint(dynamic id) =>
      '$baseUrl/admin/users/$id/verify';
  static String adminUserManageEndpoint(dynamic id) =>
      '$baseUrl/admin/users/$id';

  /// Header standar untuk setiap request API
  static Map<String, String> get defaultHeaders => {
    'Content-Type': 'application/json',
    'Accept': 'application/json',
    ngrokHeaderKey: ngrokHeaderValue,
  };

  /// Header terotentikasi dengan Bearer Token
  static Map<String, String> authHeaders(String token) => {
    ...defaultHeaders,
    'Authorization': 'Bearer $token',
  };
}
