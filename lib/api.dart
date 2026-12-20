import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'auth.dart';
import 'config.dart';
import 'data.dart';

const soft = Color(0xFFEAF3EE);

const statusLabels = <String, String>{
  'received': 'طلب جديد',
  'preparing': 'جاري التحضير',
  'on_the_way': 'في الطريق',
  'delivered': 'تم التسليم',
  'canceled': 'مرفوض',
};

const categoryLabels = <String, String>{
  'restaurants': 'مطاعم',
  'market': 'سوبر ماركت',
  'pharmacy': 'صيدليات',
  'shops': 'محلات',
};

class ApiError implements Exception {
  final String message;
  ApiError(this.message);
  @override
  String toString() => message;
}

/// جلسة الدخول محفوظة على الجهاز.
class Session {
  static String? token;
  static String? uid;
  static String? email;

  static bool get logged => token != null && uid != null;

  static Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    token = p.getString('m_token');
    uid = p.getString('m_uid');
    email = p.getString('m_email');
  }

  static Future<void> save(String t, String u, String? e) async {
    token = t;
    uid = u;
    email = e;
    final p = await SharedPreferences.getInstance();
    await p.setString('m_token', t);
    await p.setString('m_uid', u);
    await p.setString('m_email', e ?? '');
  }

  static Future<void> clear() async {
    token = null;
    uid = null;
    email = null;
    final p = await SharedPreferences.getInstance();
    await p.remove('m_token');
    await p.remove('m_uid');
    await p.remove('m_email');
  }
}

/// كل التعامل مع السيرفر من هنا (Supabase REST).
class Api {
  static Map<String, String> get _h => {
        'apikey': BackendConfig.anonKey,
        'Authorization': 'Bearer ${supaToken ?? Session.token ?? BackendConfig.anonKey}',
      };

  static Map<String, String> get _hj => {..._h, 'Content-Type': 'application/json'};

  static Uri _rest(String path) => Uri.parse('${BackendConfig.url}/rest/v1/$path');
  static Uri _auth(String path) => Uri.parse('${BackendConfig.url}/auth/v1/$path');

  static String _err(http.Response r) {
    try {
      final j = jsonDecode(utf8.decode(r.bodyBytes));
      final m = j['msg'] ?? j['message'] ?? j['error_description'] ?? j['error'];
      if (m != null) return m.toString();
    } catch (_) {}
    return 'HTTP ${r.statusCode}';
  }

  static Future<List<Map<String, dynamic>>> _list(String path) async {
    final r = await http.get(_rest(path), headers: _h).timeout(const Duration(seconds: 20));
    if (r.statusCode != 200) throw ApiError(_err(r));
    final data = jsonDecode(utf8.decode(r.bodyBytes)) as List;
    return data.cast<Map<String, dynamic>>();
  }

  static Future<void> _write(String method, String path, [Object? body]) async {
    final headers = {..._hj, 'Prefer': 'return=minimal'};
    http.Response r;
    if (method == 'POST') {
      r = await http.post(_rest(path), headers: headers, body: jsonEncode(body)).timeout(const Duration(seconds: 20));
    } else if (method == 'PATCH') {
      r = await http.patch(_rest(path), headers: headers, body: jsonEncode(body)).timeout(const Duration(seconds: 20));
    } else {
      r = await http.delete(_rest(path), headers: headers).timeout(const Duration(seconds: 20));
    }
    if (r.statusCode >= 300) throw ApiError(_err(r));
  }

  // ============ الدخول ============
  static Future<void> login(String email, String password) async {
    final r = await http
        .post(_auth('token?grant_type=password'),
            headers: {'apikey': BackendConfig.anonKey, 'Content-Type': 'application/json'},
            body: jsonEncode({'email': email, 'password': password}))
        .timeout(const Duration(seconds: 20));
    if (r.statusCode >= 300) throw ApiError(_err(r));
    final j = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    final user = j['user'] as Map<String, dynamic>?;
    await Session.save(j['access_token'] as String, user?['id'] as String, user?['email'] as String?);
  }

