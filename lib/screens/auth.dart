import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../backend.dart';
import '../config.dart';
import '../data.dart';
import '../main.dart';
import '../state.dart';

/// أرقام النسخة التجريبية: تدخل بكود 1234 من غير رسالة حقيقية.
const demoPhones = <String>['01012345678', '01023278289'];

/// اسم ثلاثي: ٣ مقاطع على الأقل، حروف عربية أو إنجليزية بس، من غير أرقام أو رموز.
bool isFullName(String raw) {
  final t = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
  if (t.length < 5) return false;
  if (t.split(' ').length < 3) return false;
  return RegExp(r'^[\u0621-\u064Aa-zA-Z ]+$').hasMatch(t);
}

class PhoneScreen extends StatefulWidget {
  const PhoneScreen({super.key});

  @override
  State<PhoneScreen> createState() => _PhoneScreenState();
}

class _PhoneScreenState extends State<PhoneScreen> {
  final _phone = TextEditingController();
  final _code = TextEditingController();
  final _name = TextEditingController();
  final _pass = TextEditingController();
  final _email = TextEditingController();

  /// auth | code | email | name | password
  String _stage = 'auth';
  String _channel = 'sms'; // sms | email
  bool _signup = false; // جوه مسار حساب جديد أو استعادة كلمة السر
  bool _reset = false; // استعادة كلمة سر لحساب موجود
  bool _claim = false; // تعيين كلمة سر المالك أول مرة
  String? _verificationId;
  String? _ticket; // تذكرة تحقق الرقم (١٥ دقيقة)
  bool _busy = false;
  bool _showPass = false;
  String? _error;
  String? _rawError; // نص خطأ Firebase الأصلي (للتشخيص)
  bool _canEmail = false; // يظهر زر الإيميل بعد فشل SMS

  @override
  void dispose() {
    _phone.dispose();
    _code.dispose();
    _name.dispose();
    _pass.dispose();
    _email.dispose();
    super.dispose();
  }

  String _normalize(String raw) {
    var p = raw.replaceAll(RegExp(r'[\s\-()]'), '');
    if (p.startsWith('+20')) p = '0${p.substring(3)}';
    if (p.startsWith('20') && p.length == 12) p = '0${p.substring(2)}';
    return p;
  }

  void _backToAuth([String? message]) {
    setState(() {
      _stage = 'auth';
      _signup = false;
      _reset = false;
      _claim = false;
      _channel = 'sms';
      _busy = false;
      _error = message;
    });
  }

  /// فشل إرسال SMS: منعرضش الإيميل غير لما تخلص الرسايل، وغير كده نقول السبب.
  void _smsFailed(String code, String? message, {String? extra}) {
    final raw = 'Firebase: $code${(message == null || message.isEmpty) ? '' : ' — $message'}'
        '${extra == null ? '' : ' | $extra'}';
    final limitHit = code == 'too-many-requests' ||
        code == 'quota-exceeded' ||
        (message ?? '').toLowerCase().contains('quota');
    final reason = switch (code) {
      'too-many-requests' || 'quota-exceeded' => 'خلصت رسايل النهاردة. تقدر تدخل بالبريد الإلكتروني دلوقتي.',
      'operation-not-allowed' => 'إرسال الرسايل مش مفعّل للمنطقة دي في إعدادات Firebase.',
      'app-not-authorized' => 'إعداد Firebase للتطبيق ناقص (بصمة التطبيق SHA-1).',
      'invalid-phone-number' => 'الرقم مش صحيح. اكتب 11 رقم يبدأ بـ 01.',
      'missing-phone-number' => 'اكتب رقم الموبايل.',
      'network-request-failed' => 'النت قطع. اتأكد من الاتصال وجرّب تاني.',
      'internal-error' => 'خطأ من خدمة الرسايل. جرّب تاني بعد شوية.',
      _ => 'مش قادرين نبعت الرسالة دلوقتي. جرّب تاني.',
    };
    setState(() {
      _busy = false;
      _error = reason;
      _rawError = raw;
      _canEmail = true;
      if (limitHit) {
        _channel = 'email';
        _stage = 'email';
      }
    });
  }

