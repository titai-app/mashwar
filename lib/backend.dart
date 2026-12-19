import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'data.dart';
import 'state.dart';

/// الاتصال بالسيرفر (Supabase).
/// القراءة (المحلات والأصناف) مفتوحة للجميع، والكتابة (الطلبات) بتحتاج صلاحية.
class Backend {
  static bool get enabled => BackendConfig.enabled;

  static SupabaseClient get _client => Supabase.instance.client;

  static Future<void> init() async {
    if (!enabled) return;
    await Supabase.initialize(url: BackendConfig.url, anonKey: BackendConfig.anonKey);
  }

  /// بيقرأ المحلات وأصنافها من القاعدة. بيرجع false لو حصل خطأ.
  static Future<bool> refreshStores() async {
    if (!enabled) return false;
    try {
      final rows = await _client
          .from('stores')
          .select('id, name, category, is_open, delivery_fee, min_order, rating, prep_time, items(id, name, description, price, unit, is_available)')
          .order('name');
      final parsed = <Store>[];
      for (final row in rows as List) {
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

  /// بيكتب الطلب في القاعدة. بيرجع رقم الطلب أو null لو ماقدرش.
  static Future<String?> pushOrder(Order order) async {
    if (!enabled) return null;
    try {
      final firstStore = order.stores.isEmpty ? null : order.stores.first.id;
      final inserted = await _client.from('orders').insert({
        'store_id': firstStore,
        'status': 'received',
        'payment_method': 'cash',
        'address': order.address,
        'phone': order.phone,
        'notes': order.notes,
        'subtotal': order.subtotal,
        'delivery_fee': order.fees,
        'total': order.total,
      }).select('id, code').single();

      final orderId = inserted['id'].toString();
      final lines = <Map<String, dynamic>>[];
      for (final st in order.stores) {
        for (final it in st.items) {
          lines.add({
            'order_id': orderId,
            'name': it.name,
            'price': it.price,
            'qty': it.qty,
          });
        }
      }
      if (lines.isNotEmpty) {
        await _client.from('order_items').insert(lines);
      }
      return inserted['code']?.toString() ?? orderId;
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
