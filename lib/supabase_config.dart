/// Supabase bağlantı bilgileri.
///
/// Derlerken şöyle verilebilir:
///   flutter run --dart-define=SUPABASE_URL=https://xxxx.supabase.co --dart-define=SUPABASE_ANON_KEY=...
/// ya da aşağıdaki varsayılan değerler doldurulabilir.
/// "anon" anahtar herkese açık olacak şekilde tasarlanmıştır; gizli API
/// anahtarları (Gemini, Groq) ASLA buraya yazılmaz.
class SupabaseConfig {
  SupabaseConfig._();

  static const String url = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://oplvaaiuwbwpaglftodb.supabase.co',
  );

  static const String anonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: 'sb_publishable_JezwNQABp8Ptai_-eeGK1g_CHzf4HlC',
  );

  static bool get isConfigured => url.isNotEmpty && anonKey.isNotEmpty;
}
