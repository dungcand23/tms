import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'core/cache/cache_boxes.dart';
import 'core/config.dart';
import 'core/providers.dart';
import 'core/storage/local_db.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    AppConfig.validateOrThrow();

    await Hive.initFlutter();
    await CacheBoxes.ensureOpen();
    final db = await LocalDb.open();

    await Supabase.initialize(
      url: AppConfig.supabaseUrl,
      anonKey: AppConfig.supabaseAnonKey,
      authOptions: const FlutterAuthClientOptions(
        authFlowType: AuthFlowType.pkce,
      ),
    );

    // On web, explicitly exchange the PKCE code for a session if present.
    if (kIsWeb) {
      final uri = Uri.base;
      final code = uri.queryParameters['code'];
      debugPrint('[Auth] Uri.base: $uri');
      debugPrint('[Auth] code param: $code');
      debugPrint('[Auth] currentSession before exchange: ${Supabase.instance.client.auth.currentSession?.user.email}');
      if (code != null &&
          Supabase.instance.client.auth.currentSession == null) {
        try {
          await Supabase.instance.client.auth
              .exchangeCodeForSession(uri.toString());
          debugPrint('[Auth] exchangeCodeForSession success: ${Supabase.instance.client.auth.currentSession?.user.email}');
        } catch (e) {
          debugPrint('[Auth] exchangeCodeForSession ERROR: $e');
        }
      }
    }

    runApp(ProviderScope(
      overrides: [localDbProvider.overrideWithValue(db)],
      child: const WmsApp(),
    ));
  } catch (error) {
    runApp(_BootstrapFailureApp(message: error.toString()));
  }
}

class _BootstrapFailureApp extends StatelessWidget {
  final String message;

  const _BootstrapFailureApp({required this.message});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Card(
              margin: const EdgeInsets.all(24),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Startup configuration error',
                      style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Ứng dụng chưa thể khởi động vì thiếu biến môi trường bắt buộc. '
                      'Hãy truyền SUPABASE_URL và SUPABASE_ANON_KEY qua --dart-define.',
                    ),
                    const SizedBox(height: 12),
                    SelectableText(message),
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
