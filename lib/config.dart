/// إعدادات السيرفر — بتوصل من البناء عن طريق --dart-define
/// (المفاتيح مش مكتوبة في الكود، وبتتقرا من GitHub Secrets وقت البناء).
class BackendConfig {
  static const url = String.fromEnvironment('SUPABASE_URL');
  static const anonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  static bool get enabled => url.isNotEmpty && anonKey.isNotEmpty;

  /// مكان واحد لدالة التحقق من الرقم — لو اسم الدالة اتغير، بيتغير هنا بس.
  static const verifyPhonePath = '/functions/v1/verify-phone';
  static String get verifyPhoneUrl => '$url$verifyPhonePath';
}