  // ---------------- الدخول بكلمة السر ----------------
  /// بنجيب تذكرة التحقق من دالة Edge بعد ما Firebase يأكد الرقم.
  Future<String?> _fetchTicket() async {
    try {
      final u = fb.FirebaseAuth.instance.currentUser;
      final idToken = await u?.getIdToken();
      if (idToken == null) return null;
      return Backend.verifyPhone(idToken);
    } catch (_) {
      return null;
    }
  }

  Future<void> _login() async {
    final p = _normalize(_phone.text);
    if (!RegExp(r'^01[0-9]{9}$').hasMatch(p)) {
      setState(() => _error = 'الرقم لازم 11 رقم يبدأ بـ 01');
      return;
    }
    if (_pass.text.isEmpty) {
      setState(() => _error = 'اكتب كلمة السر');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _phone.text = p;
    });
    final res = await Backend.accountLogin(phone: p, password: _pass.text);
    if (!mounted) return;
    setState(() => _busy = false);
    final r = res?['result']?.toString();
    if (r == 'ok') {
      final name = (res?['name'] ?? '').toString();
      AppState.instance.ownerMode = (res?['role'] ?? '') == 'owner';
      await Backend.ensureAnonymous();
      await Backend.ensureProfile();
      AppState.instance.signIn(name.isEmpty ? 'عميل' : name, p);
      return;
    }
    if (r == 'pending_approval') {
      setState(() => _error = 'حسابك مستني موافقة صاحب التطبيق. جرّب تدخل بعد ما يتم.');
      return;
    }
    if (r == 'password_not_set') {
      _claim = true;
      _reset = true;
      await _startVerify(reset: true);
      return;
    }
    setState(() {
      _rawError = 'account_login → $r';
      _error = switch (r) {
        'bad_credentials' => 'الرقم أو كلمة السر غلط.',
        'locked' => 'جرّبنا كتير. استنى ٥ دقايق وجرّب تاني.',
        _ => 'مش قادرين ندخل دلوقتي. جرّب تاني بعد شوية.',
      };
    });
  }

  // ---------------- حساب جديد / استعادة ----------------
  Future<void> _startVerify({bool reset = false}) async {
    if (!BackendConfig.smsVerification) {
      final p0 = _normalize(_phone.text);
      if (!RegExp(r'^01[0-9]{9}$').hasMatch(p0)) {
        setState(() => _error = 'الرقم لازم 11 رقم يبدأ بـ 01');
        return;
      }
      setState(() {
        _phone.text = p0;
        _ticket = '';
        _signup = true;
        _reset = reset;
        _error = null;
        _stage = _claim ? 'password' : 'name';
      });
      return;
    }
    final p = _normalize(_phone.text);
    if (!RegExp(r'^01[0-9]{9}$').hasMatch(p)) {
      setState(() => _error = 'الرقم لازم 11 رقم يبدأ بـ 01');
      return;
    }
    setState(() {
      _phone.text = p;
      _signup = true;
      _reset = reset;
      _error = null;
    });
    await _sendSms(p);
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
            if (mounted) {
              setState(() {
                _stage = _reset ? 'password' : 'name';
                _busy = false;
              });
            }
          } catch (_) {}
        },
        verificationFailed: (e) {
          _smsFailed(e.code, e.message);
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
      if (mounted && _stage == 'auth') setState(() => _busy = false);
    } catch (e) {
      _smsFailed('client-error', e.toString());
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
    if (code.isEmpty) {
      setState(() => _error = 'اكتب الكود');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    Future<void> done() async {
      final t = await _fetchTicket();
      if (!mounted) return;
      if (t == null) {
        setState(() {
          _busy = false;
          _error = 'الرقم اتأكد عندك، بس مش قادرين نأخد تصريح التسجيل دلوقتي. جرّب تاني بعد شوية.';
        });
        return;
      }
      setState(() {
        _ticket = t;
        _busy = false;
        _stage = _reset ? 'password' : 'name';
      });
    }

    if (_channel == 'sms') {
      try {
        final cred = fb.PhoneAuthProvider.credential(
          verificationId: _verificationId ?? '',
          smsCode: code,
        );
        await fb.FirebaseAuth.instance.signInWithCredential(cred);
        await done();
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
      await done();
    } catch (e) {
      setState(() {
        _busy = false;
        _error = 'مش قادرين نتحقق من الكود دلوقتي. جرّب تاني.';
      });
    }
  }

  Future<void> _savePassword() async {
    if (_pass.text.length < 6) {
      setState(() => _error = 'كلمة السر ٦ حروف أو أرقام على الأقل');
      return;
    }
    final phone = _normalize(_phone.text);
    setState(() {
      _busy = true;
      _error = null;
    });

    final ticket = _ticket ?? '';
    if (ticket.isEmpty && BackendConfig.smsVerification) {
      setState(() {
        _busy = false;
        _error = 'محتاجين نتأكد من رقمك تاني. ارجع وجرّب.';
      });
      return;
    }

    if (_claim && !BackendConfig.smsVerification) {
      setState(() {
        _busy = false;
        _error = 'كلمة السر مش متظبطة، كلّم صاحب التطبيق.';
        _rawError = 'owner claim يحتاج تذكرة تحقق، والـSMS مقفول';
      });
      return;
    }

    if (_claim) {
      final res = await Backend.ownerClaimPassword(
          phone: phone, newPassword: _pass.text, verifyTicket: ticket);
      if (!mounted) return;
      setState(() => _busy = false);
      final rr = res?['result']?.toString();
      if (rr == 'ok') {
        await Backend.saveToken((res?['token'] ?? '').toString());
        AppState.instance.ownerMode = true;
        await Backend.ensureAnonymous();
        await Backend.ensureProfile();
        AppState.instance.signIn((res?['name'] ?? 'عميل').toString(), phone);
        return;
      }
      setState(() => _error = rr == 'already_set'
          ? 'كلمة السر متعيّنة قبل كده. ادخل بيها.'
          : 'مش قادرين نعيّن كلمة السر دلوقتي.');
      return;
    }

    if (_reset) {
      final res = await Backend.accountSetPassword(
          phone: phone, newPassword: _pass.text, verifyTicket: ticket);
      if (!mounted) return;
      setState(() => _busy = false);
      final rr = res?['result']?.toString() ?? '';
      if (rr == 'ok') {
        AppState.instance.signIn((res?['name'] ?? 'عميل').toString(), phone);
        return;
      }
      if (!BackendConfig.smsVerification) {
        _backToAuth('كلمة السر مش متظبطة، كلّم صاحب التطبيق.');
        setState(() => _rawError = 'account_set_password → $rr');
        return;
      }
      setState(() {
        _error = 'مش قادرين نحفظ كلمة السر دلوقتي. جرّب تاني.';
        _rawError = 'account_set_password → $rr';
      });
      return;
    }

    final name = _name.text.trim().replaceAll(RegExp(r'\s+'), ' ');
    final res = await Backend.accountRegister(
      phone: phone,
      name: name,
      password: _pass.text,
      verifyTicket: ticket,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    final r = res?['result']?.toString();
    if (r == 'ok') {
      AppState.instance.ownerMode = false;
      await Backend.ensureAnonymous();
      await Backend.ensureProfile();
      AppState.instance.signIn(name, phone);
      return;
    }
    if (r == 'exists') {
      _backToAuth('الرقم ده عليه حساب قبل كده. ادخل بكلمة السر.');
      return;
    }
    if (r == 'phone_not_verified') {
      _backToAuth('محتاجين نتأكد من الرقم تاني. جرّب من الأول.');
      return;
    }
    setState(() {
      _error = switch (r) {
        'bad_name' => 'الاسم لازم يكون ثلاثي (٣ مقاطع على الأقل، حروف بس).',
        'bad_phone' => 'الرقم لازم 11 رقم يبدأ بـ 01',
        'bad_password' => 'كلمة السر ٦ حروف أو أرقام على الأقل',
        _ => 'مش قادرين نعمل الحساب دلوقتي. جرّب تاني بعد شوية.',
      };
      _rawError = 'account_register → $r';
    });
  }

  Future<void> _next() async {
    if (_busy) return;
    switch (_stage) {
      case 'auth':
        await _login();
      case 'email':
        await _sendEmailCode();
      case 'code':
        await _verifyCode();
      case 'name':
        final name = _name.text.trim().replaceAll(RegExp(r'\s+'), ' ');
        if (!isFullName(name)) {
          setState(() => _error = 'اكتب اسمك ثلاثي (٣ مقاطع على الأقل، حروف بس، من غير أرقام).');
          return;
        }
        setState(() {
          _name.text = name;
          _error = null;
          _stage = 'password';
        });
      case 'password':
        await _savePassword();
    }
  }

  @override
  Widget build(BuildContext context) {
    const titles = {
      'auth': 'أهلاً بيك في مشوار',
      'email': 'نبعتلك كود على الإيميل',
      'code': 'اكتب كود التحقق',
      'name': 'اسمك إيه؟',
      'password': 'كلمة السر',
    };
    final subs = {
      'auth': 'سيدي سالم — طلبات من أي محل، وطرد بيوصلك.',
      'email': 'الرقم: ${_phone.text}',
      'code': _channel == 'sms' ? 'الرقم: ${_phone.text}' : 'الإيميل: ${_email.text}',
      'name': 'عشان المحل والدليفري يعرفوا يكلموك صح.',
      'password': _reset ? 'كلمة سر جديدة لحسابك.' : 'تدخل بيها في أي وقت، من غير كود تاني.',
    };
    final buttonText = {
      'auth': 'دخول',
      'email': 'ابعت الكود على الإيميل',
      'code': 'تحقق وكمّل',
      'name': 'كمّل',
      'password': _reset ? 'احفظ وادخل' : 'خلاص، اعمل الحساب',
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
                    if (_stage == 'auth') ...[
                      const Text('رقم الموبايل', style: _label),
                      const SizedBox(height: 6),
                      TextField(
                        key: const ValueKey('phone'),
                        controller: _phone,
                        keyboardType: TextInputType.phone,
                        textDirection: TextDirection.ltr,
                        decoration: const InputDecoration(hintText: '01xxxxxxxxx'),
                      ),
                      const SizedBox(height: 12),
                      const Text('كلمة السر', style: _label),
                      const SizedBox(height: 6),
                      TextField(
                        key: const ValueKey('password'),
                        controller: _pass,
                        obscureText: !_showPass,
                        textDirection: TextDirection.ltr,
                        decoration: InputDecoration(
                          hintText: '••••••',
                          suffixIcon: IconButton(
                            icon: Icon(_showPass ? Icons.visibility_off : Icons.visibility,
                                size: 18, color: muted),
                            onPressed: () => setState(() => _showPass = !_showPass),
                          ),
                        ),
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
                      const Text('الاسم الثلاثي', style: _label),
                      const SizedBox(height: 6),
                      TextField(
                        key: const ValueKey('name'),
                        controller: _name,
                        keyboardType: TextInputType.name,
                        textCapitalization: TextCapitalization.words,
                        decoration: const InputDecoration(hintText: 'مثال: محمود أحمد خليفه'),
                      ),
                    ],
                    if (_stage == 'password') ...[
                      const Text('كلمة السر', style: _label),
                      const SizedBox(height: 6),
                      TextField(
                        key: const ValueKey('newpassword'),
                        controller: _pass,
                        obscureText: !_showPass,
                        textDirection: TextDirection.ltr,
                        decoration: InputDecoration(
                          hintText: '٦ حروف أو أرقام على الأقل',
                          suffixIcon: IconButton(
                            icon: Icon(_showPass ? Icons.visibility_off : Icons.visibility,
                                size: 18, color: muted),
                            onPressed: () => setState(() => _showPass = !_showPass),
                          ),
                        ),
                      ),
                    ],
                    if (_error != null) ...[
                      const SizedBox(height: 8),
                      Text(_error!,
                          style: const TextStyle(
                              fontSize: 11.5, color: Color(0xFFD13A3F), fontWeight: FontWeight.w700)),
                    ],
                    if (_rawError != null) ...[
                      const SizedBox(height: 4),
                      Text(_rawError!,
                          style: const TextStyle(fontSize: 9.5, color: Color(0xFF9CA3AF)),
                          textDirection: TextDirection.ltr),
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
              if (_canEmail && _stage != 'email')
                TextButton(
                  onPressed: _busy
                      ? null
                      : () => setState(() {
                            _stage = 'email';
                            _channel = 'email';
                            _error = null;
                          }),
                  child: const Text('جرّب البريد الإلكتروني بدلًا من الرسالة'),
                ),
              if (_stage == 'auth') ...[
                TextButton(
                  onPressed: _busy ? null : () => _startVerify(),
                  child: const Text('حساب جديد'),
                ),
                TextButton(
                  onPressed: _busy ? null : () => _startVerify(reset: true),
                  child: const Text('نسيت كلمة السر؟'),
                ),
              ] else
                TextButton(
                  onPressed: () => _backToAuth(),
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
