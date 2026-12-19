import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const brand = Color(0xFF2F7D5D);
const brandDark = Color(0xFF1F5C43);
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

/// كل التعامل مع السيرفر من هنا.
class Api {
  static SupabaseClient get c => Supabase.instance.client;
  static String? get uid => c.auth.currentUser?.id;

  static Future<String> myRole() async {
    if (uid == null) return 'customer';
    try {
      final row = await c.from('profiles').select('role').eq('id', uid!).maybeSingle();
      return (row?['role'] as String?) ?? 'customer';
    } catch (_) {
      return 'customer';
    }
  }

  static Future<void> ensureProfile({String? name, String? phone}) async {
    final user = c.auth.currentUser;
    if (user == null) return;
    try {
      await c.from('profiles').insert({
        'id': user.id,
        'phone': (phone == null || phone.isEmpty) ? null : phone,
        'name': (name == null || name.isEmpty) ? user.email : name,
      });
    } catch (_) {}
  }

  static Future<List<Map<String, dynamic>>> myStores() async {
    if (uid == null) return [];
    final rows = await c.from('stores').select().eq('owner_id', uid!).order('name');
    return rows.cast<Map<String, dynamic>>();
  }

  static Future<List<Map<String, dynamic>>> freeStores() async {
    final rows = await c.from('stores').select().filter('owner_id', 'is', null).order('name');
    return rows.cast<Map<String, dynamic>>();
  }

  static Future<void> claimStore(String storeId) async {
    if (uid == null) return;
    await c.from('stores').update({'owner_id': uid}).eq('id', storeId);
  }

  static Future<List<Map<String, dynamic>>> allStores() async {
    final rows = await c.from('stores').select().order('name');
    return rows.cast<Map<String, dynamic>>();
  }

  static Future<List<Map<String, dynamic>>> ordersForStores(List<String> storeIds) async {
    if (storeIds.isEmpty) return [];
    final rows = await c
        .from('orders')
        .select()
        .inFilter('store_id', storeIds)
        .order('created_at', ascending: false)
        .limit(100);
    return rows.cast<Map<String, dynamic>>();
  }

  static Future<List<Map<String, dynamic>>> allOrders() async {
    final rows = await c.from('orders').select().order('created_at', ascending: false).limit(200);
    return rows.cast<Map<String, dynamic>>();
  }

  static Future<List<Map<String, dynamic>>> orderItems(String orderId) async {
    final rows = await c.from('order_items').select().eq('order_id', orderId);
    return rows.cast<Map<String, dynamic>>();
  }

  static Future<void> setStatus(String orderId, String status) async {
    await c.from('orders').update({'status': status}).eq('id', orderId);
  }

  static Future<List<Map<String, dynamic>>> itemsOf(String storeId) async {
    final rows = await c.from('items').select().eq('store_id', storeId).order('name');
    return rows.cast<Map<String, dynamic>>();
  }

  static Future<void> saveItem({
    String? id,
    required String storeId,
    required String name,
    String? description,
    required int price,
    required String unit,
    required bool available,
  }) async {
    final data = {
      'store_id': storeId,
      'name': name,
      'description': description,
      'price': price,
      'unit': unit,
      'is_available': available,
    };
    if (id == null) {
      await c.from('items').insert(data);
    } else {
      await c.from('items').update(data).eq('id', id);
    }
  }

  static Future<void> deleteItem(String id) async {
    await c.from('items').delete().eq('id', id);
  }

  static Future<void> addStore({
    required String name,
    required String category,
    String? phone,
    String? address,
    required int fee,
    required int minOrder,
    String? prepTime,
  }) async {
    await c.from('stores').insert({
      'name': name,
      'category': category,
      'phone': phone,
      'address': address,
      'delivery_fee': fee,
      'min_order': minOrder,
      'prep_time': prepTime,
      'is_open': true,
    });
  }

  static Future<void> setOpen(String id, bool open) async {
    await c.from('stores').update({'is_open': open}).eq('id', id);
  }

  static Future<void> deleteStore(String id) async {
    await c.from('stores').delete().eq('id', id);
  }
}
