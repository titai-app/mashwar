import 'package:flutter/material.dart';

import '../data.dart';
import '../main.dart';
import '../state.dart';

class PhoneScreen extends StatefulWidget {
  const PhoneScreen({super.key});

  @override
  State<PhoneScreen> createState() => _PhoneScreenState();
}

/// أرقام النسخة التجريبية: تدخل بكود 1234 من غير رسالة حقيقية.
/// أي رقم تاني لازم كود SMS حقيقي (لسه مش مفعّل لحد ما فايربيز يتربط).
const demoPhones = <String>['01012345678', '01023278289'];

class _PhoneScreenState extends State<PhoneScreen> {
  final _phone = TextEditingController();
  final _code = TextEditingController();
  final _name = TextEditingController();
  int _step = 0;
  String? _error;

  @override
  void dispose() {
    _phone.dispose();
    _code.dispose();
    _name.dispose();
    super.dispose();
  }

  String _normalize(String raw) {
    var p = raw.replaceAll(RegExp(r'[\s\-()]'), '');
    if (p.startsWith('+20')) p = '0${p.substring(3)}';
    if (p.startsWith('20') && p.length == 12) p = '0${p.substring(2)}';
    return p;
  }

  void _next() {
    setState(() => _error = null);
    if (_step == 0) {
      final p = _normalize(_phone.text);
      if (!RegExp(r'^01[0-9]{9}$').hasMatch(p)) {
        setState(() => _error = 'اكتب رقم موبايل مصري صح (11 رقم يبدأ ب 01)');
        return;
      }
      if (!demoPhones.contains(p)) {
        setState(() => _error = 'الرسايل الحقيقية لسه مش مفعّلة. جرّب رقم تجريبي دلوقتي، ولما نفعّل الرسايل هتقدر تدخل برقمك.');
        return;
      }
      _phone.text = p;
      setState(() => _step = 1);
    } else if (_step == 1) {
      if (_code.text.trim() != AppState.demoCode) {
        setState(() => _error = 'الكود غلط، جرّب تاني');
        return;
      }
      setState(() => _step = 2);
    } else {
      final name = _name.text.trim().replaceAll(RegExp(r'\s+'), ' ');
      if (!RegExp(r'^[\u0621-\u064A\u0660-\u0669\s]{3,40}$').hasMatch(name)) {
        setState(() => _error = 'اكتب اسمك بالحروف العربية (٣ حروف على الأقل)');
        return;
      }
      AppState.instance.signIn(name, _phone.text);
    }
  }

  @override
  Widget build(BuildContext context) {
    final titles = ['أهلاً بيك في مشوار', 'اكتب كود التحقق', 'اسمك إيه؟'];
    final subs = [
      'سيدي سالم — طلبات من أي محل، وطرد بيوصلك.',
      'الرقم: ${_phone.text}',
      'عشان المحل والدليفري يعرفوا يكلموك صح.',
    ];

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 28, 18, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Center(child: Logo(size: 76)),
              const SizedBox(height: 18),
              Text(titles[_step],
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: ink)),
              const SizedBox(height: 6),
              Text(subs[_step],
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 13, color: muted, fontWeight: FontWeight.w600)),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFFF7FBF8),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFD9E8DE)),
                ),
                child: const Text(
                  'نسخة تجريبية — الكود 1234، مفيش رسالة SMS ولا طلب حقيقي',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11.5, color: Color(0xFF3F6353), fontWeight: FontWeight.w700, height: 1.5),
                ),
              ),
              const SizedBox(height: 20),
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
                    if (_step == 0) ...[
                      const Text('رقم الموبايل', style: _label),
                      const SizedBox(height: 6),
                      TextField(
                        key: const ValueKey('phone'),
                        controller: _phone,
                        keyboardType: TextInputType.phone,
                        textDirection: TextDirection.ltr,
                        decoration: const InputDecoration(hintText: '01xxxxxxxxx'),
                      ),
                    ],
                    if (_step == 1) ...[
                      const Text('الكود', style: _label),
                      const SizedBox(height: 6),
                      TextField(
                        key: const ValueKey('code'),
                        controller: _code,
                        keyboardType: TextInputType.number,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: 8),
                        decoration: const InputDecoration(hintText: '٤ أرقام'),
                      ),
                    ],
                    if (_step == 2) ...[
                      const Text('الاسم', style: _label),
                      const SizedBox(height: 6),
                      TextField(
                        key: const ValueKey('name'),
                        controller: _name,
                        keyboardType: TextInputType.name,
                        textCapitalization: TextCapitalization.words,
                        textInputAction: TextInputAction.done,
                        decoration: const InputDecoration(hintText: 'مثال: محمود خليفه'),
                      ),
                    ],
                    if (_error != null) ...[
                      const SizedBox(height: 8),
                      Text(_error!, style: const TextStyle(fontSize: 11.5, color: Color(0xFFD13A3F), fontWeight: FontWeight.w700)),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),
              FilledButton(
                onPressed: _next,
                child: Text(_step == 2 ? 'خلاص، ادخل' : (_step == 1 ? 'تحقق وادخل' : 'أرسل كود التحقق')),
              ),
              if (_step > 0)
                TextButton(
                  onPressed: () => setState(() {
                    _step = _step == 2 ? 1 : 0;
                    _error = null;
                  }),
                  child: const Text('رجوع'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

const _label = TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: ink);
