import 'package:flutter/material.dart';

import 'api.dart';

class Dashboard extends StatefulWidget {
  final VoidCallback onLogout;
  const Dashboard({super.key, required this.onLogout});

  @override
  State<Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<Dashboard> {
  bool loading = true;
  String? error;
  String role = 'customer';
  String tab = 'orders';

  List<Map<String, dynamic>> myStores = [];
  List<Map<String, dynamic>> freeStores = [];
  List<Map<String, dynamic>> allStores = [];
  List<Map<String, dynamic>> orders = [];
  List<Map<String, dynamic>> allOrders = [];
  List<Map<String, dynamic>> items = [];
  Map<String, List<Map<String, dynamic>>> orderLines = {};
  Map<String, String> customerNames = {};
  List<Map<String, dynamic>> report = [];
  List<Map<String, dynamic>> pendingCouriers = [];
  String? storeId;
  bool blocked = false;

  bool get isOwner => role == 'owner';
  bool get isCourier => role == 'courier';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      role = await Api.myRole();
      blocked = await Api.iAmBlocked();
      if (blocked) return;
      myStores = await Api.myStores();
      freeStores = await Api.freeStores();
      if (myStores.isNotEmpty && (storeId == null || !myStores.any((s) => s['id'] == storeId))) {
        storeId = myStores.first['id'] as String;
      }
      if (isCourier) {
        orders = await Api.courierOrders();
      } else {
        await _loadOrders();
        await _loadItems();
      }
      if (isOwner) {
        allStores = await Api.allStores();
        allOrders = await Api.allOrders();
        try {
          report = await Api.dailyReport();
        } catch (_) {
          report = [];
        }
        try {
          pendingCouriers = await Api.pendingCouriers();
        } catch (_) {
          pendingCouriers = [];
        }
      }
    } catch (e) {
      error = e.toString();
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _loadOrders() async {
    if (storeId == null) {
      orders = [];
      orderLines = {};
      return;
    }
    orders = await Api.ordersForStores([storeId!]);
    final ids = orders.map((o) => o['id'].toString()).toList();
    orderLines = await Api.orderLines(ids);
    final wanted = ids.take(25).toList();
    final got = await Future.wait(wanted.map((id) async => MapEntry(id, await Api.customerName(id))));
    customerNames = {for (final e in got) if (e.value != null) e.key: e.value!};
  }

  Future<void> _loadItems() async {
    items = storeId == null ? [] : await Api.itemsOf(storeId!);
  }

  Future<void> _setStatus(String orderId, String status) async {
    try {
      await Api.setStatus(orderId, status);
      await _loadOrders();
      if (isOwner) allOrders = await Api.allOrders();
      setState(() {});
    } catch (e) {
      _snack('ماحصلش: $e');
    }
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final tabs = <MapEntry<String, String>>[
      if (!isCourier) const MapEntry('orders', 'الطلبات'),
      if (isCourier) const MapEntry('courier', 'طلبات التوصيل'),
      if (!isCourier) const MapEntry('items', 'الأصناف'),
      if (isOwner) const MapEntry('owner', 'لوحة المالك'),
    ];
    if (blocked) {
      return Scaffold(
        appBar: AppBar(backgroundColor: brand, foregroundColor: Colors.white, title: const Text('مشوار — المحلات')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.block, size: 56, color: Color(0xFFB3261E)),
                const SizedBox(height: 14),
                const Text('حسابك موقوف', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                const Text('الحساب ده متوقف من إدارة التطبيق. كلّم خدمة العملاء لو في مشكلة.',
                    textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: Color(0xFF5B6B63))),
                const SizedBox(height: 18),
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: brand),
                  onPressed: () async {
                    await Api.logout();
                    widget.onLogout();
                  },
                  child: const Text('خروج'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        backgroundColor: brand,
        foregroundColor: Colors.white,
        title: Text(
          isOwner ? 'مشوار — صاحب التطبيق' : 'مشوار — المحلات',
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17),
        ),
        actions: [
          IconButton(onPressed: _load, icon: const Icon(Icons.refresh), tooltip: 'تحديث'),
          IconButton(
            onPressed: () async {
              await Api.logout();
              widget.onLogout();
            },
            icon: const Icon(Icons.logout),
            tooltip: 'خروج',
          ),
        ],
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                if (myStores.length > 1)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: DropdownButtonFormField<String>(
                      value: storeId,
                      decoration: const InputDecoration(labelText: 'المحل', border: OutlineInputBorder()),
                      items: myStores
                          .map((s) => DropdownMenuItem(
                                value: s['id'] as String,
                                child: Text(s['name'] as String? ?? ''),
                              ))
                          .toList(),
                      onChanged: (v) async {
                        setState(() => storeId = v);
                        await _loadOrders();
                        await _loadItems();
                        setState(() {});
                      },
                    ),
                  ),
                if (isOwner)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: Row(
                      children: tabs
                          .map((t) => Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 3),
                                  child: GestureDetector(
                                    onTap: () => setState(() => tab = t.key),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(vertical: 11),
                                      decoration: BoxDecoration(
                                        color: tab == t.key ? brand : Colors.white,
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(color: const Color(0xFFDCE7E1)),
                                      ),
                                      child: Text(t.value,
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w700,
                                              color: tab == t.key ? Colors.white : brandDark)),
                                    ),
                                  ),
                                ),
                              ))
                          .toList(),
                    ),
                  ),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text('خطأ في الاتصال: $error',
                        style: const TextStyle(color: Colors.red, fontSize: 12.5)),
                  ),
                Expanded(child: _body()),
              ],
            ),
    );
  }

  Widget _body() {
    if (isOwner && tab == 'owner') return _ownerTab();
    if (tab == 'courier') return _courierTab();
    if (tab == 'items') return _itemsTab();
    return _ordersTab();
  }

  // ================= الطلبات =================
  Widget _ordersTab() {
    if (myStores.isEmpty) return _claimTab();
    if (orders.isEmpty) {
      return const Center(
        child: Text('مفيش طلبات لحد دلوقتي', style: TextStyle(color: Color(0xFF5B6B63))),
      );
    }
    return RefreshIndicator(
      onRefresh: () async {
        await _loadOrders();
        setState(() {});
      },
      child: ListView.builder(
        padding: const EdgeInsets.all(14),
        itemCount: orders.length,
        itemBuilder: (c, i) => _orderCard(orders[i], showStore: false),
      ),
    );
  }

  Widget _claimTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text('حسابك مش مربوط بمحل لسه',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: brandDark)),
        const SizedBox(height: 6),
        const Text('لو المحل بتاعك موجود في التطبيق، اختاره من القائمة واربطه بحسابك.',
            style: TextStyle(fontSize: 13.5, color: Color(0xFF5B6B63))),
        const SizedBox(height: 16),
        ...freeStores.map((s) => Card(
              child: ListTile(
                title: Text(s['name'] as String? ?? ''),
                subtitle: Text(categoryLabels[s['category']] ?? ''),
                trailing: TextButton(
                  onPressed: () async {
                    try {
                      await Api.claimStore(s['id'] as String);
                      await _load();
                    } catch (e) {
                      _snack('ماحصلش: $e');
                    }
                  },
                  child: const Text('ده محلي'),
                ),
              ),
            )),
        if (freeStores.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 12),
            child: Text('مفيش محلات متاحة للربط. صاحب التطبيق يضيف محل من لوحة المالك.',
                style: TextStyle(fontSize: 13, color: Color(0xFF5B6B63))),
          ),
      ],
    );
  }

  Widget _orderCard(Map<String, dynamic> o, {required bool showStore}) {
    final status = o['status'] as String? ?? 'received';
    final lines = orderLines[o['id'].toString()] ?? [];
    final created = DateTime.tryParse(o['created_at']?.toString() ?? '')?.toLocal();
    final time = created == null
        ? ''
        : '${created.day}/${created.month} ${created.hour.toString().padLeft(2, '0')}:${created.minute.toString().padLeft(2, '0')}';
    final storeName = showStore
        ? (allStores.firstWhere((s) => s['id'] == o['store_id'], orElse: () => {})['name'] as String? ?? '')
        : '';

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text('#${o['code']}',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: brandDark)),
                const SizedBox(width: 8),
                _chip(status),
                const Spacer(),
                Text(time, style: const TextStyle(fontSize: 11.5, color: Color(0xFF7A8A82))),
              ],
            ),
            if (storeName.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(storeName, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
              ),
            const SizedBox(height: 8),
            ...lines.map((l) => Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Row(
                    children: [
                      Text('${l['qty']}× ', style: const TextStyle(fontWeight: FontWeight.w700)),
                      Expanded(child: Text(l['name']?.toString() ?? '', style: const TextStyle(fontSize: 13.5))),
                      Text('${l['price']} ج', style: const TextStyle(fontSize: 13.5)),
                    ],
                  ),
                )),
            const Divider(height: 18),
            Text('الإجمالي: ${o['total']} ج   •   كاش عند التسليم',
                style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text('${o['address'] ?? ''}  •  ${o['phone'] ?? ''}',
                style: const TextStyle(fontSize: 12.5, color: Color(0xFF5B6B63))),
            if ((o['notes']?.toString() ?? '').isNotEmpty)
              Text('ملاحظات: ${o['notes']}',
                  style: const TextStyle(fontSize: 12.5, color: Color(0xFF5B6B63))),
            if (customerNames[o['id'].toString()] != null)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text('العميل: ${customerNames[o['id'].toString()]}',
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: brandDark)),
              ),
            if ((o['custom_request']?.toString() ?? '').isNotEmpty)
              Container(
                margin: const EdgeInsets.only(top: 8),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF4E5),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFF0C88A)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('طلب خارج الموجود',
                        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Color(0xFF8A5A12))),
                    const SizedBox(height: 3),
                    Text(o['custom_request'].toString(), style: const TextStyle(fontSize: 13.5)),
                    if (status == 'received' || status == 'preparing')
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: TextButton(
                          onPressed: () => _customPriceDialog(o['id'].toString(), o['custom_request'].toString()),
                          child: const Text('حدد سعر للطلب الحر (اختياري)',
                              style: TextStyle(fontSize: 12.5, color: brand)),
                        ),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              children: _actions(o['id'] as String, status),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _actions(String id, String status) {
    switch (status) {
      case 'received':
        return [
          _btn('قبول الطلب', () => _setStatus(id, 'preparing')),
          _btn('رفض', () => _setStatus(id, 'canceled'), danger: true),
        ];
      case 'preparing':
        return [
          _btn('في الطريق', () => _setStatus(id, 'on_the_way')),
          _btn('رفض', () => _setStatus(id, 'canceled'), danger: true),
        ];
      case 'on_the_way':
        return [_btn('تم التسليم', () => _setStatus(id, 'delivered'))];
      default:
        return const [];
    }
  }

  Widget _btn(String label, VoidCallback onTap, {bool danger = false}) {
    return FilledButton(
      onPressed: onTap,
      style: FilledButton.styleFrom(
        backgroundColor: danger ? const Color(0xFFB3261E) : brand,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      ),
      child: Text(label, style: const TextStyle(fontSize: 13.5)),
    );
  }

  Widget _chip(String status) {
    final color = status == 'canceled'
        ? const Color(0xFFB3261E)
        : status == 'delivered'
            ? const Color(0xFF1E6E4E)
            : status == 'on_the_way'
                ? const Color(0xFF1565C0)
                : const Color(0xFFC98A12);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(color: color.withOpacity(0.12), borderRadius: BorderRadius.circular(20)),
      child: Text(statusLabels[status] ?? status,
          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: color)),
    );
  }

  // ================= الأصناف =================
  Widget _itemsTab() {
    if (storeId == null) return _claimTab();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Row(
            children: [
              const Expanded(
                child: Text('أصناف وأسعار المحل', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
              ),
              FilledButton.icon(
                onPressed: () => _itemDialog(null),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('صنف جديد'),
                style: FilledButton.styleFrom(backgroundColor: brand),
              ),
            ],
          ),
        ),
        Expanded(
          child: items.isEmpty
              ? const Center(child: Text('مفيش أصناف لسه — ضيف أول صنف', style: TextStyle(color: Color(0xFF5B6B63))))
              : ListView.builder(
                  padding: const EdgeInsets.all(14),
                  itemCount: items.length,
                  itemBuilder: (c, i) {
                    final it = items[i];
                    final available = it['is_available'] != false;
                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        title: Text(it['name'] as String? ?? ''),
                        subtitle: Text(
                          '${it['price']} ج / ${it['unit'] ?? ''}${available ? '' : '  •  متوقف'}',
                          style: TextStyle(color: available ? const Color(0xFF5B6B63) : Colors.red),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(Icons.edit, size: 20, color: brandDark),
                              onPressed: () => _itemDialog(it),
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete_outline, size: 20, color: Color(0xFFB3261E)),
                              onPressed: () async {
                                try {
                                  await Api.deleteItem(it['id'] as String);
                                  await _loadItems();
                                  setState(() {});
                                } catch (e) {
                                  _snack('ماحصلش: $e');
                                }
                              },
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Future<void> _itemDialog(Map<String, dynamic>? item) async {
    final name = TextEditingController(text: item?['name']?.toString() ?? '');
    final price = TextEditingController(text: item?['price']?.toString() ?? '');
    final unit = TextEditingController(text: item?['unit']?.toString() ?? 'قطعة');
    final desc = TextEditingController(text: item?['description']?.toString() ?? '');
    bool available = item?['is_available'] != false;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSt) => AlertDialog(
          title: Text(item == null ? 'صنف جديد' : 'تعديل الصنف'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                    controller: name,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(labelText: 'اسم الصنف')),
                TextField(
                    controller: price,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'السعر (جنيه)')),
                TextField(
                    controller: unit,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(labelText: 'الوحدة')),
                TextField(controller: desc, decoration: const InputDecoration(labelText: 'وصف (اختياري)')),
                SwitchListTile(
                  value: available,
                  onChanged: (v) => setSt(() => available = v),
                  title: const Text('متاح للطلب', style: TextStyle(fontSize: 14)),
                  contentPadding: EdgeInsets.zero,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: brand),
              onPressed: () async {
                final p = int.tryParse(price.text.trim());
                if (name.text.trim().isEmpty || p == null) {
                  _snack('اكتب الاسم والسعر');
                  return;
                }
                try {
                  await Api.saveItem(
                    id: item?['id'] as String?,
                    storeId: storeId!,
                    name: name.text.trim(),
                    description: desc.text.trim().isEmpty ? null : desc.text.trim(),
                    price: p,
                    unit: unit.text.trim().isEmpty ? 'قطعة' : unit.text.trim(),
                    available: available,
                  );
                  Navigator.pop(ctx);
                  await _loadItems();
                  setState(() {});
                } catch (e) {
                  _snack('ماحصلش: $e');
                }
              },
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
  }

  // ================= الدليفري =================
  Future<void> _courierLoad() async {
    final rows = await Api.courierOrders();
    setState(() {
      orders = rows;
      allOrders = rows;
    });
  }

  Widget _courierTab() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Row(
            children: [
              const Expanded(
                child: Text('طلبات جاهزة للتوصيل',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: brandDark)),
              ),
              IconButton(onPressed: _courierLoad, icon: const Icon(Icons.refresh)),
            ],
          ),
        ),
        Expanded(
          child: orders.isEmpty
              ? const Center(child: Text('مفيش طلبات متاحة دلوقتي', style: TextStyle(color: Color(0xFF5B6B63))))
              : ListView.builder(
                  padding: const EdgeInsets.all(14),
                  itemCount: orders.length,
                  itemBuilder: (c, i) {
                    final o = orders[i];
                    final id = o['id'].toString();
                    final mine = o['courier_id'] != null && o['courier_id'].toString() == Session.uid;
                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text('#${o['code']}', style: const TextStyle(fontWeight: FontWeight.w800, color: brandDark)),
                                const SizedBox(width: 8),
                                _chip(o['status'] as String? ?? 'received'),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text('${o['address'] ?? ''}  •  ${o['phone'] ?? ''}',
                                style: const TextStyle(fontSize: 12.5, color: Color(0xFF5B6B63))),
                            Text('الإجمالي: ${o['total']} ج  •  كاش عند التسليم',
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                            const SizedBox(height: 10),
                            Wrap(spacing: 8, children: [
                              if (!mine)
                                _btn('استلم الطلب', () async {
                                  await Api.takeOrder(id, courierName: Session.email);
                                  await _courierLoad();
                                }),
                              if (mine) ...[
                                _btn('تم التسليم', () async {
                                  await Api.setStatus(id, 'delivered');
                                  await _courierLoad();
                                }),
                                _btn('سيب الطلب', () async {
                                  await Api.releaseOrder(id);
                                  await _courierLoad();
                                }, danger: true),
                              ],
                            ]),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Future<void> _customPriceDialog(String orderId, String name) async {
    final price = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('سعر الطلب الحر'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(name, style: const TextStyle(fontSize: 13.5)),
            const SizedBox(height: 10),
            TextField(
              controller: price,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'السعر (جنيه)'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: brand),
            onPressed: () async {
              final p = int.tryParse(price.text.trim());
              if (p == null) {
                _snack('اكتب سعر صحيح');
                return;
              }
              try {
                await Api.addCustomPrice(orderId, name, p);
                Navigator.pop(ctx);
                await _loadOrders();
                setState(() {});
              } catch (e) {
                _snack('ماحصلش: $e');
              }
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
  }

  // ================= لوحة المالك =================
  Widget _ownerTab() {
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Row(
          children: [
            const Expanded(
              child: Text('إدارة المحلات', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: brandDark)),
            ),
            FilledButton.icon(
              onPressed: _storeDialog,
              icon: const Icon(Icons.add_business, size: 18),
              label: const Text('محل جديد'),
              style: FilledButton.styleFrom(backgroundColor: brand),
            ),
          ],
        ),
        const SizedBox(height: 10),
        ...allStores.map((s) {
          final open = s['is_open'] != false;
          return Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              title: Text(s['name'] as String? ?? ''),
              subtitle: Text(
                  '${categoryLabels[s['category']] ?? ''}  •  ${s['delivery_fee']} ج توصيل  •  عمولة ${s['commission_pct'] ?? 10}%  •  ${s['is_active'] == false ? 'موقوف' : 'شغال'}'),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Switch(
                    value: open,
                    activeColor: brand,
                    onChanged: (v) async {
                      try {
                        await Api.setOpen(s['id'] as String, v);
                        await _load();
                      } catch (e) {
                        _snack('ماحصلش: $e');
                      }
                    },
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete_outline, color: Color(0xFFB3261E)),
                    onPressed: () async {
                      try {
                        await Api.deleteStore(s['id'] as String);
                        await _load();
                      } catch (e) {
                        _snack('ماحصلش: $e');
                      }
                    },
                  ),
                ],
              ),
            ),
          );
        }),
        const SizedBox(height: 18),
        const Text('حسابات دليفري مستنية موافقة',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: brandDark)),
        const SizedBox(height: 8),
        if (pendingCouriers.isEmpty)
          const Padding(
            padding: EdgeInsets.only(bottom: 6),
            child: Text('مفيش حسابات مستنية', style: TextStyle(color: Color(0xFF5B6B63), fontSize: 12.5)),
          )
        else
          ...pendingCouriers.map((c) => Card(
                margin: const EdgeInsets.only(bottom: 6),
                child: ListTile(
                  title: Text(c['name']?.toString() ?? 'دليفري'),
                  subtitle: Text('${c['phone'] ?? ''}  •  ${c['address'] ?? ''}',
                      style: const TextStyle(fontSize: 12)),
                  trailing: FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: brand),
                    onPressed: () async {
                      try {
                        await Api.approveAccount(c['id'].toString(), true);
                        await _load();
                      } catch (e) {
                        _snack('ماحصلش: $e');
                      }
                    },
                    child: const Text('موافقة'),
                  ),
                ),
              )),
        const SizedBox(height: 18),
        const Text('التقرير اليومي', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: brandDark)),
        const SizedBox(height: 8),
        if (report.isEmpty)
          const Padding(
            padding: EdgeInsets.only(bottom: 6),
            child: Text('مفيش بيانات كفاية لسه', style: TextStyle(color: Color(0xFF5B6B63), fontSize: 12.5)),
          )
        else
          ...report.map((r) => Card(
                margin: const EdgeInsets.only(bottom: 6),
                child: Padding(
                  padding: const EdgeInsets.all(11),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 74,
                        child: Text(r['day']?.toString() ?? '',
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                      ),
                      Expanded(
                        child: Text(
                          'طلبات ${r['orders']} · عمولة ${r['commission']} ج · توصيل ${r['delivery_fees']} ج · مرفوض ${r['rejected']}',
                          style: const TextStyle(fontSize: 12, color: Color(0xFF3F4A44)),
                        ),
                      ),
                    ],
                  ),
                ),
              )),
        const SizedBox(height: 18),
        const Text('كل الطلبات على التطبيق',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: brandDark)),
        const SizedBox(height: 8),
        if (allOrders.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text('مفيش طلبات لسه', style: TextStyle(color: Color(0xFF5B6B63))),
          ),
        ...allOrders.map((o) {
          final storeName =
              allStores.firstWhere((s) => s['id'] == o['store_id'], orElse: () => {})['name'] as String? ?? '';
          return Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading: Text('#${o['code']}', style: const TextStyle(fontWeight: FontWeight.w800, color: brandDark)),
              title: Text(storeName.isEmpty ? 'محل محذوف' : storeName),
              subtitle: Text('${o['total']} ج  •  ${o['address'] ?? ''}'),
              trailing: _chip(o['status'] as String? ?? 'received'),
            ),
          );
        }),
      ],
    );
  }

  Future<void> _storeDialog() async {
    final name = TextEditingController();
    final phone = TextEditingController();
    final address = TextEditingController();
    final fee = TextEditingController(text: '10');
    final minOrder = TextEditingController(text: '30');
    final prep = TextEditingController(text: '30 دقيقة');
    String category = 'restaurants';

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSt) => AlertDialog(
          title: const Text('محل جديد'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                    controller: name,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(labelText: 'اسم المحل')),
                DropdownButtonFormField<String>(
                  value: category,
                  decoration: const InputDecoration(labelText: 'النوع'),
                  items: categoryLabels.entries
                      .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
                      .toList(),
                  onChanged: (v) => setSt(() => category = v ?? 'restaurants'),
                ),
                TextField(controller: phone, decoration: const InputDecoration(labelText: 'تليفون المحل')),
                TextField(
                    controller: address,
                    keyboardType: TextInputType.streetAddress,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(labelText: 'العنوان')),
                TextField(
                    controller: fee,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'سعر التوصيل (جنيه)')),
                TextField(
                    controller: minOrder,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'أقل قيمة للطلب (جنيه)')),
                TextField(controller: prep, decoration: const InputDecoration(labelText: 'وقت التحضير')),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: brand),
              onPressed: () async {
                if (name.text.trim().isEmpty) {
                  _snack('اكتب اسم المحل');
                  return;
                }
                try {
                  await Api.addStore(
                    name: name.text.trim(),
                    category: category,
                    phone: phone.text.trim(),
                    address: address.text.trim(),
                    fee: int.tryParse(fee.text.trim()) ?? 10,
                    minOrder: int.tryParse(minOrder.text.trim()) ?? 0,
                    prepTime: prep.text.trim(),
                  );
                  Navigator.pop(ctx);
                  await _load();
                } catch (e) {
                  _snack('ماحصلش: $e');
                }
              },
              child: const Text('إضافة'),
            ),
          ],
        ),
      ),
    );
  }
}
