/// Konfigurasi build, diisi lewat `--dart-define-from-file=config/local.json`.
/// Hanya kunci publik (anon) yang boleh ada di sini; jangan pernah memasukkan service_role.
class Env {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
  static const googleWebClientId = String.fromEnvironment('GOOGLE_WEB_CLIENT_ID');

  static bool get isConfigured => supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;
}
