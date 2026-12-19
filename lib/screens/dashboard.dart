import 'package:flutter/material.dart';

import '../api.dart';
import '../data.dart';
import '../config.dart';

/// لوحة المحل وصاحب التطبيق — كلها على العقد الجديد بالتوكن.
class Dashboard extends StatefulWidget {
  final VoidCallback onLogout;
  const Dashboard({super.key, required this.onLogout});

  @override
  State<Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<Dashboard> {
  bool loading = true;
  bool pendingApproval = false;
  String? error;
  String role = 'merchant';
  int tab = 0;

  List<Map<String, dynamic>> orders = [];
  List<Map<String, dynamic>> items = [];
  String? storeId;
  String? storeName;
  bool? storeOpen;
  String? storeAddress;
  List<Map<String, dynamic>> accounts = [];
  List<Map<String, dynamic>> storesList = [];
  bool accountsPendingOnly = true;
  List<Map<String, dynamic>> report = [];

  bool get isOwner => role == 'owner';

  @override
  void initState() {
    super.initState();
    role = Api.appRole ?? 'merchant';
    _load();
  }

  Future<void> _load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      pendingApproval = false;
      if (isOwner) {
        orders = await Api.ownerOrders();
        accounts = await Api.ownerAccounts(pendingOnly: accountsPendingOnly);
        storesList = await Api.ownerStores();
        report = await Api.ownerDailyReport();
      } else {
        orders = await Api.merchantOrders();
        final m = await Api.merchantItems();
        if (m['result'] == 'ok') {
          storeId = m['store_id']?.toString();
          if (storeId != null) {
            final st = await Api.storeById(storeId!);
            storeName = st?['name']?.toString();
            storeOpen = st?['is_open'] == true;
            storeAddress = st?['address']?.toString();
          }
          items = (m['items'] as List? ?? [])
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
        } else if (m['result'] != 'no_store') {
          error = Api.resultText(m['result']);
        }
      }
    } on ApiError catch (e) {
      if (!isOwner && e.message.contains('مفيش محل مربوط')) {
        pendingApproval = true;
      } else {
        error = e.message;
      }
    } catch (e) {
      error = 'مش قادرين نجيب البيانات دلوقتي.';
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _setStatus(String id, String status) async {
    try {
      final d = await Api.merchantSetStatus(id, status);
      if (d['result'] != 'ok') {
        _snack(Api.resultText(d['result']));
        return;
      }
      await _load();
    } on ApiError catch (e) {
      _snack(e.message);
    }
  }

  Future<void> _logout() async {
    await Api.clearAppToken();
    await Session.clear();
    widget.onLogout();
  }

  String _statusAr(String s) => switch (s) {
        'received' => 'جديد',
        'preparing' => 'بيتجهز',
        'accepted' => 'الدليفري استلم',
        'picked_up' => 'مع الدليفري',
        'on_the_way' => 'في الطريق',
        'delivered' => 'اتسلّم',
        'canceled' => 'ملغي',
        _ => s,
      };

  Color _statusColor(String s) => switch (s) {
        'received' => const Color(0xFFB45309),
        'preparing' => const Color(0xFF1D4ED8),
        'on_the_way' || 'accepted' || 'picked_up' => const Color(0xFF7C3AED),
        'delivered' => const Color(0xFF15803D),
        'canceled' => const Color(0xFFB91C1C),
        _ => const Color(0xFF4B5563),
      };

  @override
  Widget build(BuildContext context) {
    final tabs = isOwner
        ? const ['الطلبات', 'المحلات', 'الحسابات', 'التقرير']
        : const ['الطلبات', 'المنيو'];
    return Scaffold(
      appBar: AppBar(
        title: Text(isOwner ? 'لوحة المالك' : 'لوحة المحل'),
        actions: [
          IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
          IconButton(onPressed: _logout, icon: const Icon(Icons.logout)),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(46),
          child: Row(
            children: [
              for (var i = 0; i < tabs.length; i++)
                Expanded(
                  child: InkWell(
                    onTap: () => setState(() => tab = i),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(
                            color: tab == i ? brand : Colors.transparent,
                            width: 2.5,
                          ),
                        ),
                      ),
                      child: Text(tabs[i],
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: tab == i ? brand : const Color(0xFF6B7280))),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      body: (!isOwner && pendingApproval)
          ? _pendingView()
          : loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(14),
                children: [
                  if (error != null)
                    Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF2F2),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFFECACA)),
                      ),
                      child: Text(error!,
                          style: const TextStyle(
                              fontSize: 13,
                              color: Color(0xFFB91C1C),
                              fontWeight: FontWeight.w700)),
                    ),
                  if (isOwner && tab == 1) ..._storesView(),
                  if (isOwner && tab == 2) ..._accountsView(),
                  if (isOwner && tab == 3) ..._reportView(),
                  if ((!isOwner && tab == 1)) ..._menuView(),
                  if (!isOwner && storeId != null && tab == 0) _storeSwitch(),
                  if (tab == 0) ..._ordersView(),
                ],
              ),
            ),
    );
  }

  Widget _pendingView() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(26),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.hourglass_top_rounded, size: 52, color: brand),
            const SizedBox(height: 14),
            const Text('محلك لسه مش متفعّل',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: brandDark)),
            const SizedBox(height: 8),
            const Text('اضغط تحديث، ولو لسه مفيش حاجة كلّم صاحب التطبيق يربط محلك بحسابك.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: Color(0xFF6B7280), height: 1.7)),
            const SizedBox(height: 18),
            OutlinedButton(onPressed: _load, child: const Text('تحديث')),
          ],
        ),
      ),
    );
  }

  Future<void> _editStoreDialog() async {
    final name = TextEditingController(text: storeName ?? '');
    final addr = TextEditingController(text: storeAddress ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('بيانات المحل'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: name, decoration: const InputDecoration(labelText: 'اسم المحل')),
            TextField(controller: addr, decoration: const InputDecoration(labelText: 'العنوان')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ')),
        ],
      ),
    );
    if (ok != true) return;
    final d = await Api.merchantUpdateStore(
      name: name.text.trim(),
      address: addr.text.trim().isEmpty ? null : addr.text.trim(),
    );
    final r = d['result']?.toString();
    if (r == 'ok') {
      setState(() {
        storeName = (d['name'] ?? name.text.trim()).toString();
        if (d['address'] != null) storeAddress = d['address'].toString();
      });
      return;
    }
    _snack(switch (r) {
      'exists' => 'فيه محل تاني بنفس الاسم.',
      'bad_name' => 'اكتب اسم المحل صح.',
      'unavailable' => 'التعديل مش متاح دلوقتي.',
      _ => Api.resultText(r),
    });
  }

  Widget _storeSwitch() {
    final open = storeOpen == true;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: open ? const Color(0xFFECFDF5) : const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: open ? const Color(0xFFA7F3D0) : const Color(0xFFFECACA)),
      ),
      child: Row(
        children: [
          Icon(open ? Icons.storefront : Icons.store_mall_directory_outlined,
              size: 20, color: open ? const Color(0xFF15803D) : const Color(0xFFB91C1C)),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(open ? 'محلك مفتوح' : 'محلك مقفول',
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: open ? const Color(0xFF15803D) : const Color(0xFFB91C1C))),
                if (storeName != null)
                  Text(storeName!,
                      style: const TextStyle(fontSize: 11.5, color: Color(0xFF6B7280))),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.edit_outlined, size: 19),
            onPressed: _editStoreDialog,
          ),
          Switch(
            value: open,
            onChanged: (v) async {
              final d = await Api.merchantStoreOpen(v);
              if (d['result'] == 'ok') {
                setState(() => storeOpen = v);
              } else {
                _snack(Api.resultText(d['result']));
              }
            },
          ),
        ],
      ),
    );
  }

  List<Widget> _ordersView() {
    if (orders.isEmpty) {
      return const [
        Padding(
          padding: EdgeInsets.only(top: 60),
          child: Center(child: Text('مفيش طلبات لسه', style: TextStyle(color: Color(0xFF6B7280)))),
        ),
      ];
    }
    return [
      for (final o in orders) _orderCard(o),
    ];
  }

  Widget _orderCard(Map<String, dynamic> o) {
    final status = (o['status'] ?? '').toString();
    final lines = (o['items'] as List? ?? []);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text('#${o['code'] ?? ''}',
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: brandDark)),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: _statusColor(status).withOpacity(0.12),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(_statusAr(status),
                    style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: _statusColor(status))),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text('${o['customer_name'] ?? ''} · ${o['phone'] ?? ''}',
              style: const TextStyle(fontSize: 12.5, color: Color(0xFF374151), fontWeight: FontWeight.w600)),
          if ((o['store_name'] ?? '').toString().isNotEmpty)
            Text('المحل: ${o['store_name']}',
                style: const TextStyle(fontSize: 12, color: Color(0xFF6B7280))),
          Text('العنوان: ${o['address'] ?? ''}',
              style: const TextStyle(fontSize: 12, color: Color(0xFF6B7280))),
          if (lines.isNotEmpty) ...[
            const SizedBox(height: 6),
            for (final l in lines)
              Text('• ${l['qty']} × ${l['name']} — ${l['price']} ج.م',
                  style: const TextStyle(fontSize: 12.5, color: Color(0xFF111827))),
          ],
          if ((o['custom_request'] ?? '').toString().isNotEmpty)
            Text('طلب خاص: ${o['custom_request']}',
                style: const TextStyle(fontSize: 12, color: Color(0xFFB45309), fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Row(
            children: [
              Text('الإجمالي ${o['total'] ?? 0} ج.م',
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: brandDark)),
              const Spacer(),
              if (!isOwner && status == 'received') ...[
                TextButton(
                  onPressed: () => _setStatus(o['id'].toString(), 'canceled'),
                  child: const Text('رفض', style: TextStyle(color: Color(0xFFB91C1C))),
                ),
                const SizedBox(width: 4),
                FilledButton(
                  onPressed: () => _setStatus(o['id'].toString(), 'preparing'),
                  child: const Text('قبول'),
                ),
              ],
              if (!isOwner && status == 'preparing')
                TextButton(
                  onPressed: () => _setStatus(o['id'].toString(), 'canceled'),
                  child: const Text('إلغاء', style: TextStyle(color: Color(0xFFB91C1C))),
                ),
              if (!isOwner && status == 'on_the_way')
                FilledButton(
                  onPressed: () => _setStatus(o['id'].toString(), 'delivered'),
                  child: const Text('تم التسليم'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  // ---------------- المنيو ----------------
  List<Widget> _menuView() {
    if (storeId == null) {
      return const [
        Padding(
          padding: EdgeInsets.only(top: 60),
          child: Center(
            child: Text('مفيش محل مربوط بحسابك لسه.\nكلّم صاحب التطبيق يربط محلك برقمك.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Color(0xFF6B7280), height: 1.6)),
          ),
        ),
      ];
    }
    return [
      Row(
        children: [
          const Text('المنيو', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          const Spacer(),
          FilledButton.icon(
            onPressed: () => _editItem(null),
            icon: const Icon(Icons.add, size: 18),
            label: const Text('صنف جديد'),
          ),
        ],
      ),
      const SizedBox(height: 10),
      if (items.isEmpty)
        const Padding(
          padding: EdgeInsets.only(top: 30),
          child: Center(child: Text('مفيش أصناف لسه', style: TextStyle(color: Color(0xFF6B7280)))),
        ),
      for (final it in items)
        Container(
          margin: const EdgeInsets.only(bottom: 9),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: const Color(0xFFE5E7EB)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(it['name']?.toString() ?? '',
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                    Text('${it['price']} ج.م · ${it['unit'] ?? ''}',
                        style: const TextStyle(fontSize: 12, color: Color(0xFF6B7280))),
                    if ((it['description'] ?? '').toString().isNotEmpty)
                      Text(it['description'].toString(),
                          style: const TextStyle(fontSize: 11.5, color: Color(0xFF9CA3AF))),
                  ],
                ),
              ),
              Switch(
                value: it['is_available'] == true,
                onChanged: (v) async {
                  try {
                    await Api.merchantItemAvailable(it['id'].toString(), v);
                    await _load();
                  } on ApiError catch (e) {
                    _snack(e.message);
                  }
                },
              ),
              IconButton(
                icon: const Icon(Icons.edit_outlined, size: 19),
                onPressed: () => _editItem(it),
              ),
              IconButton(
                icon: const Icon(Icons.delete_outline, size: 19, color: Color(0xFFB91C1C)),
                onPressed: () async {
                  try {
                    await Api.merchantItemDelete(it['id'].toString());
                    await _load();
                  } on ApiError catch (e) {
                    _snack(e.message);
                  }
                },
              ),
            ],
          ),
        ),
    ];
  }

  Future<void> _editItem(Map<String, dynamic>? item) async {
    final name = TextEditingController(text: item?['name']?.toString() ?? '');
    final price = TextEditingController(text: item?['price']?.toString() ?? '');
    final unit = TextEditingController(text: item?['unit']?.toString() ?? '');
    final desc = TextEditingController(text: item?['description']?.toString() ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(item == null ? 'صنف جديد' : 'تعديل الصنف'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: name, decoration: const InputDecoration(labelText: 'الاسم')),
              TextField(
                  controller: price,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'السعر (ج.م)')),
              TextField(controller: unit, decoration: const InputDecoration(labelText: 'الوحدة')),
              TextField(controller: desc, decoration: const InputDecoration(labelText: 'وصف')),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ')),
        ],
      ),
    );
    if (ok != true) return;
    final p = int.tryParse(price.text.trim());
    if (name.text.trim().isEmpty || p == null) {
      _snack('اكتب الاسم والسعر صح');
      return;
    }
    try {
      final d = await Api.merchantItemSave(
        itemId: item?['id']?.toString(),
        name: name.text.trim(),
        price: p,
        description: desc.text.trim().isEmpty ? null : desc.text.trim(),
        unit: unit.text.trim().isEmpty ? null : unit.text.trim(),
      );
      if (d['result'] != 'ok') {
        _snack(Api.resultText(d['result']));
        return;
      }
      await _load();
    } on ApiError catch (e) {
      _snack(e.message);
    }
  }

  // ---------------- المالك: المحلات ----------------
  List<Widget> _storesView() {
    return [
      Row(
        children: [
          const Text('المحلات', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          const Spacer(),
          FilledButton.icon(
            onPressed: _addStoreDialog,
            icon: const Icon(Icons.add_business_outlined, size: 18),
            label: const Text('محل جديد'),
          ),
        ],
      ),
      const SizedBox(height: 10),
      for (final st in storesList)
        Container(
          margin: const EdgeInsets.only(bottom: 9),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: const Color(0xFFE5E7EB)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(st['name']?.toString() ?? '',
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                        Text('${_catAr(st['category']?.toString())}'
                            '${(st['phone'] ?? '').toString().isEmpty ? '' : ' · ${st['phone']}'}',
                            style: const TextStyle(fontSize: 12, color: Color(0xFF6B7280))),
                      ],
                    ),
                  ),
                  Switch(
                    value: st['is_open'] == true,
                    onChanged: (v) async {
                      try {
                        final d = await Api.ownerSetStoreOpen(st['id'].toString(), v);
                        if (d['result'] != 'ok') {
                          _snack(Api.resultText(d['result']));
                          return;
                        }
                        await _load();
                      } on ApiError catch (e) {
                        _snack(e.message);
                      }
                    },
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete_outline, size: 19, color: Color(0xFFB91C1C)),
                    onPressed: () => _deleteStore(st),
                  ),
                ],
              ),
              if ((st['address'] ?? '').toString().isNotEmpty)
                Text(st['address'].toString(),
                    style: const TextStyle(fontSize: 11.5, color: Color(0xFF9CA3AF))),
            ],
          ),
        ),
    ];
  }

  String _catAr(String? c) => switch (c) {
        'market' => 'بقالة وسوق',
        'pharmacy' => 'صيدلية',
        'shops' => 'محلات',
        _ => 'مطاعم',
      };

  Future<void> _deleteStore(Map<String, dynamic> st) async {
    try {
      final d = await Api.ownerDeleteStore(st['id'].toString());
      final r = d['result']?.toString();
      if (r == 'has_orders') {
        _snack('المحل عليه ${d['orders']} طلب، اقفله بدل ما تحذفه');
        return;
      }
      if (r != 'ok') {
        _snack(Api.resultText(r));
        return;
      }
      await _load();
    } on ApiError catch (e) {
      _snack(e.message);
    }
  }

  Future<void> _addStoreDialog() async {
    final name = TextEditingController();
    final phone = TextEditingController();
    final address = TextEditingController();
    final notes = TextEditingController();
    String cat = 'restaurants';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('محل جديد'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: name, decoration: const InputDecoration(labelText: 'اسم المحل')),
                TextField(
                    controller: phone,
                    keyboardType: TextInputType.phone,
                    textDirection: TextDirection.ltr,
                    decoration: const InputDecoration(labelText: 'رقم المحل')),
                TextField(controller: address, decoration: const InputDecoration(labelText: 'العنوان')),
                TextField(controller: notes, decoration: const InputDecoration(labelText: 'ملاحظات')),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: cat,
                  decoration: const InputDecoration(labelText: 'التصنيف'),
                  items: const [
                    DropdownMenuItem(value: 'restaurants', child: Text('مطاعم')),
                    DropdownMenuItem(value: 'market', child: Text('بقالة وسوق')),
                    DropdownMenuItem(value: 'pharmacy', child: Text('صيدلية')),
                    DropdownMenuItem(value: 'shops', child: Text('محلات')),
                  ],
                  onChanged: (v) => setD(() => cat = v ?? 'restaurants'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('إضافة')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    try {
      final d = await Api.ownerAddStore(
        name: name.text.trim(),
        phone: phone.text.trim(),
        address: address.text.trim(),
        notes: notes.text.trim(),
        category: cat,
      );
      final r = d['result']?.toString();
      if (r != 'ok') {
        _snack(switch (r) {
          'exists' => 'فيه محل بنفس الاسم.',
          'bad_name' => 'اكتب اسم المحل صح.',
          _ => Api.resultText(r),
        });
        return;
      }
      await _load();
    } on ApiError catch (e) {
      _snack(e.message);
    }
  }

  // ---------------- المالك: الحسابات ----------------
  List<Widget> _accountsView() {
    return [
      Row(
        children: [
          const Text('الحسابات', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          const Spacer(),
          TextButton(
            onPressed: () async {
              setState(() => accountsPendingOnly = !accountsPendingOnly);
              await _load();
            },
            child: Text(accountsPendingOnly ? 'اعرض الكل' : 'المعلّق بس'),
          ),
        ],
      ),
      const SizedBox(height: 6),
      Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: _linkStoreDialog,
              child: const Text('ربط محل برقم'),
            ),
          ),
        ],
      ),
      const SizedBox(height: 10),
      if (accounts.isEmpty)
        const Padding(
          padding: EdgeInsets.only(top: 30),
          child: Center(child: Text('مفيش حسابات', style: TextStyle(color: Color(0xFF6B7280)))),
        ),
      for (final a in accounts)
        Container(
          margin: const EdgeInsets.only(bottom: 9),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: const Color(0xFFE5E7EB)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(a['full_name']?.toString() ?? '',
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                    Text('${a['phone']} · ${a['role']}',
                        style: const TextStyle(fontSize: 12, color: Color(0xFF6B7280))),
                    Builder(builder: (_) {
                      final mine = storesList.firstWhere(
                        (st) => (st['owner_phone'] ?? '') == (a['phone'] ?? ''),
                        orElse: () => const {},
                      );
                      if (mine.isEmpty) return const SizedBox.shrink();
                      return Text('المحل: ${mine['name']}',
                          style: const TextStyle(fontSize: 12, color: Color(0xFFB45309), fontWeight: FontWeight.w700));
                    }),
                  ],
                ),
              ),
              if (a['role'] != 'owner')
                TextButton(
                  onPressed: () async {
                    try {
                      await Api.approveAccountPhone(a['phone'].toString(), a['is_approved'] != true);
                      await _load();
                    } on ApiError catch (e) {
                      _snack(e.message);
                    }
                  },
                  child: Text(a['is_approved'] == true ? 'إيقاف' : 'موافقة'),
                ),
              if (a['role'] != 'owner')
                TextButton(
                  onPressed: () => _changeRole(a),
                  child: const Text('تغيير النوع'),
                ),
            ],
          ),
        ),
    ];
  }

  Future<void> _changeRole(Map<String, dynamic> a) async {
    final chosen = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text('نوع حساب ${a['full_name'] ?? ''}'),
        children: [
          for (final e in const {
            'customer': 'عميل',
            'merchant': 'صاحب محل',
            'courier': 'دليفري',
          }.entries)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, e.key),
              child: Text(e.value, style: const TextStyle(fontSize: 15)),
            ),
        ],
      ),
    );
    if (chosen == null) return;
    final id = (a['profile_id'] ?? '').toString();
    if (id.isEmpty) {
      _snack('الحساب ده لسه من غير بروفايل، جرّب تحديث.');
      return;
    }
    final d = await Api.ownerSetRole(id, chosen);
    final r = d['result']?.toString();
    if (r == 'ok') {
      await _load();
      return;
    }
    _snack(switch (r) {
      'bad_role' => 'النوع ده مش مسموح.',
      'not_found' => 'الحساب مش موجود.',
      'ambiguous' => 'فيه أكتر من حساب بنفس البيانات.',
      'unavailable' => 'الدالة لسه مش متاحة على السيرفر.',
      _ => Api.resultText(r),
    });
  }

  Future<void> _linkStoreDialog() async {
    final store = TextEditingController();
    final phone = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ربط محل برقم التاجر'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
                controller: store,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(labelText: 'كود المحل (UUID)')),
            TextField(
                controller: phone,
                keyboardType: TextInputType.phone,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(labelText: 'رقم التاجر')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('ربط')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final d = await Api.ownerLinkStore(store.text.trim(), phone.text.trim());
      _snack(d['result'] == 'ok' ? 'تم الربط: ${d['store']}' : Api.resultText(d['result']));
      if (d['result'] == 'ok') await _load();
    } on ApiError catch (e) {
      _snack(e.message);
    }
  }

  // ---------------- المالك: التقرير ----------------
  List<Widget> _reportView() {
    if (report.isEmpty) {
      return const [
        Padding(
          padding: EdgeInsets.only(top: 60),
          child: Center(child: Text('مفيش بيانات لسه', style: TextStyle(color: Color(0xFF6B7280)))),
        ),
      ];
    }
    return [
      const Text('تقرير آخر أسبوعين', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
      const SizedBox(height: 10),
      for (final d in report)
        Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: const Color(0xFFE5E7EB)),
          ),
          child: Row(
            children: [
              Text(d['day']?.toString() ?? '',
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
              const Spacer(),
              Text('${d['orders']} طلب · توصيل ${d['delivery_fees']} · عمولة ${d['commission']}',
                  style: const TextStyle(fontSize: 11.5, color: Color(0xFF6B7280))),
            ],
          ),
        ),
    ];
  }
}
