import 'package:flutter/material.dart';

import '../auth.dart';
import '../backend.dart';
import '../data.dart';
import '../state.dart';

/// لوحة المالك: كل الطلبات — بتتفتح بكلمة السر تاني.
class OwnerOrdersScreen extends StatefulWidget {
  const OwnerOrdersScreen({super.key});

  @override
  State<OwnerOrdersScreen> createState() => _OwnerOrdersScreenState();
}

class _OwnerOrdersScreenState extends State<OwnerOrdersScreen> {
  final _pass = TextEditingController();
  bool _busy = false;
  String? _error;
  List<Map<String, dynamic>>? _rows;

  @override
  void dispose() {
    _pass.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (_pass.text.isEmpty) {
      setState(() => _error = 'اكتب كلمة السر');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final token = await Auth.sessionToken();
    if (token == null || token.isEmpty) {
      setState(() {
        _busy = false;
        _error = 'محتاج تدخل بحسابك تاني.';
      });
      return;
    }
    final res = await Auth.ownerOrders(token);
    if (!mounted) return;
    setState(() => _busy = false);
    final r = res?['result']?.toString();
    if (r == 'ok') {
      final list = (res?['orders'] as List? ?? []);
      setState(() {
        _rows = list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      });
      return;
    }
    setState(() => _error = switch (r) {
          'not_owner' => 'الحساب ده مش مالك.',
          'bad_password' => 'كلمة السر غلط.',
          'locked' => 'محاولات كتير. استنى ٥ دقايق.',
          _ => 'مش قادرين نجيب الطلبات دلوقتي.',
        });
  }

  String _statusAr(String s) => switch (s) {
        'new' => 'جديد',
        'preparing' => 'بيتجهز',
        'accepted' => 'الدليفري استلم المشوار',
        'picked_up' => 'الدليفري استلم الطلب',
        'on_the_way' => 'في الطريق',
        'delivered' => 'اتسلّم',
        'cancelled' => 'ملغي',
        _ => s,
      };

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    return Scaffold(
      appBar: AppBar(title: const Text('لوحة المالك')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            if (rows == null) ...[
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
                    const Text('كلمة السر', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: ink)),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _pass,
                      obscureText: true,
                      textDirection: TextDirection.ltr,
                      decoration: const InputDecoration(hintText: '••••••'),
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
              FilledButton(
                onPressed: _busy ? null : _load,
                child: _busy
                    ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Text('اعرض كل الطلبات'),
              ),
            ] else ...[
              Row(
                children: [
                  Text('${rows.length} طلب',
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: ink)),
                  const Spacer(),
                  TextButton(onPressed: _busy ? null : _load, child: const Text('تحديث')),
                ],
              ),
              const SizedBox(height: 6),
              for (final r in rows)
                Container(
                  margin: const EdgeInsets.only(bottom: 9),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: line),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Text('#${r['code'] ?? ''}',
                              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: brandDark)),
                          const Spacer(),
                          Text(_statusAr((r['status'] ?? '').toString()),
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: muted)),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text('${r['customer_name'] ?? ''} — ${r['phone'] ?? ''}',
                          style: const TextStyle(fontSize: 12.5, color: ink2, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 2),
                      Text(
                        '${r['total'] ?? 0} ج.م'
                        '${(r['courier_name'] ?? '').toString().isEmpty ? '' : ' · الدليفري: ${r['courier_name']}'}',
                        style: const TextStyle(fontSize: 12, color: muted, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
