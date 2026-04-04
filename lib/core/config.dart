// Build-time configuration.
//
// Example:
// flutter run \
//   --dart-define=SUPABASE_URL=https://project.supabase.co \
//   --dart-define=SUPABASE_ANON_KEY=xxx \
//   --dart-define=APP_ENV=staging
class AppConfig {
  static const appName = 'WMS Pro Next';
  static const appEnv = String.fromEnvironment('APP_ENV', defaultValue: 'dev');

  static const supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://YOUR_PROJECT.supabase.co',
  );

  static const supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: 'YOUR_ANON_KEY',
  );

  static const attachmentsBucket = 'wms_attachments';

  /// Short TTL reduces accidental sharing risk when operators copy signed URLs.
  static const attachmentSignedUrlTtlSeconds = int.fromEnvironment(
    'ATTACHMENT_SIGNED_URL_TTL_SECONDS',
    defaultValue: 300,
  );

  static bool get isProduction => appEnv.toLowerCase() == 'prod';

  static bool get hasValidSupabaseConfig {
    final url = supabaseUrl.trim();
    final key = supabaseAnonKey.trim();
    final invalidUrl =
        url.isEmpty || url.contains('YOUR_PROJECT') || !url.startsWith('https://');
    final invalidKey = key.isEmpty || key == 'YOUR_ANON_KEY';
    return !invalidUrl && !invalidKey;
  }

  static void validateOrThrow() {
    if (hasValidSupabaseConfig) return;
    throw StateError(
      'Missing SUPABASE_URL / SUPABASE_ANON_KEY. '
      'Pass them with --dart-define before running this build.',
    );
  }
}
