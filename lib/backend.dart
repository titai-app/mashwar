import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'config.dart';
import 'data.dart';
import 'state.dart';

/// الاتصال بالسيرفر (Supabase عبر REST).
/// القراءة (المحلات والأصناف) مفتوحة للجميع، والكتابة (الطلبات) بتحتاج صلاحية.
class Backend {
  static bool get enabled => BackendConfig.enabled;

  /// توكن جلسة سوبابيز المجهولة (عشان يبقى فيه auth.uid للبروفايل).
  static String? supaToken;

  /// توكن الحساب اللي راجع من account_login / account_register.
  static String? appToken;

  static Map<String, String> get _headers => {
        'apikey': BackendConfig.anonKey,
        'Authorization': 'Bearer ${supaToken ?? BackendConfig.anonKey}',
        'Content-Type': 'application/json',
      };

  static Uri _rest(String path) => Uri.parse('${BackendConfig.url}/rest/v1/$path');

  static Future<void> init() async {
    if (!enabled) return;
    await _loadSupaSession();
    await _loadAppToken();
  }

  static const _supaKey = 'supa_access';
  static const _supaRefresh = 'supa_refresh';

  static Future<void> _loadSupaSession() async {
    supaToken = await _secure.read(key: _supaKey);
    final refresh = await _secure.read(key: _supaRefresh);
    if (supaToken != null && refresh != null && refresh.isNotEmpty) {
      await _refreshSupa(refresh);
    }
  }

  static Future<void> _saveSupaSession(String access, String refresh) async {
    supaToken = access;
    await _secure.write(key: _supaKey, value: access);
    await _secure.write(key: _supaRefresh, value: refresh);
  }

