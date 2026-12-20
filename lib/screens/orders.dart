import 'dart:async';

import 'package:flutter/material.dart';

import '../data.dart';
import '../backend.dart';
import '../state.dart';

class CartScreen extends StatefulWidget {
  const CartScreen({super.key});

  @override
  State<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends State<CartScreen> {
  final _address = TextEditingController();
  final _phone = TextEditingController();
  final _notes = TextEditingController();
  String? _error;
  bool _prefilled = false;

  @override
  void dispose() {
    _address.dispose();
    _phone.dispose();
    _notes.dispose();
    super.dispose();
  }

  String _normalize(String raw) {
    var p = raw.replaceAll(RegExp(r'[\s\-()]'), '');
    if (p.startsWith('+20')) p = '0${p.substring(3)}';
    return p;
  }

  @override
  Widget build(BuildContext context) {
    final state = AppState.instance;
    if (!_prefilled && state.ready) {
      _address.text = state.address;
      _phone.text = state.phone;
      _prefilled = true;
    }

    if (state.count == 0) {
      return Scaffold(
        appBar: AppBar(title: const Text('السلة')),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.shopping_bag_outlined, size: 64, color: Color(0xFFC3CEC7)),
              const SizedBox(height: 10),
              const Text('السلة فاضية', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: ink)),
              const SizedBox(height: 4),
              const Text('اختار محل من الرئيسية وابدأ تضيف أصناف.',
                  style: TextStyle(fontSize: 12.5, color: muted, fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text('السلة (${state.count})')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          ...state.storeIds.map((sid) {
            final s = storeById(sid);
            final lines = state.linesOf(sid);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  margin: const EdgeInsets.only(bottom: 8),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: line),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.circle, size: 8, color: Color(0xFF1E9E63)),
                      const SizedBox(width: 8),
                      Text('الطلب من ${s.name}',
                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: ink)),
                      const Spacer(),
                      Text('توصيل ${money(s.fee)}',
                          style: const TextStyle(fontSize: 11.5, color: muted, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
                ...lines.map((l) {
                  final it = itemById(s, l.itemId)!;
                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: line),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(it.name, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: ink)),
                              Text('${money(it.price)} / ${it.unit}',
                                  style: const TextStyle(fontSize: 11.5, color: muted, fontWeight: FontWeight.w600)),
                              const SizedBox(height: 2),
                              Text(money(it.price * l.qty),
                                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: brandDark)),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(color: brandSoft, borderRadius: BorderRadius.circular(11)),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _step(Icons.remove, () => state.setQty(sid, it.id, l.qty - 1)),
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 8),
                                child: Text('${l.qty}',
                                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: brandDark)),
                              ),
                              _step(Icons.add, () => state.setQty(sid, it.id, l.qty + 1)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                }),
                const SizedBox(height: 6),
              ],
            );
          }),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: line),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('عنوان التوصيل', style: _label),
                const SizedBox(height: 6),
                TextField(
                  controller: _address,
                  keyboardType: TextInputType.streetAddress,
                  textCapitalization: TextCapitalization.words,
                  maxLines: 2,
                  decoration: const InputDecoration(hintText: 'اسم الشارع، رقم العمارة، الدور، علامة مميزة'),
                ),
                const SizedBox(height: 12),
                const Text('رقم الموبايل (لازم — الدليفري هيكلمك عليه)', style: _label),
                const SizedBox(height: 6),
                TextField(
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  textDirection: TextDirection.ltr,
                  decoration: const InputDecoration(hintText: '01xxxxxxxxx'),
                ),
                const SizedBox(height: 12),
                const Text('ملاحظات (اختياري)', style: _label),
                const SizedBox(height: 6),
                TextField(
                  controller: _notes,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(hintText: 'مثال: من غير بصل'),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Text(_error!,
                      style: const TextStyle(fontSize: 11.5, color: Color(0xFFD13A3F), fontWeight: FontWeight.w700)),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: brandSoft,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFBFDCCB)),
            ),
            child: const Row(
              children: [
                Icon(Icons.payments_outlined, size: 19, color: brandDark),
                SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('الدفع عند الاستلام', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: ink)),
                      Text('بتدفع للدليفري لما الطلب يوصلك',
                          style: TextStyle(fontSize: 11, color: muted, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
                Icon(Icons.check_circle, size: 18, color: Color(0xFF1E9E63)),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: line),
            ),
            child: Column(
              children: [
                _row('إجمالي الأصناف', money(state.subtotal)),
                _row('التوصيل (${state.storeIds.length} محل)', money(state.fees)),
                const Divider(height: 18),
                _row('الإجمالي', money(state.total), bold: true),
              ],
            ),
          ),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: () async {
              final addr = _address.text.trim();
              final phone = _normalize(_phone.text);
              if (addr.length < 8) {
                setState(() => _error = 'اكتب العنوان بالتفصيل (شارع + علامة مميزة)');
                return;
              }
              if (!RegExp(r'^01[0-9]{9}$').hasMatch(phone)) {
                setState(() => _error = 'رقم الموبايل لازم 11 رقم ويبدأ بـ 01');
                return;
              }
              await AppState.instance.placeDelivery(addr, phone, _notes.text.trim());
              if (!context.mounted) return;
              Navigator.of(context).push(MaterialPageRoute(builder: (_) => const TrackScreen()));
            },
            child: Text('تأكيد الطلب • ${money(state.total)}'),
          ),
          const SizedBox(height: 8),
          const Text('السعر كله باين قبل التأكيد، والدفع عند الاستلام.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11.5, color: Color(0xFF78857D), fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Widget _step(IconData icon, VoidCallback onTap) => InkWell(
        onTap: onTap,
        child: Container(
          width: 28, height: 28,
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
          child: Icon(icon, size: 16, color: brandDark),
        ),
      );

  Widget _row(String label, String value, {bool bold = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          children: [
            Text(label,
                style: TextStyle(
                    fontSize: bold ? 15 : 13, fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
                    color: bold ? ink : ink2)),
            const Spacer(),
            Text(value,
                style: TextStyle(
                    fontSize: bold ? 15 : 13, fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
                    color: bold ? ink : ink2)),
          ],
        ),
      );
}

