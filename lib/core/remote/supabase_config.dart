import 'dart:convert';

/// Persisted Supabase config (URL + anon key).
class SupabaseConfig {
  final String url;
  final String anonKey;

  const SupabaseConfig({required this.url, required this.anonKey});

  bool get isValid => url.trim().isNotEmpty && anonKey.trim().isNotEmpty;


  Map<String, dynamic> toJson() => {'url': url, 'anonKey': anonKey};

  factory SupabaseConfig.fromJson(Map<String, dynamic> json) {
    return SupabaseConfig(
      url: (json['url'] ?? '') as String,
      anonKey: (json['anonKey'] ?? '') as String,
    );
  }

  String encode() => jsonEncode(toJson());
  static SupabaseConfig decode(String s) => SupabaseConfig.fromJson(jsonDecode(s) as Map<String, dynamic>);
}