  static Future<void> signup(String email, String password, String name, String phone,
      {String role = 'merchant'}) async {
    final r = await http
        .post(_auth('signup'),
            headers: {'apikey': BackendConfig.anonKey, 'Content-Type': 'application/json'},
            body: jsonEncode({'email': email, 'password': password}))
        .timeout(const Duration(seconds: 20));
    if (r.statusCode >= 300) throw ApiError(_err(r));
    final j = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    final token = j['access_token'] as String?;
    final user = j['user'] as Map<String, dynamic>?;
    if (token == null || user == null) {
      throw ApiError('اتعمل الحساب، بس محتاج تأكيد الإيميل الأول. سجّل دخول بعد التأكيد.');
    }
    await Session.save(token, user['id'] as String, user['email'] as String?);
    await ensureProfile(name: name, phone: phone, role: role);
  }

  static Future<void> logout() async {
    try {
      await http.post(_auth('logout'), headers: _hj).timeout(const Duration(seconds: 10));
    } catch (_) {}
    await Session.clear();
  }

  static Future<void> ensureProfile({String? name, String? phone, String role = 'merchant'}) async {
    if (Session.uid == null) return;
    try {
      await _write('POST', 'profiles', {
        'id': Session.uid,
        'phone': (phone == null || phone.isEmpty) ? null : phone,
        'name': (name == null || name.isEmpty) ? Session.email : name,
        'role': role,
      });
    } catch (_) {}
  }

  static Future<String> myRole() async {
    if (Session.uid == null) return 'customer';
    try {
      final rows = await _list('profiles?select=role&id=eq.${Session.uid}');
      if (rows.isNotEmpty) return rows.first['role'] as String? ?? 'customer';
    } catch (_) {}
    return 'customer';
  }

  // ============ المحلات ============
  static Future<List<Map<String, dynamic>>> myStores() async {
    if (Session.uid == null) return [];
    return _list('stores?select=*&owner_id=eq.${Session.uid}&order=name');
  }

  static Future<List<Map<String, dynamic>>> freeStores() async =>
      _list('stores?select=*&owner_id=is.null&order=name');

  static Future<void> claimStore(String storeId) =>
      _write('PATCH', 'stores?id=eq.$storeId', {'owner_id': Session.uid});

  static Future<List<Map<String, dynamic>>> allStores() => _list('stores?select=*&order=name');

  static Future<void> addStore({
    required String name,
    required String category,
    String? phone,
    String? address,
    required int fee,
    required int minOrder,
    String? prepTime,
  }) =>
      _write('POST', 'stores', {
        'name': name,
        'category': category,
        'phone': (phone == null || phone.isEmpty) ? null : phone,
        'address': (address == null || address.isEmpty) ? null : address,
        'delivery_fee': fee,
        'min_order': minOrder,
        'prep_time': prepTime,
        'is_open': true,
      });

  static Future<void> setOpen(String id, bool open) =>
      _write('PATCH', 'stores?id=eq.$id', {'is_open': open});

  static Future<void> deleteStore(String id) => _write('DELETE', 'stores?id=eq.$id');

  // ============ الطلبات ============
  static Future<List<Map<String, dynamic>>> ordersForStores(List<String> storeIds) async {
    if (storeIds.isEmpty) return [];
    return _list('orders?select=*&store_id=in.(${storeIds.join(',')})&order=created_at.desc&limit=100');
  }

  static Future<List<Map<String, dynamic>>> courierOrders() =>
      _list('orders?select=*&status=in.(preparing,on_the_way)&order=created_at.asc&limit=50');

  static Future<List<Map<String, dynamic>>> allOrders() =>
      _list('orders?select=*&order=created_at.desc&limit=200');

  static Future<List<Map<String, dynamic>>> orderItems(String orderId) =>
      _list('order_items?select=*&order_id=eq.$orderId');

  static Future<Map<String, List<Map<String, dynamic>>>> orderLines(List<String> ids) async {
    if (ids.isEmpty) return {};
    final rows = await _list('order_items?select=*&order_id=in.(${ids.join(',')})');
    final grouped = <String, List<Map<String, dynamic>>>{};
    for (final r in rows) {
      grouped.putIfAbsent(r['order_id'].toString(), () => []).add(r);
    }
    return grouped;
  }

