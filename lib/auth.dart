import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'config.dart';

/// =====================================================================
/// طبقة الحساب والدخول — كل حاجة ليها علاقة بالتوكن والتسجيل هنا بس.
/// لو الطريقة اتغيرت (جوجل، بريد، إلخ) التعديل بيحصل في الملف ده لوحده.
/// =====================================================================
class Auth {
  static const _tokenKey = 'session_token';
  static const _secure = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  /// توكن جلسة سوبابيز المجهولة (عشان auth.uid للبروفايل).
  static String? supaToken;

  /// توكن الحساب اللي راجع من account_login / account_register.
  static String? appToken;

  static Map<String, String> get _headers => {
        'apikey': BackendConfig.anonKey,
        'Authorization': 'Bearer ${supaToken ?? BackendConfig.anonKey}',
        'Content-Type': 'application/json',
      };

  static Uri _rpc(String name) => Uri.parse('${BackendConfig.url}/rest/v1/rpc/$name');

  static String? _msg(http.Response r) {
    try {
      final j = jsonDecode(utf8.decode(r.bodyBytes));
      final m = j['message'] ?? j['msg'] ?? j['error_description'] ?? j['hint'];
      if (m != null) return m.toString();
    } catch (_) {}
    return null;
  }

  /// التوكن بيتخزن في التخزين الآمن، ويتمسح عند الخروج.
  static Future<void> saveToken(String t) async {
    appToken = t;
    await _secure.write(key: _tokenKey, value: t);
  }

  static Future<void> _loadAppToken() async {
    appToken = await _secure.read(key: _tokenKey);
  }

  static Future<String?> sessionToken() async {
    appToken ??= await _secure.read(key: _tokenKey);
    return appToken;
  }

  static Future<void> clearToken() async {
    appToken = null;
    await _secure.delete(key: _tokenKey);
  }

  /// تذكرة تحقق الرقم (١٥ دقيقة) — بتيجي من دالة Edge بعد ما Firebase يأكد التوكن.
  static Future<String?> verifyPhone(String idToken) async {
    if (!BackendConfig.enabled) return null;
    try {
      final res = await http
          .post(
            Uri.parse(BackendConfig.verifyPhoneUrl),
            headers: {'apikey': BackendConfig.anonKey, 'Content-Type': 'application/json'},
            body: jsonEncode({'id_token': idToken}),
          )
          .timeout(const Duration(seconds: 25));
      if (res.statusCode >= 300) return null;
      final j = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      if (j['result'] == 'ok') return j['ticket']?.toString();
      return null;
    } catch (_) {
      return null;
    }
  }

  /// إنشاء حساب جديد — لازم تذكرة تحقق من الرقم.
  static Future<Map<String, dynamic>?> accountRegister({
    required String email,
    required String name,
    required String password,
    String? phone,
    String? code,
    String role = 'customer',
    int? age,
    String? address,
    String? photoUrl,
  }) async {
    if (!BackendConfig.enabled) return {'result': 'offline'};
    try {
      final res = await http
          .post(_rpc('account_register'), headers: _headers,
              body: jsonEncode({
                'p_email': email,
                'p_name': name,
                'p_password': password,
                'p_phone': phone,
                'p_code': code,
                'p_role': role,
                'p_age': age,
                'p_address': address,
                'p_photo': photoUrl,
              }))
          .timeout(const Duration(seconds: 25));
      if (res.statusCode >= 300) {
        return {'result': 'error', 'status': res.statusCode, 'body': _msg(res)};
      }
      final j = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      final t = j['token']?.toString();
      if (t != null && t.isNotEmpty) await saveToken(t);
      return j;
    } catch (e) {
      return {'result': 'error', 'body': e.toString()};
    }
  }

  /// دخول بخانة واحدة: البريد أو رقم الموبايل + كلمة السر.
  static Future<Map<String, dynamic>?> accountLogin({
    required String identifier,
    required String password,
  }) async {
    if (!BackendConfig.enabled) return {'result': 'offline'};
    try {
      final res = await http
          .post(_rpc('account_login'), headers: _headers,
              body: jsonEncode({'p_id': identifier, 'p_password': password}))
          .timeout(const Duration(seconds: 25));
      if (res.statusCode >= 300) {
        return {'result': 'error', 'status': res.statusCode, 'body': _msg(res)};
      }
      final j = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      final t = j['token']?.toString();
      if (t != null && t.isNotEmpty) await saveToken(t);
      return j;
    } catch (e) {
      return {'result': 'error', 'body': e.toString()};
    }
  }