const _label = TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: ink);

class ParcelScreen extends StatefulWidget {
  const ParcelScreen({super.key});

  @override
  State<ParcelScreen> createState() => _ParcelScreenState();
}

class _ParcelScreenState extends State<ParcelScreen> {
  final _from = TextEditingController();
  final _to = TextEditingController();
  final _phone = TextEditingController();
  final _notes = TextEditingController();
  String _size = 'صغير';
  int _price = 25;
  String? _error;

  static const sizes = [
    {'name': 'صغير', 'desc': 'لحد 5 كيلو', 'price': 25},
    {'name': 'متوسط', 'desc': 'لحد 15 كيلو', 'price': 35},
    {'name': 'كبير', 'desc': 'لحد 30 كيلو', 'price': 50},
  ];

  @override
  void initState() {
    super.initState();
    _from.text = AppState.instance.address;
    _phone.text = AppState.instance.phone;
  }

  @override
  void dispose() {
    _from.dispose();
    _to.dispose();
    _phone.dispose();
    _notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('اشحن طرد')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          Container(
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(color: brandSoft, borderRadius: BorderRadius.circular(16)),
            child: const Row(
              children: [
                Icon(Icons.inventory_2_outlined, size: 30, color: brandDark),
                SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('بنستلم الطرد من عندك ونوصّله',
                          style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: ink)),
                      Text('الدفع عند الاستلام — السعر حسب حجم الطرد.',
                          style: TextStyle(fontSize: 11.5, color: muted, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _field('بنستلم من فين؟', _from),
          _field('نوصّل فين؟', _to),
          _field('رقم المستلم', _phone, phone: true),
          _field('وصف الطرد (اختياري)', _notes),
          if (_error != null)
            Text(_error!, style: const TextStyle(fontSize: 11.5, color: Color(0xFFD13A3F), fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          const Text('حجم الطرد', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: ink)),
          const SizedBox(height: 8),
          Row(
            children: sizes.map((p) {
              final on = _size == p['name'];
              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: GestureDetector(
                    onTap: () => setState(() {
                      _size = p['name'] as String;
                      _price = p['price'] as int;
                    }),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      decoration: BoxDecoration(
                        color: on ? brandSoft : Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: on ? brand : line, width: on ? 1.4 : 1),
                      ),
                      child: Column(
                        children: [
                          Text(p['name'] as String,
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: ink)),
                          Text(p['desc'] as String,
                              style: const TextStyle(fontSize: 10, color: muted, fontWeight: FontWeight.w600)),
                          const SizedBox(height: 3),
                          Text(money(p['price'] as int),
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: brandDark)),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: line),
            ),
            child: Row(
              children: [
                const Text('سعر الشحن (عند الاستلام)',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ink2)),
                const Spacer(),
                Text(money(_price), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: ink)),
              ],
            ),
          ),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: () async {
              final from = _from.text.trim();
              final to = _to.text.trim();
              final phone = _phone.text.replaceAll(RegExp(r'[\s\-()]'), '');
              if (from.length < 6 || to.length < 6) {
                setState(() => _error = 'اكتب مكان الاستلام والتسليم بالتفصيل');
                return;
              }
              if (!RegExp(r'^01[0-9]{9}$').hasMatch(phone)) {
                setState(() => _error = 'رقم المستلم لازم 11 رقم ويبدأ بـ 01');
                return;
              }
              await AppState.instance.placeParcel(from, to, phone, _size, _price, _notes.text.trim());
              if (!context.mounted) return;
              Navigator.of(context).push(MaterialPageRoute(builder: (_) => const TrackScreen()));
            },
            child: Text('اطلب الدليفري • ${money(_price)}'),
          ),
        ],
      ),
    );
  }

  Widget _field(String label, TextEditingController c, {bool phone = false}) => Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(label, style: _label),
            const SizedBox(height: 6),
            TextField(
              controller: c,
              keyboardType: phone ? TextInputType.phone : TextInputType.text,
              textDirection: phone ? TextDirection.ltr : TextDirection.rtl,
              decoration: const InputDecoration(hintText: 'اكتب بالتفصيل'),
            ),
          ],
        ),
      );
}

