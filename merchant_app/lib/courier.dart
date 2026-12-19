import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'api.dart';

/// شاشة الدليفري: الإتاحة، المشاوير المتاحة، وتفاصيل المشوار.
class CourierHome extends StatefulWidget {
  final VoidCallback onLogout;
  const CourierHome({super.key, required this.onLogout});

  @override
  State<CourierHome> createState() => _CourierHomeState();
}

class _CourierHomeState extends State<CourierHome> {
  bool loading = true;
  bool approved = false;
  bool available = false;
  String? name;
  String? error;
  List<Map<String, dynamic>> jobs = [];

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
      final p = await Api.myProfile();
      approved = p?['is_approved'] == true;
      available = p?['is_available'] == true;
      name = p?['name']?.toString();
      if (approved) jobs = await Api.courierJobs();
    } catch (e) {
      error = e.toString();
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _toggleAvailability(bool v) async {
    try {
      await Api.setAvailability(v);
      setState(() => available = v);
      if (v) await _load();
    } catch (e) {
      _snack('ماحصلش: $e');
    }
  }

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF1F2937),
        foregroundColor: Colors.white,
        title: const Text('مشوار — الدليفري', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        actions: [
          IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
          IconButton(
            onPressed: () async {
              await Api.logout();
              widget.onLogout();
            },
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: !approved ? _pending() : _approved(),
    );
  }

  Widget _pending() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(26),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.hourglass_top, size: 54, color: Color(0xFFC98A12)),
            const SizedBox(height: 14),
            const Text('حسابك مستني موافقة',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            const Text(
              'صاحب التطبيق لازم يوافق على حسابك قبل ما تستلم مشاوير. هتقدر تدخل وتستلم أول ما يتم الموافقة.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13.5, color: Color(0xFF5B6B63), height: 1.6),
            ),
            const SizedBox(height: 18),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: brand),
              onPressed: _load,
              child: const Text('تحقق تاني'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _approved() {
    final mine = jobs.where((j) => j['courier_id'] != null).toList();
    final pool = jobs.where((j) => j['courier_id'] == null).toList();
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF1F2937),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                const Icon(Icons.delivery_dining, color: Colors.amber, size: 30),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name ?? 'دليفري',
                          style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w800)),
                      Text(available ? 'متاح للمشاوير' : 'مش متاح دلوقتي',
                          style: const TextStyle(color: Color(0xCCFFFFFF), fontSize: 12)),
                    ],
                  ),
                ),
                Switch(
                  value: available,
                  activeColor: Colors.amber,
                  onChanged: _toggleAvailability,
                ),
              ],
            ),
          ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text('خطأ: $error', style: const TextStyle(color: Colors.red, fontSize: 12)),
            ),
          const SizedBox(height: 16),
          if (mine.isNotEmpty) ...[
            const Text('مشاويري', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: brandDark)),
            const SizedBox(height: 8),
            ...mine.map((j) => _jobCard(j, mine: true)),
            const SizedBox(height: 12),
          ],
          const Text('مشاوير جديدة', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: brandDark)),
          const SizedBox(height: 8),
          if (pool.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Text('مفيش مشاوير متاحة دلوقتي', style: TextStyle(color: Color(0xFF5B6B63))),
            ),
          ...pool.map((j) => _jobCard(j, mine: false)),
        ],
      ),
    );
  }

  Widget _jobCard(Map<String, dynamic> j, {required bool mine}) {
    final status = j['status']?.toString() ?? 'preparing';
    final fee = (j['courier_fee'] as num?)?.toInt() ?? 0;
    final km = (j['distance_km'] as num?)?.toDouble();
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(13),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text('#${j['code']}',
                    style: const TextStyle(fontWeight: FontWeight.w800, color: brandDark)),
                const SizedBox(width: 8),
                if (status != 'preparing')
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                        color: brand.withOpacity(0.12), borderRadius: BorderRadius.circular(20)),
                    child: Text(statusLabels[status] ?? status,
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: brandDark)),
                  ),
                const Spacer(),
                Text(mine ? 'هتكسب ${fee == 0 ? "—" : fee} ج' : 'الأجر ~ ${_estFee(j)} ج',
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Color(0xFF1F6E4E))),
              ],
            ),
            const SizedBox(height: 8),
            _row(Icons.storefront, 'من: ${j['store_id'] == null ? "المحل" : "المحل"}'),
            _row(Icons.location_on_outlined, 'إلى: ${j['address'] ?? ''}'),
            _row(Icons.straighten, km == null ? 'المسافة: تُحسب عند القبول' : 'المسافة: ${km.toStringAsFixed(1)} كم'),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: mine
                      ? OutlinedButton(
                          onPressed: () => _openDetails(j),
                          child: const Text('تفاصيل المشوار'),
                        )
                      : FilledButton(
                          style: FilledButton.styleFrom(backgroundColor: brand),
                          onPressed: available ? () => _accept(j) : null,
                          child: Text(available ? 'اقبل المشوار' : 'شغّل «متاح» الأول'),
                        ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  int _estFee(Map<String, dynamic> j) {
    final total = (j['total'] as num?)?.toInt() ?? 0;
    final f = (total * 0.15).round();
    return f < 10 ? 10 : f;
  }

  Widget _row(IconData icon, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(
          children: [
            Icon(icon, size: 15, color: const Color(0xFF7A8A82)),
            const SizedBox(width: 6),
            Expanded(
                child: Text(text,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12.5, color: Color(0xFF3F4A44)))),
          ],
        ),
      );

  Future<void> _accept(Map<String, dynamic> j) async {
    try {
      final r = await Api.acceptJob(j['id'].toString());
      if (r['result'] == 'accepted') {
        _snack('اتقبل المشوار — هتكسب ${r['courier_fee']} ج');
        await _load();
      } else {
        _snack('ماحصلش: ${r['result']}');
        await _load();
      }
    } catch (e) {
      _snack('ماحصلش: $e');
    }
  }

  Future<void> _openDetails(Map<String, dynamic> j) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => JobDetails(order: j, onChanged: _load)));
  }
}

