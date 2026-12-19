import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data.dart';
import '../main.dart';
import '../state.dart';
import 'orders.dart';
import 'owner.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String _query = '';
  String? _cat;
  bool _openOnly = false;

  List<Store> get _filtered {
    return stores.where((s) {
      if (_cat != null && s.cat != _cat) return false;
      if (_openOnly && !s.open) return false;
      if (_query.isNotEmpty) {
        final q = _query.toLowerCase();
        final inName = s.name.toLowerCase().contains(q);
        final inCat = catById(s.cat).name.toLowerCase().contains(q);
        final inItems = s.items.any((i) => i.name.toLowerCase().contains(q));
        if (!inName && !inCat && !inItems) return false;
      }
      return true;
    }).toList()
      ..sort((a, b) => a.dist.compareTo(b.dist));
  }

  @override
  Widget build(BuildContext context) {
    final state = AppState.instance;
    final hi = state.userName?.split(' ').first ?? '';
    final list = _filtered;

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            Row(
              children: [
                const Logo(size: 38),
                const SizedBox(width: 9),
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('مشوار', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: ink, height: 1.1)),
                    Text('سيدي سالم', style: TextStyle(fontSize: 11.5, color: muted, fontWeight: FontWeight.w600)),
                  ],
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(color: line),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.place_outlined, size: 15, color: brand),
                      SizedBox(width: 4),
                      Text('سيدي سالم', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: ink2)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(hi.isEmpty ? 'تحب نعملك إيه النهاردة؟' : 'تحب نعملك إيه يا $hi؟',
                style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: ink)),
            const SizedBox(height: 2),
            const Text('اطلب من أي محل، أو اشحن طرد — والدفع عند الاستلام.',
                style: TextStyle(fontSize: 12.5, color: muted, fontWeight: FontWeight.w600)),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _BigCard(
                    title: 'اكتب طلبك',
                    sub: 'من أي محل أو أكتر في أوردر واحد',
                    icon: Icons.shopping_bag_outlined,
                    primary: true,
                    onTap: () => _scrollToStores(context),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _BigCard(
                    title: 'اشحن طرد',
                    sub: 'بنستلم من عندك ونوصّله',
                    icon: Icons.inventory_2_outlined,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const ParcelScreen()),
                    ),
                  ),
                ),
              ],
            ),
            if (state.ownerMode) ...[
              const SizedBox(height: 12),
              _BigCard(
                title: 'لوحة المالك',
                sub: 'كل الطلبات وحل مشاكل العملاء',
                icon: Icons.admin_panel_settings_outlined,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const OwnerOrdersScreen()),
                ),
              ),
            ],
            const SizedBox(height: 12),
            SizedBox(
              height: 62,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: offers.length,
                separatorBuilder: (_, __) => const SizedBox(width: 9),
                itemBuilder: (context, i) {
                  final o = offers[i];
                  return GestureDetector(
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => StoreScreen(storeId: o['store']!)),
                    ),
                    child: Container(
                      width: 240,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: line),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(color: brandSoft, borderRadius: BorderRadius.circular(10)),
                            child: const Icon(Icons.percent, size: 17, color: brandDark),
                          ),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(o['title']!, maxLines: 1, overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: ink)),
                                Text(o['sub']!, maxLines: 1, overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 10.5, color: muted, fontWeight: FontWeight.w600)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              onChanged: (v) => setState(() => _query = v),
              decoration: const InputDecoration(
                hintText: 'دوّر على محل أو صنف…',
                prefixIcon: Icon(Icons.search, color: muted),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: categories.map((c) {
                final on = _cat == c.id;
                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: GestureDetector(
                      onTap: () => setState(() => _cat = on ? null : c.id),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          color: on ? brand : Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: on ? brand : line),
                        ),
                        child: Column(
                          children: [
                            Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                color: on ? const Color(0x38FFFFFF) : c.tint,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(c.icon, size: 20, color: on ? Colors.white : ink2),
                            ),
                            const SizedBox(height: 6),
                            Text(c.name,
                                style: TextStyle(
                                    fontSize: 11, fontWeight: FontWeight.w700,
                                    color: on ? Colors.white : ink2)),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                const Text('محلات قريبة', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: ink)),
                const Spacer(),
                GestureDetector(
                  onTap: () => setState(() => _openOnly = !_openOnly),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: _openOnly ? brand : Colors.white,
                      borderRadius: BorderRadius.circular(99),
                      border: Border.all(color: _openOnly ? brand : line),
                    ),
                    child: Text('الفاتحة دلوقتي',
                        style: TextStyle(
                            fontSize: 11, fontWeight: FontWeight.w800,
                            color: _openOnly ? Colors.white : muted)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (list.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 40),
                child: Column(
                  children: [
                    Icon(Icons.search_off, size: 48, color: Color(0xFFC3CEC7)),
                    SizedBox(height: 8),
                    Text('مفيش نتايج', style: TextStyle(fontWeight: FontWeight.w800, color: ink)),
                    SizedBox(height: 4),
                    Text('جرّب اسم محل تاني أو صنف زي «كشري».',
                        style: TextStyle(fontSize: 12.5, color: muted, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            ...list.map((s) => Padding(
                  padding: const EdgeInsets.only(bottom: 11),
                  child: StoreCard(store: s),
                )),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: const Color(0xFFF7FBF8),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFD9E8DE)),
              ),
              child: const Text(
                'الأسعار نهائية، والدفع كاش عند الاستلام.',
                style: TextStyle(fontSize: 11.5, color: Color(0xFF3F6353), fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(height: 8),
            GestureDetector(
              onTap: () {
                final num = supportWhatsapp.isEmpty ? 'لسه مش متحدد' : supportWhatsapp;
                if (supportWhatsapp.isNotEmpty) {
                  Clipboard.setData(ClipboardData(text: supportWhatsapp));
                }
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text(supportWhatsapp.isEmpty
                      ? 'رقم خدمة العملاء على واتساب لسه مش متحدد'
                      : 'رقم خدمة العملاء على واتساب: $num (اتنسخ)'),
                ));
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFD9E8DE)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.support_agent, size: 17, color: brandDark),
                    const SizedBox(width: 6),
                    Text(
                      supportWhatsapp.isEmpty ? 'خدمة العملاء على واتساب' : 'خدمة العملاء: $supportWhatsapp',
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: brandDark),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _scrollToStores(BuildContext context) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('اختار محل من تحت وابدأ تضيف'), duration: Duration(seconds: 2)),
    );
  }
}