class TrackScreen extends StatefulWidget {
  const TrackScreen({super.key});

  @override
  State<TrackScreen> createState() => _TrackScreenState();
}

class _TrackScreenState extends State<TrackScreen> {
  Timer? _timer;
  Map<String, dynamic>? remote;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    _refresh();
    _timer = Timer.periodic(const Duration(seconds: 8), (_) {
      _refresh();
      if (mounted) setState(() {});
    });
  }

  Future<void> _refresh() async {
    final o = AppState.instance.order;
    if (o?.remoteId == null || !Backend.enabled) return;
    final r = await Backend.getOrder(o!.remoteId!, o.phone);
    if (r != null && mounted) {
      setState(() {
        remote = r;
        o!.remoteStatus = r['status']?.toString();
        if (r['total'] is num) o.remoteTotal = (r['total'] as num).toInt();
      });
      await AppState.instance.saveOrder();
    }
  }

  int _stepOf(String? st) {
    switch (st) {
      case 'preparing':
      case 'accepted':
        return 1;
      case 'picked_up':
        return 2;
      case 'on_the_way':
        return 2;
      case 'delivered':
        return 3;
      default:
        return 0;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final o = AppState.instance.order;
    if (o == null) {
      return const Scaffold(body: Center(child: Text('مفيش طلب')));
    }
    final parcel = o.type == 'parcel';
    final steps = parcel
        ? const [
            ['اتطلب', 'بنشوف أقرب دليفري ليك', Icons.receipt_long],
            ['الدليفري استلم', 'الدليفري استلم الطرد من عندك', Icons.inventory_2_outlined],
            ['في الطريق', 'الطرد في الطريق للمستلم', Icons.delivery_dining],
            ['اتسلّم', 'الطرد وصل لصاحبه', Icons.check],
          ]
        : const [
            ['اتطلب', 'المحل استلم طلبك وبيتأكد منه', Icons.receipt_long],
            ['بيتجهز', 'المحل بيجهز طلبك دلوقتي', Icons.access_time],
            ['في الطريق', 'الدليفري شايل طلبك وجاي عليك', Icons.delivery_dining],
            ['وصل', 'طلبك وصل — بالهنا والشفا', Icons.home],
          ];
    final live = o.remoteStatus;
    final canceled = live == 'canceled';
    final step = live == null ? o.step : _stepOf(live);
    final courierName = remote?['courier_name']?.toString();
    final courierPhoto = remote?['courier_photo']?.toString();
    final serverTotal = (remote?['total'] as num?)?.toInt() ?? o.remoteTotal;

    return Scaffold(
      appBar: AppBar(title: Text('طلب رقم ${o.id}')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: brand, borderRadius: BorderRadius.circular(20)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(parcel ? 'تتبع الشحنة' : 'تتبع الطلب',
                    style: const TextStyle(color: Color(0xE6FFFFFF), fontSize: 12, fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                Text(canceled
                        ? 'الطلب اتلغى'
                        : (step == 3 ? (parcel ? 'الطرد وصل' : 'طلبك وصل') : (parcel ? 'طردك في الطريق' : 'طلبك في الطريق')),
                    style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text(parcel ? 'بنوصّل الطرد بأمان، والسعر عند الاستلام' : 'الدفع عند الاستلام',
                    style: const TextStyle(color: Color(0xE6FFFFFF), fontSize: 13, fontWeight: FontWeight.w600)),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(color: const Color(0x33FFFFFF), borderRadius: BorderRadius.circular(99)),
                  child: Text(
                    step == 3 ? '✓ اتسلّم' : '⏱ باقي خطوة ${3 - step}',
                    style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: line),
            ),
            child: Column(
              children: List.generate(steps.length, (i) {
                final done = i < step;
                final now = i == step;
                return Padding(
                  padding: EdgeInsets.only(bottom: i == steps.length - 1 ? 0 : 16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 30, height: 30,
                        decoration: BoxDecoration(
                          color: now ? brand : (done ? brandSoft : const Color(0xFFEDF2EE)),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(done ? Icons.check : steps[i][2] as IconData,
                            size: 16, color: now ? Colors.white : (done ? brandDark : const Color(0xFF8A968E))),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(steps[i][0] as String,
                                style: TextStyle(
                                    fontSize: 13.5, fontWeight: FontWeight.w800,
                                    color: now ? ink : (done ? ink2 : const Color(0xFF8A968E)))),
                            Text(steps[i][1] as String,
                                style: const TextStyle(fontSize: 11.5, color: muted, fontWeight: FontWeight.w600)),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: line),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('تفاصيل', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: ink)),
                const SizedBox(height: 8),
                if (parcel) ...[
                  _line('من', o.parcelFrom ?? ''),
                  _line('إلى', o.parcelTo ?? ''),
                  _line('الحجم', o.parcelSize ?? ''),
                ] else
                  ...o.stores.expand((st) => [
                        Text(st.name,
                            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: brandDark)),
                        ...st.items.map((it) => _line('${it.name} × ${it.qty}', money(it.price * it.qty))),
                        const SizedBox(height: 6),
                      ]),
                const Divider(height: 18),
                _line('الإجمالي (عند الاستلام)', money(serverTotal ?? o.total), bold: true),
              ],
            ),
          ),
          if (courierName != null && courierName.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: line),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 22,
                    backgroundColor: brandSoft,
                    backgroundImage: (courierPhoto != null && courierPhoto.isNotEmpty) ? NetworkImage(courierPhoto) : null,
                    child: (courierPhoto == null || courierPhoto.isEmpty)
                        ? const Icon(Icons.delivery_dining, color: brandDark)
                        : null,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('الدليفري', style: TextStyle(fontSize: 11, color: muted, fontWeight: FontWeight.w700)),
                        Text(courierName, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: brandDark)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          if (live == 'received' && o.remoteId != null)
            OutlinedButton(
              onPressed: busy
                  ? null
                  : () async {
                      setState(() => busy = true);
                      final res = await Backend.cancelOrder(o.remoteId!, o.phone);
                      setState(() => busy = false);
                      if (res == 'canceled') {
                        o.remoteStatus = 'canceled';
                        await AppState.instance.saveOrder();
                        setState(() {});
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('تم إلغاء الطلب')),
                          );
                        }
                      } else if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('المحل بدأ يجهز الطلب — الإلغاء مش متاح دلوقتي')),
                        );
                      }
                    },
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(46),
                side: const BorderSide(color: Color(0xFFE7C4C4)),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              child: Text(busy ? 'بيتم الإلغاء…' : 'إلغاء الطلب',
                  style: const TextStyle(color: Color(0xFFB3261E), fontWeight: FontWeight.w800)),
            ),
          if (live == null && step < 3)
            OutlinedButton(
              onPressed: () async {
                o.fastForward();
                await AppState.instance.saveOrder();
                setState(() {});
              },
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                side: const BorderSide(color: Color(0xFFC6E0D1)),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              child: const Text('تسريع العرض التجريبي', style: TextStyle(color: brandDark, fontWeight: FontWeight.w800)),
            )
          else
            FilledButton(
              onPressed: () => Navigator.of(context).pushReplacement(
                MaterialPageRoute(builder: (_) => const ThanksScreen()),
              ),
              child: const Text('شوف الملخص'),
            ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(
              color: const Color(0xFFF7FBF8), borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFD9E8DE)),
            ),
            child: Text(
              live == null
                  ? 'التتبع بيتحدّث لوحده لحد ما الطلب يوصلك.'
                  : 'التتبع بيتحدّث لحظة بلحظة لحد ما طلبك يوصلك.',
              style: TextStyle(fontSize: 11.5, color: Color(0xFF3F6353), fontWeight: FontWeight.w600, height: 1.5),
            ),
          ),
        ],
      ),
    );
  }

  Widget _line(String label, String value, {bool bold = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          children: [
            Expanded(
              child: Text(label,
                  style: TextStyle(
                      fontSize: bold ? 14 : 12.5, fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
                      color: bold ? ink : ink2)),
            ),
            Text(value,
                style: TextStyle(
                    fontSize: bold ? 14 : 12.5, fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
                    color: bold ? ink : ink2)),
          ],
        ),
      );
}