  /// استعادة/تغيير كلمة السر: بالكلمة القديمة أو بتذكرة تحقق من الرقم.
  static Future<Map<String, dynamic>?> accountSetPassword({
    required String phone,
    required String newPassword,
    String? oldPassword,
    String? verifyTicket,
  }) async {
    if (!BackendConfig.enabled) return {'result': 'offline'};
    try {
      final res = await http
          .post(_rpc('account_set_password'), headers: _headers,
              body: jsonEncode({
                'p_phone': phone,
                'p_new_password': newPassword,
                'p_old_password': oldPassword,
                'p_verify_token': verifyTicket,
              }))
          .timeout(const Duration(seconds: 25));
      if (res.statusCode >= 300) return {'result': 'error'};
      return jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    } catch (e) {
      return {'result': 'error'};
    }
  }

  /// تعيين كلمة سر المالك أول مرة (بعد كود التحقق).
  static Future<Map<String, dynamic>?> ownerClaimPassword({
    required String phone,
    required String newPassword,
    required String verifyTicket,
  }) async {
    if (!BackendConfig.enabled) return {'result': 'offline'};
    try {
      final res = await http
          .post(_rpc('owner_claim_password'), headers: _headers,
              body: jsonEncode({
                'p_phone': phone,
                'p_new_password': newPassword,
                'p_verify_token': verifyTicket,
              }))
          .timeout(const Duration(seconds: 25));
      if (res.statusCode >= 300) return {'result': 'error'};
      return jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    } catch (e) {
      return {'result': 'error'};
    }
  }

  /// إرسال كود تحقق على البريد — Edge Function: functions/v1/send-email-code
  /// body: {"email": "..."} (lowercase)، والرد: {"result":"ok"}.
  /// أكواد الفشل: bad_email / server_error / send_failed / rate_limited / not_configured.
  static Future<Map<String, dynamic>?> sendEmailCode({required String email}) async {
    if (!BackendConfig.enabled) return {'result': 'offline'};
    try {
      final res = await http
          .post(
            Uri.parse('${BackendConfig.url}/functions/v1/send-email-code'),
            headers: {
              'apikey': BackendConfig.anonKey,
              'Authorization': 'Bearer ${BackendConfig.anonKey}',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({'email': email.trim().toLowerCase()}),
          )
          .timeout(const Duration(seconds: 30));
      final body = utf8.decode(res.bodyBytes);
      Map<String, dynamic>? j;
      try {
        final parsed = jsonDecode(body);
        if (parsed is Map<String, dynamic>) j = parsed;
      } catch (_) {}
      if (j == null) {
        return {'result': 'error', 'status': res.statusCode, 'body': body};
      }
      if (res.statusCode >= 300 && (j['result'] ?? '') == '') {
        j['result'] = 'error';
        j['status'] = res.statusCode;
      }
      return j;
    } catch (e) {
      return {'result': 'error', 'body': e.toString()};
    }
  }

  /// نسيت كلمة السر: بريد + كود التحقق + كلمة سر جديدة.
  static Future<Map<String, dynamic>?> accountResetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    if (!BackendConfig.enabled) return {'result': 'offline'};
    try {
      final res = await http
          .post(_rpc('account_reset_password'), headers: _headers,
              body: jsonEncode({
                'p_email': email,
                'p_code': code,
                'p_password': newPassword,
              }))
          .timeout(const Duration(seconds: 25));
      if (res.statusCode >= 300) {
        return {'result': 'error', 'status': res.statusCode, 'body': _msg(res)};
      }
      final j = jsonDecode(utf8.decode(res.bodyBytes));
      if (j is Map<String, dynamic>) return j;
      return {'result': 'ok'};
    } catch (e) {
      return {'result': 'error', 'body': e.toString()};
    }
  }

  /// خروج: نلغي التوكن على السيرفر ونمسحه من الجهاز.
  static Future<void> logout() async {
    final t = await sessionToken();
    if (t != null && t.isNotEmpty && BackendConfig.enabled) {
      try {
        await http
            .post(_rpc('session_logout'), headers: _headers,
                body: jsonEncode({'p_token': t}))
            .timeout(const Duration(seconds: 12));
      } catch (_) {}
    }
    await clearToken();
  }

  /// لوحة المالك: كل الطلبات بالتوكن.
  static Future<Map<String, dynamic>?> ownerOrders(String token) async {
    if (!BackendConfig.enabled) return {'result': 'offline'};
    try {
      final res = await http
          .post(_rpc('owner_orders'), headers: _headers,
              body: jsonEncode({'p_token': token}))
          .timeout(const Duration(seconds: 25));
      if (res.statusCode >= 300) return {'result': 'error'};
      return jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    } catch (e) {
      return {'result': 'error'};
    }
  }




}
