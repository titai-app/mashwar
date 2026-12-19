/// إعدادات السيرفر — بتوصل من البناء عن طريق --dart-define
/// (المفاتيح مش مكتوبة في الكود، وبتتقرا من GitHub Secrets وقت البناء).
class BackendConfig {
  static const url = String.fromEnvironment('SUPABASE_URL');
  static const anonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  static bool get enabled => url.isNotEmpty && anonKey.isNotEmpty;
}
