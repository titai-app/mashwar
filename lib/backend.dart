import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'config.dart';
import 'data.dart';
import 'state.dart';

/// الاتصال بالسيرفر (Supabase عبر REST).
/// القراءة (المحلات والأصناف) مفتوحة للجميع، والكتابة (الطلبات) بتحتاج صلاحية.
class Backend {
  static bool get enabled => BackendConfig.enabled;

  static Map<String, String> get _headers => {
        'apikey': BackendConfig.anonKey,
        'Authorization': 'Bearer ${BackendConfig.anonKey}',
        'Content-Type': 'application/json',
      };

  static Uri _rest(String path) => Uri.parse('${BackendConfig.url}/rest/v1/$path');

  static Future<void> init() async {}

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

  /// بيكتب الطلب في القاعدة — طلب لكل محل في السلة.
  /// بيرجع كود الطلب المحلي، أو null لو ماقدرش.
  static Future<String?> pushOrder(Order order) async {
    if (!enabled) return null;
    try {
      for (final st in order.stores) {
        final orderId = _uuid();
        final subtotal = st.items.fold<int>(0, (a, l) => a + l.price * l.qty);
        final res = await http
            .post(
              _rest('orders'),
              headers: {..._headers, 'Prefer': 'return=minimal'},
              body: jsonEncode({
                'id': orderId,
                'store_id': _isUuid(st.id) ? st.id : null,
                'status': 'received',
                'payment_method': 'cash',
                'address': order.address,
                'phone': order.phone,
                'notes': order.notes.isEmpty ? null : order.notes,
                'subtotal': subtotal,
                'delivery_fee': st.fee,
                'total': subtotal + st.fee,
              }),
            )
            .timeout(const Duration(seconds: 15));
        if (res.statusCode >= 300) {
          AppState.instance.backendError = 'HTTP ${res.statusCode}: ${res.body}';
          return null;
        }
        final lines = st.items
            .map((l) => {
                  'order_id': orderId,
                  'name': l.name,
                  'price': l.price,
                  'qty': l.qty,
                })
            .toList();
        if (lines.isNotEmpty) {
          final r2 = await http
              .post(
                _rest('order_items'),
                headers: {..._headers, 'Prefer': 'return=minimal'},
                body: jsonEncode(lines),
              )
              .timeout(const Duration(seconds: 15));
          if (r2.statusCode >= 300) {
            AppState.instance.backendError = 'HTTP ${r2.statusCode}: ${r2.body}';
            return null;
          }
        }
      }
      return order.id;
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
