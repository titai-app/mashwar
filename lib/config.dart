/// إعدادات السيرفر — بتوصل من البناء عن طريق --dart-define
/// (المفاتيح مش مكتوبة في الكود، وبتتقرا من GitHub Secrets وقت البناء).
class BackendConfig {
  static const url = String.fromEnvironment('SUPABASE_URL');
  static const anonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  static bool get enabled => url.isNotEmpty && anonKey.isNotEmpty;

  /// تحقق الرقم بالرسالة (SMS) — مقفول دلوقتي لحد ما تبقى فيه خطة مدفوعة.
  /// لما يترجع: خليه true، وكل مسار الكود هيرجع يشتغل زي ما هو.
  static const bool smsVerification = false;

  /// مكان واحد لدالة التحقق من الرقم — لو اسم الدالة اتغير، بيتغير هنا بس.
  static const verifyPhonePath = '/functions/v1/verify-phone';
  static String get verifyPhoneUrl => '$url$verifyPhonePath';
}