  static Future<void> setStatus(String orderId, String status) =>
      _write('PATCH', 'orders?id=eq.$orderId', {'status': status});

  // ============ الأصناف ============
  static Future<List<Map<String, dynamic>>> itemsOf(String storeId) =>
      _list('items?select=*&store_id=eq.$storeId&order=name');

  static Future<void> saveItem({
    String? id,
    required String storeId,
    required String name,
    String? description,
    required int price,
    required String unit,
    required bool available,
  }) {
    final data = {
      'store_id': storeId,
      'name': name,
      'description': description,
      'price': price,
      'unit': unit,
      'is_available': available,
    };
    return id == null ? _write('POST', 'items', data) : _write('PATCH', 'items?id=eq.$id', data);
  }

  static Future<void> deleteItem(String id) => _write('DELETE', 'items?id=eq.$id');

  /// التقرير اليومي لصاحب التطبيق (دالة محمية على السيرفر).
  static Future<List<Map<String, dynamic>>> dailyReport({int days = 14}) async {
    final r = await http
        .post(Uri.parse('${BackendConfig.url}/rest/v1/rpc/owner_daily_report'),
            headers: _hj, body: jsonEncode({'days': days}))
        .timeout(const Duration(seconds: 20));
    if (r.statusCode >= 300) throw ApiError(_err(r));
    final data = jsonDecode(utf8.decode(r.bodyBytes));
    if (data is List) return data.cast<Map<String, dynamic>>();
    return [];
  }

  // ============ الحساب الموقوف / اسم العميل / الدليفري ============
  static Future<bool> iAmBlocked() async {
    if (Session.uid == null) return false;
    try {
      final rows = await _list('profiles?select=is_blocked&id=eq.${Session.uid}');
      return rows.isNotEmpty && rows.first['is_blocked'] == true;
    } catch (_) {
      return false;
    }
  }

  static Future<String?> customerName(String orderId) async {
    try {
      final r = await http
          .post(Uri.parse('${BackendConfig.url}/rest/v1/rpc/order_customer_name'),
              headers: _hj, body: jsonEncode({'p_order': orderId}))
          .timeout(const Duration(seconds: 15));
      if (r.statusCode >= 300) return null;
      final v = jsonDecode(utf8.decode(r.bodyBytes));
      final name = v?.toString().trim();
      return (name == null || name.isEmpty) ? null : name;
    } catch (_) {
      return null;
    }
  }

  static Future<void> takeOrder(String orderId, {String? courierName}) =>
      _write('PATCH', 'orders?id=eq.$orderId', {
        'courier_id': Session.uid,
        'status': 'on_the_way',
        if (courierName != null) 'courier_name': courierName,
      });

  static Future<void> releaseOrder(String orderId) =>
      _write('PATCH', 'orders?id=eq.$orderId', {'courier_id': null});

  static Future<void> addCustomPrice(String orderId, String name, int price) =>
      _write('POST', 'order_items',
          {'order_id': orderId, 'name': name, 'price': price, 'qty': 1, 'is_custom': true});

  // ============ الدليفري ============
  static Future<Map<String, dynamic>?> myProfile() async {
    if (Session.uid == null) return null;
    try {
      final rows = await _list(
          'profiles?select=id,name,phone,role,is_approved,is_available,address&id=eq.${Session.uid}');
      return rows.isEmpty ? null : rows.first;
    } catch (_) {
      return null;
    }
  }

  static Future<void> signupCourier(String email, String password, String name, String phone,
      String address) async {
    await signup(email, password, name, phone, role: 'courier');
    if (Session.uid != null) {
      try {
        await _write('PATCH', 'profiles?id=eq.${Session.uid}', {'address': address});
      } catch (_) {}
    }
  }