class JobDetails extends StatefulWidget {
  final Map<String, dynamic> order;
  final Future<void> Function() onChanged;
  const JobDetails({super.key, required this.order, required this.onChanged});

  @override
  State<JobDetails> createState() => _JobDetailsState();
}

class _JobDetailsState extends State<JobDetails> {
  late String status = widget.order['status']?.toString() ?? 'accepted';
  bool busy = false;

  Future<void> _set(String s) async {
    setState(() => busy = true);
    try {
      final r = await Api.setJobStatus(widget.order['id'].toString(), s);
      if (r['result'] == 'ok') {
        setState(() => status = s);
        await widget.onChanged();
      } else {
        _snack('ماحصلش: ${r['result']}');
      }
    } catch (e) {
      _snack('ماحصلش: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _call(String phone) async {
    final uri = Uri.parse('tel:$phone');
    if (!await launchUrl(uri)) _snack('مش قادر أفتح الاتصال');
  }

  Future<void> _map(String address) async {
    final uri = Uri.parse('https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(address)}');
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) _snack('مش قادر أفتح الخريطة');
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.order;
    final steps = const [
      ['accepted', 'قبلت المشوار'],
      ['picked_up', 'استلمت من المحل'],
      ['on_the_way', 'أنا في الطريق'],
      ['delivered', 'تم التوصيل'],
    ];
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF1F2937),
        foregroundColor: Colors.white,
        title: Text('مشوار #${o['code']}'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFE3E8E5))),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('من: المحل', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                Text('إلى: ${o['address'] ?? ''}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                Text('الإجمالي: ${o['total']} ج  •  كاش عند الاستلام',
                    style: const TextStyle(fontSize: 12.5, color: Color(0xFF5B6B63))),
                Text('أجرك: ${o['courier_fee'] ?? '—'} ج',
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Color(0xFF1F6E4E))),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _map(o['address']?.toString() ?? ''),
                  icon: const Icon(Icons.map_outlined, size: 18),
                  label: const Text('الخريطة'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _call(o['phone']?.toString() ?? ''),
                  icon: const Icon(Icons.call, size: 18),
                  label: const Text('اتصل بالعميل'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Text('حالة المشوار', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          ...steps.map((s) {
            final done = steps.indexWhere((x) => x[0] == status) >= steps.indexWhere((x) => x[0] == s[0]);
            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: done ? brand.withOpacity(0.10) : Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE3E8E5)),
              ),
              child: Row(
                children: [
                  Icon(done ? Icons.check_circle : Icons.circle_outlined,
                      size: 18, color: done ? brand : const Color(0xFFB9C4BE)),
                  const SizedBox(width: 8),
                  Expanded(child: Text(s[1], style: const TextStyle(fontSize: 13))),
                  if (s[0] == status)
                    const Text('الحالة الحالية',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: brandDark)),
                ],
              ),
            );
          }),
          const SizedBox(height: 6),
          if (status == 'accepted')
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: brand),
              onPressed: busy ? null : () => _set('picked_up'),
              child: const Text('استلمت من المحل'),
            ),
          if (status == 'picked_up')
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: brand),
              onPressed: busy ? null : () => _set('on_the_way'),
              child: const Text('أنا في الطريق'),
            ),
          if (status == 'on_the_way')
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: brand),
              onPressed: busy ? null : () => _set('delivered'),
              child: const Text('تم التوصيل'),
            ),
          if (status == 'accepted')
            TextButton(
              onPressed: busy
                  ? null
                  : () async {
                      try {
                        await Api.releaseJob(o['id'].toString());
                        await widget.onChanged();
                        if (mounted) Navigator.of(context).pop();
                      } catch (e) {
                        _snack('ماحصلش: $e');
                      }
                    },
              child: const Text('سيب المشوار', style: TextStyle(color: Color(0xFFB3261E))),
            ),
        ],
      ),
    );
  }
}