  static Future<bool> _refreshSupa(String refresh) async {
    try {
      final res = await http
          .post(Uri.parse('${BackendConfig.url}/auth/v1/token?grant_type=refresh_token'),
              headers: {'apikey': BackendConfig.anonKey, 'Content-Type': 'application/json'},
              body: jsonEncode({'refresh_token': refresh}))
          .timeout(const Duration(seconds: 20));
      if (res.statusCode >= 300) return false;
      final j = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      final a = j['access_token']?.toString();
      final r = j['refresh_token']?.toString();
      if (a == null || r == null) return false;
      await _saveSupaSession(a, r);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// دخول مجهول لسوبابيز — لازم مع أول تشغيل عشان البروفايل.
  static Future<bool> ensureAnonymous() async {
    if (!enabled) return false;
    if (supaToken != null && supaToken!.isNotEmpty) return true;
    try {
      final res = await http
          .post(Uri.parse('${BackendConfig.url}/auth/v1/signup'),
              headers: {'apikey': BackendConfig.anonKey, 'Content-Type': 'application/json'},
              body: jsonEncode({'data': {}, 'gotrue_meta_security': {}}))
          .timeout(const Duration(seconds: 25));
      if (res.statusCode >= 300) return false;
      final j = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      final a = j['access_token']?.toString();
      final r = j['refresh_token']?.toString();
      if (a == null || r == null) return false;
      await _saveSupaSession(a, r);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// بيربط توكن الحساب بالبروفايل على السيرفر.
  static Future<Map<String, dynamic>?> ensureProfile() async {
    final t = appToken;
    if (t == null || t.isEmpty) return null;
    await ensureAnonymous();
    try {
      final res = await http
          .post(_rpc('ensure_profile'), headers: _headers,
              body: jsonEncode({'p_token': t}))
          .timeout(const Duration(seconds: 20));
      if (res.statusCode >= 300) return null;
      return jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  // ================= الحساب الثابت: رقم + كلمة سر + توكن جلسة =================

  static const _tokenKey = 'session_token';
  static const _secure = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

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

  /// رقم ثابت للجهاز — جهاز واحد وحساب واحد.
  static Future<String> deviceId() async {
    final p = await SharedPreferences.getInstance();
    var id = p.getString('device_id');
    if (id == null || id.isEmpty) {
      id = _uuid();
      await p.setString('device_id', id);
    }
    return id;
  }

  /// تذكرة تحقق الرقم (١٥ دقيقة) — بتيجي من دالة Edge بعد ما Firebase يأكد التوكن.
  static Future<String?> verifyPhone(String idToken) async {
    if (!enabled) return null;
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
    required String phone,
    required String name,
    required String password,
    required String verifyTicket,
    String role = 'customer',
    String? photoUrl,
  }) async {
    if (!enabled) return {'result': 'offline'};
    try {
      final res = await http
          .post(_rpc('account_register'), headers: _headers,
              body: jsonEncode({
                'p_phone': phone,
                'p_name': name,
                'p_password': password,
                'p_role': role,
                'p_photo': photoUrl,
                'p_verify_token': verifyTicket,
              }))
          .timeout(const Duration(seconds: 25));
      if (res.statusCode >= 300) return {'result': 'error'};
      final j = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      final t = j['token']?.toString();
      if (t != null && t.isNotEmpty) await saveToken(t);
      return j;
    } catch (e) {
      return {'result': 'error'};
    }
  }

  /// دخول بالرقم وكلمة السر — بيرجّع توكن جلسة، من غير كود.
  static Future<Map<String, dynamic>?> accountLogin({
    required String phone,
    required String password,
  }) async {
    if (!enabled) return {'result': 'offline'};
    try {
      final res = await http
          .post(_rpc('account_login'), headers: _headers,
              body: jsonEncode({'p_phone': phone, 'p_password': password}))
          .timeout(const Duration(seconds: 25));
      if (res.statusCode >= 300) return {'result': 'error'};
      final j = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      final t = j['token']?.toString();
      if (t != null && t.isNotEmpty) await saveToken(t);
      return j;
    } catch (e) {
      return {'result': 'error'};
    }
  }

  /// استعادة/تغيير كلمة السر: بالكلمة القديمة أو بتذكرة تحقق من الرقم.
  static Future<Map<String, dynamic>?> accountSetPassword({
    required String phone,
    required String newPassword,
    String? oldPassword,
    String? verifyTicket,
  }) async {
    if (!enabled) return {'result': 'offline'};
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
    if (!enabled) return {'result': 'offline'};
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

  /// خروج: نلغي التوكن على السيرفر ونمسحه من الجهاز.
  static Future<void> logout() async {
    final t = await sessionToken();
    if (t != null && t.isNotEmpty && enabled) {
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
    if (!enabled) return {'result': 'offline'};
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

  /// بيقرأ المحلات وأصنافها من القاعدة. بيرجع false لو حصل خطأ.
  static Future<bool> refreshStores() async {
    if (!enabled) return false;
    try {
      final res = await http
          .get(_rest('stores?select=*,items(*)&order=name'), headers: _headers)
          .timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) {
        AppState.instance.backendError = 'HTTP ${res.statusCode}';
        return false;
      }
      final rows = jsonDecode(utf8.decode(res.bodyBytes)) as List;
      final parsed = <Store>[];
      for (final row in rows) {
        final map = row as Map<String, dynamic>;
        final items = <Item>[];
        for (final it in (map['items'] as List? ?? [])) {
          final m = it as Map<String, dynamic>;
          if (m['is_available'] == false) continue;
          items.add(Item(
            m['id'].toString(),
            m['name'] as String? ?? '',
            m['description'] as String? ?? '',
            (m['price'] as num?)?.toInt() ?? 0,
            m['unit'] as String? ?? 'قطعة',
          ));
        }
        parsed.add(Store(
          id: map['id'].toString(),
          name: map['name'] as String? ?? '',
          cat: map['category'] as String? ?? 'restaurants',
          open: map['is_open'] == true,
          color: colorForCategory(map['category'] as String?),
          rating: (map['rating'] as num?)?.toDouble() ?? 0,
          reviews: 0,
          dist: 0.5,
          time: map['prep_time'] as String? ?? '30 دقيقة',
          fee: (map['delivery_fee'] as num?)?.toInt() ?? 10,
          min: (map['min_order'] as num?)?.toInt() ?? 0,
          tag: null,
          items: items,
        ));
      }
      if (parsed.isEmpty) return false;
      setStores(parsed);
      return true;
    } catch (e) {
      AppState.instance.backendError = e.toString();
      return false;
    }
  }

  static String _uuid() {
    final r = Random.secure();
    final b = List<int>.generate(16, (_) => r.nextInt(256));
    b[6] = (b[6] & 0x0f) | 0x40;
    b[8] = (b[8] & 0x3f) | 0x80;
    String h(int i) => b[i].toRadixString(16).padLeft(2, '0');
    return '${h(0)}${h(1)}${h(2)}${h(3)}-${h(4)}${h(5)}-${h(6)}${h(7)}-${h(8)}${h(9)}-${h(10)}${h(11)}${h(12)}${h(13)}-${h(14)}${h(15)}';
  }

  static bool _isUuid(String v) =>
      RegExp(r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$')
          .hasMatch(v);

  static Uri _rpc(String name) => Uri.parse('${BackendConfig.url}/rest/v1/rpc/$name');

  static String? _msg(http.Response r) {
    try {
      final j = jsonDecode(utf8.decode(r.bodyBytes));
      final m = j['message'] ?? j['msg'] ?? j['error_description'] ?? j['hint'];
      if (m != null) return m.toString();
    } catch (_) {}
    return null;
  }

  /// إنشاء طلب: السيرفر هو اللي بيحسب الأسعار والإجمالي ويرجّع الطلب كامل.
  static Future<Map<String, dynamic>?> createOrder({
    required String name,
    required String phone,
    required String address,
    required String storeId,
    required List<Map<String, dynamic>> items,
  }) async {
    if (!enabled) return null;
    try {
      final res = await http
          .post(
            _rpc('create_order'),
            headers: {..._headers, 'Content-Type': 'application/json'},
            body: jsonEncode({
              'p_name': name,
              'p_phone': phone,
              'p_address': address,
              'p_store': storeId,
              'p_items': items,
            }),
          )
          .timeout(const Duration(seconds: 25));
      if (res.statusCode >= 300) {
        AppState.instance.backendError = _msg(res) ?? 'HTTP ${res.statusCode}';
        return null;
      }
      final data = jsonDecode(utf8.decode(res.bodyBytes));
      if (data is Map<String, dynamic>) return data;
      if (data is List && data.isNotEmpty && data.first is Map<String, dynamic>) {
        return data.first as Map<String, dynamic>;
      }
      return null;
    } catch (e) {
      AppState.instance.backendError = e.toString();
      return null;
    }
  }

  /// متابعة الطلب بالرقم.
  static Future<Map<String, dynamic>?> getOrder(String orderId, String phone) async {
    if (!enabled) return null;
    try {
      final res = await http
          .post(_rpc('get_order'),
              headers: {..._headers, 'Content-Type': 'application/json'},
              body: jsonEncode({'p_order': orderId, 'p_phone': phone}))
          .timeout(const Duration(seconds: 20));
      if (res.statusCode >= 300) return null;
      final data = jsonDecode(utf8.decode(res.bodyBytes));
      if (data is Map<String, dynamic>) return data;
      return null;
    } catch (_) {
      return null;
    }
  }

  /// إلغاء الطلب بالرقم — بيرجع result: canceled / not_allowed / not_found.
  static Future<String?> cancelOrder(String orderId, String phone) async {
    if (!enabled) return null;
    try {
      final res = await http
          .post(_rpc('cancel_order'),
              headers: {..._headers, 'Content-Type': 'application/json'},
              body: jsonEncode({'p_order': orderId, 'p_phone': phone}))
          .timeout(const Duration(seconds: 20));
      if (res.statusCode >= 300) return null;
      final data = jsonDecode(utf8.decode(res.bodyBytes));
      if (data is Map && data['result'] != null) return data['result'].toString();
      return null;
    } catch (_) {
      return null;
    }
  }

  /// بيحفظ كل محلات السلة كطلبات منفصلة، وبيرجع أول طلب اتعمل.
  static Future<Map<String, dynamic>?> pushOrder(Order order) async {
    if (!enabled) return null;
    Map<String, dynamic>? first;
    try {
      for (final st in order.stores) {
        if (!_isUuid(st.id)) continue;
        final items = <Map<String, dynamic>>[];
        for (final l in st.items) {
          if (l.itemId != null && _isUuid(l.itemId!)) {
            items.add({'item_id': l.itemId, 'qty': l.qty});
          }
        }
        if (items.isEmpty) continue;
        final created = await createOrder(
          name: AppState.instance.userName ?? '',
          phone: order.phone,
          address: order.address,
          storeId: st.id,
          items: items,
        );
        if (created == null) return null;
        first ??= created;
      }
      if (first != null) AppState.instance.customRequests.clear();
      return first;
    } catch (e) {
      AppState.instance.backendError = e.toString();
      return null;
    }
  }
}

Color colorForCategory(String? cat) {
  switch (cat) {
    case 'market':
      return const Color(0xFF2C7BE5);
    case 'pharmacy':
      return const Color(0xFF1E9E63);
    case 'shops':
      return const Color(0xFFC98A12);
    default:
      return brand;
  }
}