  /// رفع صورة المندوب على بكت avatars بالمسار <phone>/avatar.png
  /// (اسم ثابت، فالرفع الجديد بيستبدل القديم).
  static Future<String> uploadAvatar(String phone, List<int> bytes, String ext) async {
    final contentType = switch (ext) {
      'png' => 'image/png',
      'webp' => 'image/webp',
      'heic' => 'image/heic',
      _ => 'image/jpeg',
    };
    final path = '$phone/avatar.png';
    final r = await http
        .post(
          Uri.parse('${BackendConfig.url}/storage/v1/object/avatars/$path'),
          headers: {
            'apikey': BackendConfig.anonKey,
            'Authorization': 'Bearer ${BackendConfig.anonKey}',
            'Content-Type': contentType,
            'x-upsert': 'true',
          },
          body: bytes,
        )
        .timeout(const Duration(seconds: 90));
    if (r.statusCode >= 300) {
      String reason = 'HTTP ${r.statusCode}';
      try {
        final j = jsonDecode(utf8.decode(r.bodyBytes));
        reason = (j['message'] ?? j['error'] ?? j['statusCode'] ?? reason).toString();
      } catch (_) {}
      throw ApiError('رفع الصورة فشل: $reason');
    }
    return '${BackendConfig.url}/storage/v1/object/public/avatars/$path';
  }

  static Future<void> setMyPhoto(String url) =>
      _write('PATCH', 'profiles?id=eq.${Session.uid}', {'photo_url': url});

  /// تسجيل نفس الحساب برقم الموبايل وكلمة السر (بيشتغل من غير كود بعد كده).
  static Future<void> registerPhoneAccount(
      String name, String phone, String password, String role,
      [String? photoUrl]) async {
    try {
      await _write('POST', 'rpc/account_register', {
        'p_phone': phone,
        'p_name': name,
        'p_password': password,
        'p_role': role,
        'p_photo': (photoUrl == null || photoUrl.isEmpty) ? null : photoUrl,
      });
    } catch (_) {
      // لو الدالة لسه مش متطبقة على السيرفر، التسجيل بالإيميل بيكمّل عادي.
    }
  }

  // ================= الدليفري والمالك: كل النداءات بالتوكن =================

  // التوكن في مكان واحد بس: Auth (lib/auth.dart) — عشان كل التبويبات
  // (المحل / الدليفري / المالك) تشوف نفس الجلسة. مفيش نسخة تانية هنا.
  static String? get appToken => Auth.appToken;
  static set appToken(String? t) => Auth.appToken = t;
  static String? appRole;
  static String? appName;

  static Future<void> loadAppToken() async {
    await Auth.sessionToken();
    final p = await SharedPreferences.getInstance();
    appRole = p.getString('m_app_role');
  }

  static Future<void> _saveAppToken(String t, [String? role]) async {
    await Auth.saveToken(t);
    if (role != null) appRole = role;
    if (role != null) {
      final p = await SharedPreferences.getInstance();
      await p.setString('m_app_role', role);
    }
  }

  static Future<void> clearAppToken() async {
    if (appToken != null && appToken!.isNotEmpty) {
      try {
        await http
            .post(Uri.parse('${BackendConfig.url}/rest/v1/rpc/session_logout'),
                headers: _hj, body: jsonEncode({'p_token': appToken}))
            .timeout(const Duration(seconds: 10));
      } catch (_) {}
    }
    await Auth.clearToken();
    appRole = null;
    final p = await SharedPreferences.getInstance();
    await p.remove('m_app_role');
  }

  static Map<String, dynamic> _asMap(http.Response r) {
    final d = jsonDecode(utf8.decode(r.bodyBytes));
    return d is Map<String, dynamic> ? d : {};
  }

  /// دخول بالرقم وكلمة السر (دليفري أو مالك) — بيرجّع توكن جلسة.
  /// جلسة سوبابيز مجهولة — مطلوبة لرفع صورة المندوب على التخزين.
  static String? supaToken;

  static Future<bool> ensureAnonymous() async {
    if (!BackendConfig.enabled) return false;
    if (supaToken != null && supaToken!.isNotEmpty) return true;
    try {
      final r = await http.post(Uri.parse('${BackendConfig.url}/auth/v1/signup'),
          headers: {'apikey': BackendConfig.anonKey, 'Content-Type': 'application/json'},
          body: jsonEncode({'data': {}, 'gotrue_meta_security': {}})).timeout(const Duration(seconds: 25));
      if (r.statusCode >= 300) return false;
      final j = _asMap(r);
      final t = j['access_token']?.toString();
      if (t == null) return false;
      supaToken = t;
      return true;
    } catch (_) {
      return false;
    }
  }

