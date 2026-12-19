import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth.dart';
import 'backend.dart';
import 'data.dart';

class CartLine {
  final String storeId;
  final String itemId;
  int qty;
  CartLine(this.storeId, this.itemId, this.qty);

  Map<String, dynamic> toJson() => {'s': storeId, 'i': itemId, 'q': qty};
  factory CartLine.fromJson(Map<String, dynamic> j) =>
      CartLine(j['s'] as String, j['i'] as String, (j['q'] as num).toInt());
}

class OrderLine {
  final String name;
  final int price;
  final int qty;
  final String? itemId;
  OrderLine(this.name, this.price, this.qty, [this.itemId]);
  Map<String, dynamic> toJson() => {'n': name, 'p': price, 'q': qty, 'id': itemId};
  factory OrderLine.fromJson(Map<String, dynamic> j) =>
      OrderLine(j['n'] as String, (j['p'] as num).toInt(), (j['q'] as num).toInt(), j['id'] as String?);
}

class OrderStore {
  final String id;
  final String name;
  final int fee;
  final List<OrderLine> items;
  OrderStore(this.id, this.name, this.fee, this.items);
  Map<String, dynamic> toJson() => {
        'id': id, 'name': name, 'fee': fee,
        'items': items.map((e) => e.toJson()).toList(),
      };
  factory OrderStore.fromJson(Map<String, dynamic> j) => OrderStore(
        j['id'] as String,
        j['name'] as String,
        (j['fee'] as num).toInt(),
        (j['items'] as List).map((e) => OrderLine.fromJson(e as Map<String, dynamic>)).toList(),
      );
}

class Order {
  final String id;
  final String type; // delivery | parcel
  DateTime placedAt;
  final List<OrderStore> stores;
  final int subtotal;
  final int fees;
  final int total;
  final String address;
  final String phone;
  final String notes;
  final String? parcelFrom;
  final String? parcelTo;
  final String? parcelSize;
  String? remoteCode;
  String? remoteId;
  int? remoteTotal;
  String? remoteStatus;

  Order({
    required this.id, required this.type, required this.placedAt,
    this.stores = const [], this.subtotal = 0, this.fees = 0, required this.total,
    this.address = '', this.phone = '', this.notes = '',
    this.parcelFrom, this.parcelTo, this.parcelSize, this.remoteCode,
    this.remoteId, this.remoteTotal, this.remoteStatus,
  });

  int get step {
    final mins = DateTime.now().difference(placedAt).inSeconds;
    if (mins >= 150) return 3;
    if (mins >= 60) return 2;
    if (mins >= 15) return 1;
    return 0;
  }

  void fastForward() {
    const target = [15, 60, 150, 150];
    final next = step >= 3 ? 150 : target[step + 1];
    placedAt = DateTime.now().subtract(Duration(seconds: next + 1));
  }

  Map<String, dynamic> toJson() => {
        'id': id, 'type': type, 'placedAt': placedAt.millisecondsSinceEpoch,
        'stores': stores.map((e) => e.toJson()).toList(),
        'subtotal': subtotal, 'fees': fees, 'total': total,
        'address': address, 'phone': phone, 'notes': notes,
        'from': parcelFrom, 'to': parcelTo, 'size': parcelSize, 'remote': remoteCode,
        'rid': remoteId, 'rtotal': remoteTotal, 'rstatus': remoteStatus,
      };

  factory Order.fromJson(Map<String, dynamic> j) => Order(
        id: j['id'] as String,
        type: j['type'] as String,
        placedAt: DateTime.fromMillisecondsSinceEpoch((j['placedAt'] as num).toInt()),
        stores: (j['stores'] as List? ?? [])
            .map((e) => OrderStore.fromJson(e as Map<String, dynamic>))
            .toList(),
        subtotal: (j['subtotal'] as num? ?? 0).toInt(),
        fees: (j['fees'] as num? ?? 0).toInt(),
        total: (j['total'] as num).toInt(),
        address: j['address'] as String? ?? '',
        phone: j['phone'] as String? ?? '',
        notes: j['notes'] as String? ?? '',
        parcelFrom: j['from'] as String?,
        parcelTo: j['to'] as String?,
        parcelSize: j['size'] as String?,
        remoteCode: j['remote'] as String?,
        remoteId: j['rid'] as String?,
        remoteTotal: (j['rtotal'] as num?)?.toInt(),
        remoteStatus: j['rstatus'] as String?,
      );
}

class AppState extends ChangeNotifier {
  static final AppState instance = AppState._();
  AppState._();

  final List<CartLine> cart = [];
  String? userName;
  String? userPhone;
  bool signedIn = false;
  Order? order;
  bool backendOnline = false;
  Map<String, String> customRequests = {};
  String? backendError;
  String address = '';
  String phone = '';
  bool ready = false;
  bool ownerMode = false;
  String role = 'customer'; // customer | merchant | courier | owner

  static const demoCode = '1234';

