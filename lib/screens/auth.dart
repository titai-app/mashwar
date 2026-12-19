import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../config.dart';
import '../data.dart';
import '../main.dart';
import '../state.dart';

class PhoneScreen extends StatefulWidget {
  const PhoneScreen({super.key});

  @override
  State<PhoneScreen> createState() => _PhoneScreenState();
}

/// أرقام النسخة التجريبية: تدخل بكود 1234 من غير رسالة حقيقية.
const demoPhones = <String>['01012345678', '01023278289'];

class _PhoneScreenState extends State<PhoneScreen> {
  final _phone = TextEditingController();
  final _code = TextEditingController();
  final _name = TextEditingController();
  final _email = TextEditingController();

  /// phone | email | code | name
  String _stage = 'phone';
  String _channel = 'sms'; // sms | email
  String? _verificationId;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _phone.dispose();
    _code.dispose();
    _name.dispose();
    _email.dispose();
    super.dispose();
  }

  String _normalize(String raw) {
    var p = raw.replaceAll(RegExp(r'[\s\-()]'), '');
    if (p.startsWith('+20')) p = '0${p.substring(3)}';
    if (p.startsWith('20') && p.length == 12) p = '0${p.substring(2)}';
    return p;
  }

  void _toEmailFallback(String reason) {
    setState(() {
      _channel = 'email';
      _stage = 'email';
      _error = reason;
      _busy = false;
    });
  }

  Future<void> _sendSms(String phone) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final auth = fb.FirebaseAuth.instance;
      await auth.verifyPhoneNumber(
        phoneNumber: '+20${phone.substring(1)}',
        timeout: const Duration(seconds: 60),
        verificationCompleted: (cred) async {
          try {
            await auth.signInWithCredential(cred);
            if (mounted) setState(() => _stage = 'name');
          } catch (_) {}
        },
        verificationFailed: (e) {
          _toEmailFallback(
            'الرسايل مش متاحة دلوقتي (${e.code}). اكتب إيميلك ونبعتلك كود عليه.',
          );
        },
        codeSent: (id, _) {
          if (!mounted) return;
          setState(() {
            _verificationId = id;
            _channel = 'sms';
            _stage = 'code';
            _busy = false;
          });
        },
        codeAutoRetrievalTimeout: (id) => _verificationId = id,
      );
      if (mounted && _stage == 'phone') setState(() => _busy = false);
    } catch (e) {
      _toEmailFallback('تعذّر إرسال الرسالة. اكتب إيميلك ونبعتلك كود عليه.');
    }
  }

  Future<void> _sendEmailCode() async {
    final email = _email.text.trim();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      setState(() => _error = 'اكتب إيميل صح');
      return;
    }
    if (!BackendConfig.enabled) {
      setState(() => _error = 'مش قادرين نبعت الكود دلوقتي. جرّب تاني بعد شوية.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = await http
          .post(
            Uri.parse('${BackendConfig.url}/auth/v1/otp'),
            headers: {'apikey': BackendConfig.anonKey, 'Content-Type': 'application/json'},
            body: jsonEncode({'email': email, 'create_user': true}),
          )
          .timeout(const Duration(seconds: 20));
      if (res.statusCode >= 300) {
        setState(() {
          _busy = false;
          _error = 'مش قادرين نبعت الكود على الإيميل دلوقتي. جرّب تاني بعد شوية.';
        });
        return;
      }
      setState(() {
        _busy = false;
        _channel = 'email';
        _stage = 'code';
        _error = null;
      });
    } catch (e) {
      setState(() {
        _busy = false;
        _error = 'مش قادرين نبعت الكود دلوقتي. اتأكد من النت وجرّب تاني.';
      });
    }
  }

  Future<void> _verifyCode() async {
    final code = _code.text.trim();
    setState(() {
      _busy = true;
      _error = null;
    });
    if (_channel == 'sms') {
      if (demoPhones.contains(_phone.text) && code == AppState.demoCode) {
        setState(() {
          _busy = false;
          _stage = 'name';
        });
        return;
      }
      try {
        final cred = fb.PhoneAuthProvider.credential(
          verificationId: _verificationId ?? '',
          smsCode: code,
        );
        await fb.FirebaseAuth.instance.signInWithCredential(cred);
        setState(() {
          _busy = false;
          _stage = 'name';
        });
      } catch (e) {
        setState(() {
          _busy = false;
          _error = 'الكود غلط أو انتهت صلاحيته. جرّب تاني.';
        });
      }
      return;
    }

    try {
      final res = await http
          .post(
            Uri.parse('${BackendConfig.url}/auth/v1/verify'),
            headers: {'apikey': BackendConfig.anonKey, 'Content-Type': 'application/json'},
            body: jsonEncode({'type': 'email', 'email': _email.text.trim(), 'token': code}),
          )
          .timeout(const Duration(seconds: 20));
      if (res.statusCode >= 300) {
        setState(() {
          _busy = false;
          _error = 'الكود غلط أو انتهت صلاحيته. جرّب تاني.';
        });
        return;
      }
      setState(() {
        _busy = false;
        _stage = 'name';
      });
    } catch (e) {
      setState(() {
        _busy = false;
        _error = 'مش قادرين نتحقق من الكود دلوقتي. جرّب تاني.';
      });
    }
  }

  Future<void> _next() async {
    if (_busy) return;
    setState(() => _error = null);

    if (_stage == 'phone') {
      final p = _normalize(_phone.text);
      if (!RegExp(r'^01[0-9]{9}$').hasMatch(p)) {
        setState(() => _error = 'اكتب رقم موبايل مصري صح (11 رقم يبدأ ب 01)');
        return;
      }
      _phone.text = p;
      if (demoPhones.contains(p)) {
        setState(() {
          _channel = 'sms';
          _stage = 'code';
        });
        return;
      }
      await _sendSms(p);
      return;
    }

    if (_stage == 'email') {
      await _sendEmailCode();
      return;
    }

    if (_stage == 'code') {
      if (_code.text.trim().isEmpty) {
        setState(() => _error = 'اكتب الكود');
        return;
      }
      await _verifyCode();
      return;
    }

    final name = _name.text.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (!RegExp(r'^[\u0621-\u064A\u0660-\u0669\s]{3,40}$').hasMatch(name)) {
      setState(() => _error = 'اكتب اسمك بالحروف العربية (٣ حروف على الأقل)');
      return;
    }
    AppState.instance.signIn(name, _phone.text);
  }

  @override
  Widget build(BuildContext context) {
    const titles = {
      'phone': 'أهلاً بيك في مشوار',
      'email': 'نبعتلك كود على الإيميل',
      'code': 'اكتب كود التحقق',
      'name': 'اسمك إيه؟',
    };
    final subs = {
      'phone': 'سيدي سالم — طلبات من أي محل، وطرد بيوصلك.',
      'email': 'الرقم: ${_phone.text}',
      'code': _channel == 'sms' ? 'الرقم: ${_phone.text}' : 'الإيميل: ${_email.text}',
      'name': 'عشان المحل والدليفري يعرفوا يكلموك صح.',
    };
    final buttonText = {
      'phone': 'أرسل كود التحقق',
      'email': 'ابعت الكود على الإيميل',
      'code': 'تحقق وادخل',
      'name': 'خلاص، ادخل',
    };

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 28, 18, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Center(child: Logo(size: 76)),
              const SizedBox(height: 18),
              Text(titles[_stage]!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: ink)),
              const SizedBox(height: 6),
              Text(subs[_stage]!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 13, color: muted, fontWeight: FontWeight.w600)),
              const SizedBox(height: 12),
              if (demoPhones.contains(_phone.text))
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF7FBF8),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFD9E8DE)),
                  ),
                  child: const Text(
                    'رقم تجريبي — الكود 1234 من غير رسالة',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 11.5, color: Color(0xFF3F6353), fontWeight: FontWeight.w700),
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
                    if (_stage == 'phone') ...[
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
                    if (_stage == 'email') ...[
                      const Text('الإيميل', style: _label),
                      const SizedBox(height: 6),
                      TextField(
                        key: const ValueKey('email'),
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        textDirection: TextDirection.ltr,
                        decoration: const InputDecoration(hintText: 'name@example.com'),
                      ),
                    ],
                    if (_stage == 'code') ...[
                      const Text('الكود', style: _label),
                      const SizedBox(height: 6),
                      TextField(
                        key: const ValueKey('code'),
                        controller: _code,
                        keyboardType: TextInputType.number,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: 8),
                        decoration: const InputDecoration(hintText: 'الكود'),
                      ),
                    ],
                    if (_stage == 'name') ...[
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
                      Text(_error!,
                          style: const TextStyle(
                              fontSize: 11.5, color: Color(0xFFD13A3F), fontWeight: FontWeight.w700)),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),
              FilledButton(
                onPressed: _busy ? null : _next,
                child: _busy
                    ? const SizedBox(
                        height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : Text(buttonText[_stage]!),
              ),
              if (_stage != 'phone')
                TextButton(
                  onPressed: () => setState(() {
                    _stage = 'phone';
                    _error = null;
                    _channel = 'sms';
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