class ThanksScreen extends StatelessWidget {
  const ThanksScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final o = AppState.instance.order;
    final parcel = o?.type == 'parcel';
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                width: 84, height: 84,
                alignment: Alignment.center,
                decoration: const BoxDecoration(color: brandSoft, shape: BoxShape.circle),
                child: const Icon(Icons.check, size: 42, color: brand),
              ),
              const SizedBox(height: 16),
              Text(parcel ? 'الطرد اتسلّم' : 'شكرًا لطلبك!',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: ink)),
              const SizedBox(height: 6),
              Text(parcel ? 'الطرد وصل لصاحبه.' : 'طلبك وصل. لو في حاجة مش مظبوطة كلم المحل على طول.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 13.5, color: muted, fontWeight: FontWeight.w600)),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => Navigator.of(context).pushAndRemoveUntil(
                  MaterialPageRoute(builder: (_) => const SizedBox.shrink()),
                  (route) => false,
                ),
                child: const Text('رجوع للرئيسية'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class MyOrdersScreen extends StatelessWidget {
  const MyOrdersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppState.instance;
    return Scaffold(
      appBar: AppBar(
        title: const Text('طلباتي'),
        actions: [
          TextButton(
            onPressed: () => state.signOut(),
            child: const Text('خروج', style: TextStyle(color: brandDark, fontWeight: FontWeight.w800)),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: line),
            ),
            child: Row(
              children: [
                Container(
                  width: 44, height: 44,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(color: brandSoft, shape: BoxShape.circle),
                  child: Text((state.userName ?? 'م').characters.first,
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: brandDark)),
                ),
                const SizedBox(width: 11),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(state.userName ?? '', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: ink)),
                    Text(state.userPhone ?? '', style: const TextStyle(fontSize: 11.5, color: muted, fontWeight: FontWeight.w600)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (state.order != null)
            GestureDetector(
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const TrackScreen())),
              child: Container(
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: line),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.delivery_dining, color: brandDark),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(state.order!.type == 'parcel' ? 'شحن طرد' : 'طلب من ${state.order!.stores.first.name}',
                              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: ink)),
                          Text('طلب ${state.order!.id} — ${money(state.order!.total)}',
                              style: const TextStyle(fontSize: 11.5, color: muted, fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_left, color: muted),
                  ],
                ),
              ),
            )
          else
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 40),
              child: Column(
                children: [
                  Icon(Icons.receipt_long_outlined, size: 52, color: Color(0xFFC3CEC7)),
                  SizedBox(height: 8),
                  Text('مفيش طلبات لسه', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: ink)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