  Future<void> load() async {
    final sp = await SharedPreferences.getInstance();
    userName = sp.getString('user_name');
    userPhone = sp.getString('user_phone');
    signedIn = sp.getBool('session') ?? false;
    ownerMode = sp.getBool('owner_mode') ?? false;
    role = sp.getString('role') ?? 'customer';
    address = sp.getString('address') ?? '';
    phone = sp.getString('phone') ?? '';
    final cartRaw = sp.getString('cart');
    if (cartRaw != null) {
      final list = jsonDecode(cartRaw) as List;
      cart
        ..clear()
        ..addAll(list.map((e) => CartLine.fromJson(e as Map<String, dynamic>)));
    }
    final customRaw = sp.getString('custom');
    if (customRaw != null) {
      customRequests = Map<String, String>.from(jsonDecode(customRaw) as Map);
    }
    final orderRaw = sp.getString('order');
    if (orderRaw != null) {
      order = Order.fromJson(jsonDecode(orderRaw) as Map<String, dynamic>);
    }
    ready = true;
    notifyListeners();
    if (Backend.enabled) {
      backendOnline = await Backend.refreshStores();
      notifyListeners();
    }
  }

  Future<void> _save() async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString('cart', jsonEncode(cart.map((e) => e.toJson()).toList()));
    if (order != null) {
      await sp.setString('order', jsonEncode(order!.toJson()));
    }
    await sp.setString('custom', jsonEncode(customRequests));
    await sp.setString('address', address);
    await sp.setString('phone', phone);
    await sp.setBool('session', signedIn);
    await sp.setBool('owner_mode', ownerMode);
    await sp.setString('role', role);
    if (userName != null) await sp.setString('user_name', userName!);
    if (userPhone != null) await sp.setString('user_phone', userPhone!);
  }

  Future<void> signIn(String name, String phoneNumber, {String? newRole}) async {
    if (newRole != null) role = newRole;
    userName = name;
    userPhone = phoneNumber;
    phone = phoneNumber;
    signedIn = true;
    await _save();
    notifyListeners();
  }

  Future<void> signOut() async {
    await Auth.logout();
    ownerMode = false;
    role = 'customer';
    signedIn = false;
    await _save();
    notifyListeners();
  }

  // ---- cart ----
  int qtyOf(String storeId, String itemId) {
    for (final l in cart) {
      if (l.storeId == storeId && l.itemId == itemId) return l.qty;
    }
    return 0;
  }

  void setQty(String storeId, String itemId, int qty) {
    final i = cart.indexWhere((l) => l.storeId == storeId && l.itemId == itemId);
    if (qty <= 0) {
      if (i >= 0) cart.removeAt(i);
    } else if (i >= 0) {
      cart[i].qty = qty;
    } else {
      cart.add(CartLine(storeId, itemId, qty));
    }
    _save();
    notifyListeners();
  }

  void addItem(String storeId, String itemId) =>
      setQty(storeId, itemId, qtyOf(storeId, itemId) + 1);

  List<CartLine> get validLines => cart
      .where((l) => itemById(storeById(l.storeId), l.itemId) != null)
      .toList();

  int get count => validLines.fold(0, (a, b) => a + b.qty);

  int get subtotal => validLines.fold(
      0, (a, l) => a + itemById(storeById(l.storeId), l.itemId)!.price * l.qty);

  List<String> get storeIds {
    final ids = <String>[];
    for (final l in validLines) {
      if (!ids.contains(l.storeId)) ids.add(l.storeId);
    }
    return ids;
  }

  int get fees =>
      storeIds.fold(0, (a, id) => a + storeById(id).fee);

  int get total => subtotal + fees;

  List<CartLine> linesOf(String storeId) =>
      validLines.where((l) => l.storeId == storeId).toList();

  void clearCart() {
    cart.clear();
    _save();
    notifyListeners();
  }

  String customOf(String storeId) => customRequests[storeId] ?? '';

  void setCustom(String storeId, String text) {
    if (text.trim().isEmpty) {
      customRequests.remove(storeId);
    } else {
      customRequests[storeId] = text.trim();
    }
    _save();
    notifyListeners();
  }

  Future<void> placeDelivery(String addr, String phoneNumber, String notes) async {
    final os = <OrderStore>[];
    for (final sid in storeIds) {
      final s = storeById(sid);
      os.add(OrderStore(
        s.id, s.name, s.fee,
        linesOf(sid)
            .map((l) {
              final it = itemById(s, l.itemId)!;
              return OrderLine(it.name, it.price, l.qty, l.itemId);
            })
            .toList(),
      ));
    }
    order = Order(
      id: (1000 + DateTime.now().millisecondsSinceEpoch % 9000).toString(),
      type: 'delivery',
      placedAt: DateTime.now(),
      stores: os,
      subtotal: subtotal,
      fees: fees,
      total: total,
      address: addr,
      phone: phoneNumber,
      notes: notes,
    );
    address = addr;
    phone = phoneNumber;
    cart.clear();
    await _save();
    notifyListeners();
    if (Backend.enabled) {
      final created = await Backend.pushOrder(order!);
      if (created != null) {
        order!.remoteId = created['id']?.toString();
        order!.remoteCode = created['code']?.toString();
        order!.remoteTotal = (created['total'] as num?)?.toInt();
        order!.remoteStatus = created['status']?.toString();
        backendOnline = true;
      } else {
        backendOnline = false;
      }
      await _save();
      notifyListeners();
    }
  }

  Future<void> placeParcel(String from, String to, String phoneNumber, String size, int price, String notes) async {
    order = Order(
      id: (1000 + DateTime.now().millisecondsSinceEpoch % 9000).toString(),
      type: 'parcel',
      placedAt: DateTime.now(),
      total: price,
      parcelFrom: from,
      parcelTo: to,
      phone: phoneNumber,
      parcelSize: size,
      notes: notes,
    );
    await _save();
    notifyListeners();
  }

  Future<void> saveOrder() async {
    await _save();
    notifyListeners();
  }
}