  /// التاجر يفتح/يقفل محله بنفسه بعد الموافقة.
  static Future<Map<String, dynamic>> merchantStoreOpen(bool open) async {
    try {
      return await _appRpc('merchant_set_store_open', {'p_open': open});
    } on ApiError {
      return {'result': 'unavailable'};
    }
  }

  /// تعديل اسم المحل وعنوانه من التاجر
  static Future<Map<String, dynamic>> merchantUpdateStore({
    required String name,
    String? address,
  }) async {
    try {
      return await _appRpc('merchant_update_store', {'p_name': name, 'p_address': address});
    } on ApiError {
      return {'result': 'unavailable'};
    }
  }

  /// حالة المحل (مفتوح/مقفول) — قراءة عامة
  static Future<Map<String, dynamic>?> storeById(String id) async {
    final rows = await _list('stores?select=id,name,address,is_open&id=eq.$id&limit=1');
    return rows.isEmpty ? null : rows.first;
  }

  /// إنشاء محل للتاجر نفسه بعد التسجيل (بيتولد مقفول لحد ما المالك يفتحه).
  static Future<Map<String, dynamic>> merchantCreateStore({
    required String name,
    String? address,
    String? cashPhone,
  }) async {
    final base = <String, dynamic>{'p_name': name, 'p_address': address};
    final withCash = <String, dynamic>{
      ...base,
      if (cashPhone != null && cashPhone.isNotEmpty) 'p_cash_phone': cashPhone,
    };
    try {
      return await _appRpc('merchant_create_store', withCash);
    } on ApiError {
      // السيرفر ممكن يكون نسخة قديمة من الدالة من غير p_cash_phone
      if (withCash.length != base.length) {
        try {
          return await _appRpc('merchant_create_store', base);
        } on ApiError {
          return {'result': 'unavailable'};
        }
      }
      return {'result': 'unavailable'};
    }
  }

  /// حالة الحساب بالتوكن (للموافقة)
  static Future<Map<String, dynamic>> myAccount() async {
    try {
      return await _appRpc('my_account', {});
    } on ApiError {
      return {'result': 'unavailable'};
    }
  }

  /// تسجيل حساب جديد من غير كود (رقم + اسم + كلمة سر)
  static Future<Map<String, dynamic>> registerAccount({
    required String email,
    required String name,
    required String password,
    String? phone,
    String role = 'customer',
    int? age,
    String? address,
    String? photoUrl,
  }) async {
    final r = await http
        .post(Uri.parse('${BackendConfig.url}/rest/v1/rpc/account_register'),
            headers: _hj,
            body: jsonEncode({
              'p_email': email,
              'p_name': name,
              'p_password': password,
              'p_phone': phone,
              'p_role': role,
              'p_age': age,
              'p_address': address,
              'p_photo': photoUrl,
            }))
        .timeout(const Duration(seconds: 25));
    if (r.statusCode >= 300) throw ApiError(_err(r));
    final d = _asMap(r);
    final t = d['token']?.toString();
    if (t != null && t.isNotEmpty) await _saveAppToken(t, d['role']?.toString());
    appName = d['name']?.toString();
    return d;
  }

  static Future<Map<String, dynamic>> loginWithIdentifier(String id, String password) async {
    final r = await http
        .post(Uri.parse('${BackendConfig.url}/rest/v1/rpc/account_login'),
            headers: _hj, body: jsonEncode({'p_id': id, 'p_password': password}))
        .timeout(const Duration(seconds: 20));
    if (r.statusCode >= 300) throw ApiError(_err(r));
    final d = _asMap(r);
    final t = d['token']?.toString();
    if (t != null && t.isNotEmpty) await _saveAppToken(t, d['role']?.toString());
    appName = d['name']?.toString();
    return d;
  }