class _BigCard extends StatelessWidget {
  final String title;
  final String sub;
  final IconData icon;
  final bool primary;
  final VoidCallback onTap;
  const _BigCard({
    required this.title, required this.sub, required this.icon,
    this.primary = false, required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: primary ? brand : Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: primary ? brand : line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: primary ? const Color(0x38FFFFFF) : brandSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, size: 20, color: primary ? Colors.white : brandDark),
            ),
            const SizedBox(height: 10),
            Text(title,
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800,
                    color: primary ? Colors.white : ink)),
            const SizedBox(height: 3),
            Text(sub,
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, height: 1.4,
                    color: primary ? const Color(0xDEFFFFFF) : muted)),
          ],
        ),
      ),
    );
  }
}

class StoreCard extends StatelessWidget {
  final Store store;
  const StoreCard({super.key, required this.store});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => StoreScreen(storeId: store.id)),
      ),
      child: Container(
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: line),
        ),
        child: Row(
          children: [
            Container(
              width: 66,
              height: 66,
              decoration: BoxDecoration(
                color: store.color,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(catById(store.cat).icon, color: Colors.white, size: 28),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(store.name,
                            maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: ink)),
                      ),
                      const SizedBox(width: 6),
                      if (!store.open)
                        _chip('مغلق الآن', muted, const Color(0xFFEDF2EE))
                      else if (store.tag != null)
                        _chip(store.tag!, brandDark, brandSoft),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text('★ ${store.rating}   ·   ${catById(store.cat).name}   ·   ${store.dist} كم',
                      style: const TextStyle(fontSize: 11.5, color: muted, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 5),
                  Row(
                    children: [
                      const Icon(Icons.access_time, size: 14, color: ink2),
                      const SizedBox(width: 4),
                      Text(store.time, style: const TextStyle(fontSize: 11.5, color: ink2, fontWeight: FontWeight.w700)),
                      const SizedBox(width: 10),
                      Text('توصيل ${money(store.fee)}',
                          style: const TextStyle(fontSize: 11.5, color: Color(0xFF1E9E63), fontWeight: FontWeight.w700)),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _chip(String text, Color fg, Color bg) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
        child: Text(text, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: fg)),
      );
}

class StoreScreen extends StatefulWidget {
  final String storeId;
  const StoreScreen({super.key, required this.storeId});

  @override
  State<StoreScreen> createState() => _StoreScreenState();
}

class _StoreScreenState extends State<StoreScreen> {
  @override
  Widget build(BuildContext context) {
    final s = storeById(widget.storeId);
    return AnimatedBuilder(
      animation: AppState.instance,
      builder: (context, _) {
        return Scaffold(
          appBar: AppBar(title: Text(s.name)),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: s.color,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Row(
                  children: [
                    Icon(catById(s.cat).icon, color: Colors.white, size: 40),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(s.name,
                              style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 4),
                          Text('★ ${s.rating} (${s.reviews}) · ${s.time} · توصيل ${money(s.fee)}',
                              style: const TextStyle(color: Color(0xE6FFFFFF), fontSize: 11.5, fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              if (!s.open)
                Container(
                  padding: const EdgeInsets.all(11),
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1F8F4),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFCBE3D6)),
                  ),
                  child: const Text('المحل مقفول دلوقتي — تقدر تتفرج على المنيو وتطلب لما يفتح.',
                      style: TextStyle(fontSize: 11.5, color: Color(0xFF1F5C42), fontWeight: FontWeight.w600)),
                ),
              _CustomRequestField(storeId: s.id),
              ...s.items.map((it) {
                final q = AppState.instance.qtyOf(s.id, it.id);
                return Container(
                  margin: const EdgeInsets.only(bottom: 9),
                  padding: const EdgeInsets.all(11),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: line),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(color: brandSoft, borderRadius: BorderRadius.circular(12)),
                        child: Icon(catById(s.cat).icon, color: brandDark, size: 24),
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(it.name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: ink)),
                            Text(it.desc,
                                maxLines: 2, overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 11.5, color: muted, fontWeight: FontWeight.w600)),
                            const SizedBox(height: 3),
                            Text('${money(it.price)} / ${it.unit}',
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: brandDark)),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (q == 0)
                        SizedBox(
                          width: 36,
                          height: 36,
                          child: ElevatedButton(
                            onPressed: s.open ? () => AppState.instance.addItem(s.id, it.id) : null,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: brand,
                              foregroundColor: Colors.white,
                              padding: EdgeInsets.zero,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                            ),
                            child: const Icon(Icons.add, size: 20),
                          ),
                        )
                      else
                        Container(
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(color: brandSoft, borderRadius: BorderRadius.circular(11)),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _stepBtn(Icons.remove, () => AppState.instance.setQty(s.id, it.id, q - 1)),
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 8),
                                child: Text('$q',
                                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: brandDark)),
                              ),
                              _stepBtn(Icons.add, () => AppState.instance.setQty(s.id, it.id, q + 1)),
                            ],
                          ),
                        ),
                    ],
                  ),
                );
              }),
            ],
          ),
        );
      },
    );
  }

  Widget _stepBtn(IconData icon, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      child: Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
        child: Icon(icon, size: 16, color: brandDark),
      ),
    );
  }
}


class _CustomRequestField extends StatefulWidget {
  final String storeId;
  const _CustomRequestField({required this.storeId});

  @override
  State<_CustomRequestField> createState() => _CustomRequestFieldState();
}

class _CustomRequestFieldState extends State<_CustomRequestField> {
  late final TextEditingController _c =
      TextEditingController(text: AppState.instance.customOf(widget.storeId));

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('مش لاقي حاجة في القائمة؟',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
          const SizedBox(height: 2),
          const Text('اكتب اللي محتاجه، والمحل يقولك موجود ولا لأ.',
              style: TextStyle(fontSize: 11, color: muted)),
          const SizedBox(height: 8),
          TextField(
            controller: _c,
            onChanged: (v) => AppState.instance.setCustom(widget.storeId, v),
            keyboardType: TextInputType.text,
            textCapitalization: TextCapitalization.sentences,
            maxLines: 2,
            decoration: const InputDecoration(hintText: 'مثال: عيش بلدي، أو علبة بيبسي ٢ لتر'),
          ),
        ],
      ),
    );
  }
}