  static Future<Map<String, dynamic>> loginWithPhone(String phone, String password) async {
    final r = await http
        .post(Uri.parse('${BackendConfig.url}/rest/v1/rpc/account_login'),
            headers: _hj, body: jsonEncode({'p_phone': phone, 'p_password': password}))
        .timeout(const Duration(seconds: 20));
    if (r.statusCode >= 300) throw ApiError(_err(r));
    final d = _asMap(r);
    final t = d['token']?.toString();
    if (t != null && t.isNotEmpty) await _saveAppToken(t, d['role']?.toString());
    appName = d['name']?.toString();
    return d;
  }

  static Future<Map<String, dynamic>> _appRpc(String name, Map<String, dynamic> body) async {
    var t = appToken;
    if (t == null || t.isEmpty) {
      // التبويبات بتفتح قبل ما التوكن يوصل للذاكرة؟ نقراه من التخزين الآمن.
      await Auth.sessionToken();
      t = appToken;
    }
    final r = await http
        .post(Uri.parse('${BackendConfig.url}/rest/v1/rpc/$name'),
            headers: _hj, body: jsonEncode({...body, 'p_token': t}))
        .timeout(const Duration(seconds: 25));
    if (r.statusCode >= 300) throw ApiError(_err(r));
    final d = _asMap(r);
    final res = d['result']?.toString();
    if (res == 'unauthorized' || res == 'blocked') {
      // مش بنمسح التوكن هنا: رسالة فشل نداء واحدة مش دليل إن الجلسة خلصت.
      throw ApiError('الجلسة انتهت أو الحساب موقوف. ادخل تاني.');
    }
    return d;
  }

  static Future<void> setAvailability(bool ok) async {
    final d = await _appRpc('set_availability', {'p_ok': ok});
    if (d['result'] != 'ok') throw ApiError('مش قادرين نغيّر الإتاحة دلوقتي.');
  }

  /// المشاوير: اللي معايا (mine) + المتاحة (jobs)
  static Future<List<Map<String, dynamic>>> courierJobs() async {
    final d = await _appRpc('courier_jobs', {});
    if (d['result'] != 'ok') return [];
    List<Map<String, dynamic>> rows(dynamic v) => (v as List? ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    return [
      ...rows(d['mine']).map((e) => {...e, 'mine': true}),
      ...rows(d['jobs']).map((e) => {...e, 'mine': false}),
    ];
  }

  static Future<Map<String, dynamic>> acceptJob(String orderId) =>
      _appRpc('accept_job', {'p_order': orderId});

  static Future<Map<String, dynamic>> setJobStatus(String orderId, String status) =>
      _appRpc('set_job_status', {'p_order': orderId, 'p_status': status});

  static Future<void> releaseJob(String orderId) async {
    await _appRpc('release_job', {'p_order': orderId});
  }

  /// حسابات دليفري مستنية موافقة صاحب التطبيق
  static Future<List<Map<String, dynamic>>> pendingCouriers() =>
      _list('profiles?select=id,name,phone,address,is_approved,role&role=eq.courier&is_approved=eq.false&limit=50');

  static Future<void> approveAccount(String id, bool ok) async {
    final d = await _appRpc('approve_account', {'p_id': id, 'p_ok': ok});
    if (d['result'] != 'ok') throw ApiError('مش قادرين نوافق على الحساب دلوقتي.');
  }

  // ================= العقد الجديد: التاجر والمالك بالتوكن =================

  static List<Map<String, dynamic>> _listOf(dynamic v) =>
      (v as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  static Future<List<Map<String, dynamic>>> merchantOrders() async {
    final d = await _appRpc('merchant_orders', {});
    if (d['result'] != 'ok') throw ApiError(_resultText(d['result']));
    return _listOf(d['orders']);
  }

  static Future<Map<String, dynamic>> merchantSetStatus(String orderId, String status) =>
      _appRpc('merchant_set_order_status', {'p_order': orderId, 'p_status': status});

  static Future<Map<String, dynamic>> merchantItems() async {
    final d = await _appRpc('merchant_items', {});
    return d;
  }

  static Future<Map<String, dynamic>> merchantItemSave({
    String? itemId,
    required String name,
    required int price,
    String? description,
    String? unit,
    bool available = true,
  }) =>
      _appRpc('merchant_item_save', {
        'p_item': itemId,
        'p_name': name,
        'p_price': price,
        'p_description': description,
        'p_unit': unit,
        'p_available': available,
      });

  static Future<Map<String, dynamic>> merchantItemAvailable(String itemId, bool ok) =>
      _appRpc('merchant_item_set_available', {'p_item': itemId, 'p_available': ok});

  static Future<Map<String, dynamic>> merchantItemDelete(String itemId) =>
      _appRpc('merchant_item_delete', {'p_item': itemId});

  static Future<List<Map<String, dynamic>>> ownerOrders() async {
    final d = await _appRpc('owner_orders', {});
    if (d['result'] != 'ok') throw ApiError(_resultText(d['result']));
    return _listOf(d['orders']);
  }

  static Future<List<Map<String, dynamic>>> ownerAccounts({bool pendingOnly = true}) async {
    final d = await _appRpc('owner_accounts', {'p_pending_only': pendingOnly});
    if (d['result'] != 'ok') throw ApiError(_resultText(d['result']));
    return _listOf(d['accounts']);
  }

  static Future<Map<String, dynamic>> approveAccountPhone(String phone, bool ok) =>
      _appRpc('approve_account_phone', {'p_phone': phone, 'p_ok': ok});

  static Future<Map<String, dynamic>> ownerSetRole(String id, String role) async {
    try {
      return await _appRpc('owner_set_role', {'p_id': id, 'p_role': role});
    } on ApiError {
      return {'result': 'unavailable'};
    }
  }

  static Future<Map<String, dynamic>> ownerLinkStore(String storeId, String phone) =>
      _appRpc('owner_link_store', {'p_store': storeId, 'p_phone': phone});

  static Future<List<Map<String, dynamic>>> ownerDailyReport({int days = 14}) async {
    final d = await _appRpc('owner_daily_report_token', {'p_days': days});
    if (d['result'] != 'ok') throw ApiError(_resultText(d['result']));
    final raw = d['days'];
    if (raw is List) return _listOf(raw);
    // ملخص إجمالي بدل الأيام
    return [
      {
        'day': 'آخر $days يوم',
        'orders': d['orders'] ?? 0,
        'rejected': d['rejected'] ?? 0,
        'delivery_fees': d['delivery_fees'] ?? 0,
        'commission': d['commission'] ?? 0,
      }
    ];
  }

  /// المحلات (قراءة عامة) — للمالك في لوحة الإدارة
  static Future<List<Map<String, dynamic>>> ownerStores() =>
      _list('stores?select=id,name,category,phone,address,notes,is_open,owner_phone&order=name&limit=200');

  static Future<Map<String, dynamic>> ownerAddStore({
    required String name,
    String? phone,
    String? address,
    String? notes,
    String category = 'restaurants',
  }) =>
      _appRpc('owner_add_store', {
        'p_name': name,
        'p_phone': phone,
        'p_address': address,
        'p_notes': notes,
        'p_category': category,
      });

  static Future<Map<String, dynamic>> ownerSetStoreOpen(String storeId, bool open) =>
      _appRpc('owner_set_store_open', {'p_store': storeId, 'p_open': open});

  static Future<Map<String, dynamic>> ownerDeleteStore(String storeId) =>
      _appRpc('owner_delete_store', {'p_store': storeId});

  static String resultText(dynamic r) => _resultText(r);

  static String _resultText(dynamic r) => switch (r?.toString()) {
        'unauthorized' => 'الجلسة انتهت. ادخل تاني.',
        'not_allowed' => 'الحساب ده مش مالك.',
        'no_store' => 'مفيش محل مربوط بالحساب ده.',
        'not_yours' => 'الطلب مش بتاع محلك.',
        'bad_transition' => 'مش مسموح بالتغيير ده دلوقتي.',
        'not_found' => 'مش موجود.',
        _ => 'مش قادرين نكمّل دلوقتي.',
      };
}
