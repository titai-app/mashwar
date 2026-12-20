import 'dart:convert';

import 'package:image_picker/image_picker.dart';

import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter/material.dart';

import '../auth.dart';
import '../api.dart';
import '../backend.dart';
import '../config.dart';
import '../data.dart';
import '../main.dart';
import '../state.dart';
import 'forgot.dart';

/// اسم ثلاثي: ٣ مقاطع على الأقل، حروف عربية أو إنجليزية بس.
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
  final _login = TextEditingController();
  final _pass = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _name = TextEditingController();
  final _code = TextEditingController();

  /// auth | signup | code (الكود بيظهر بس لو smsVerification مفتوح)
  String _stage = 'auth';
  bool _busy = false;
  bool _showPass = false;
  String? _error;
  String? _rawError;
  String? _verificationId;
  bool _codeSent = false;
  String _role = 'customer'; // customer | merchant | courier
  final _storeName = TextEditingController();
  final _age = TextEditingController();
  final _wallet = TextEditingController();
  final _address = TextEditingController();
  XFile? _photo;

  @override
  void dispose() {
    _login.dispose();
    _pass.dispose();
    _email.dispose();
    _phone.dispose();
    _name.dispose();
    _code.dispose();
    _storeName.dispose();
    _age.dispose();
    _wallet.dispose();
    _address.dispose();
    super.dispose();
  }

  String _normPhone(String raw) {
    var p = raw.replaceAll(RegExp(r'[\s\-()]'), '');
    if (p.startsWith('+20')) p = '0${p.substring(3)}';
    if (p.startsWith('20') && p.length == 12) p = '0${p.substring(2)}';
    return p;
  }

  bool _isEmail(String v) => RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v);

  void _reset([String? message]) {
    setState(() {
      _stage = 'auth';
      _busy = false;
      _error = message;
      _rawError = null;
    });
  }

  // ---------------- الدخول ----------------
  Future<void> _doLogin() async {
    final id = _login.text.trim();
    if (id.isEmpty) {
      setState(() => _error = 'اكتب البريد الإلكتروني');
      return;
    }
    if (_pass.text.isEmpty) {
      setState(() => _error = 'اكتب كلمة السر');
      return;
    }
    if (!_isEmail(id)) {
      setState(() => _error = 'اكتب بريد إلكتروني صح');
      return;
    }
    final identifier = id.toLowerCase();
    setState(() {
      _busy = true;
      _error = null;
      _rawError = null;
    });
    final res = await Auth.accountLogin(identifier: identifier, password: _pass.text);
    if (!mounted) return;
    setState(() => _busy = false);
    final r = res?['result']?.toString() ?? '';
    if (r == 'ok') {
      AppState.instance.ownerMode = (res?['role'] ?? '') == 'owner';
      await Backend.ensureAnonymous();
      await Backend.ensureProfile();
      final name = (res?['name'] ?? '').toString();
      final role = (res?['role'] ?? 'customer').toString();
      AppState.instance.ownerMode = role == 'owner';
      AppState.instance.signIn(name.isEmpty ? 'عميل' : name, identifier, newRole: role);
      return;
    }
    if (r == 'pending_approval') {
      // مفيش شاشة انتظار في تطبيق العميل
      setState(() {
        _error = 'حسابك لسه مش مفعّل. كلّم صاحب التطبيق.';
        _rawError = 'account_login → pending_approval';
      });
      return;
    }
    setState(() {
      _rawError = 'account_login → ${r.isEmpty ? (res?['status'] ?? res?['body'] ?? 'error') : r}';
      _error = switch (r) {
        'bad_credentials' => 'البريد/الرقم أو كلمة السر غلط.',
        'locked' => 'محاولات كتير. استنى ٥ دقايق.',
        'password_not_set' => 'كلمة السر مش متظبطة، كلّم صاحب التطبيق.',
        'suspended' => 'حسابك موقوف. كلّم صاحب التطبيق.',
        'use_email' => 'ادخل ببريدك الإلكتروني.',
        _ => 'مش قادرين ندخل دلوقتي. جرّب تاني.',
      };
    });
  }

  /// كود التحقق على البريد — إجباري قبل إنشاء أي حساب.
  Future<void> _sendSignupCode() async {
    final email = _email.text.trim().toLowerCase();
    if (!_isEmail(email)) {
      setState(() => _error = 'اكتب بريد إلكتروني صح الأول');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _rawError = null;
    });
    final res = await Auth.sendEmailCode(email: email);
    if (!mounted) return;
    setState(() => _busy = false);
    final r = res?['result']?.toString() ?? '';
    if (r == 'ok') {
      setState(() {
        _codeSent = true;
        _error = null;
      });
      return;
    }
    setState(() {
      _rawError = 'send-email-code → ${r.isEmpty ? (res?['status'] ?? res?['body'] ?? 'error') : r}';
      _error = switch (r) {
        'bad_email' => 'اكتب بريد إلكتروني صح.',
        'rate_limited' => 'طلبت كود كتير. استنى شوية وجرّب تاني.',
        'not_configured' => 'إرسال الإيميل مش متظبط على السيرفر. كلّم صاحب التطبيق.',
        'send_failed' => 'الكود اتكوّن بس الإيميل مخرجش. جرّب تاني.',
        _ => 'مش قادرين نبعت الكود دلوقتي. جرّب تاني.',
      };
    });
  }

  // ---------------- إنشاء حساب ----------------
  Future<void> _doSignup() async {
    final email = _email.text.trim().toLowerCase();
    final name = _name.text.trim().replaceAll(RegExp(r'\s+'), ' ');

    if (!_isEmail(email)) {
      setState(() => _error = 'اكتب بريد إلكتروني صح');
      return;
    }
    if (!_codeSent) {
      setState(() => _error = 'ابعت كود التحقق على بريدك الأول');
      return;
    }
    if (_code.text.trim().length < 4) {
      setState(() => _error = 'اكتب الكود اللي وصلك على البريد');
      return;
    }
    if (!isFullName(name)) {
      setState(() => _error = 'الاسم لازم يكون ثلاثي (٣ مقاطع على الأقل، حروف بس).');
      return;
    }
    if (_pass.text.length < 6) {
      setState(() => _error = 'كلمة السر ٦ حروف أو أرقام على الأقل');
      return;
    }

    if (_role == 'merchant') {
      if (_storeName.text.trim().length < 2) {
        setState(() => _error = 'اكتب اسم المحل');
        return;
      }
      if (_wallet.text.trim().isEmpty) {
        setState(() => _error = 'اكتب رقم الكاش/المحفظة اللي العميل يحوّل عليه');
        return;
      }
    } else {
      final a = int.tryParse(_age.text.trim());
      if (a == null || a < 15 || a > 90) {
        setState(() => _error = 'اكتب السن (رقم بين ١٥ و٩٠)');
        return;
      }
      if (_address.text.trim().isEmpty) {
        setState(() => _error = _role == 'courier' ? 'اكتب عنوانك بالظبط' : 'اكتب عنوانك');
        return;
      }
    }
    if (_role == 'courier') {
      if (_photo == null) {
        setState(() => _error = 'لازم ترفع صورتك الشخصية قبل التسجيل.');
        return;
      }
      if (_address.text.trim().isEmpty) {
        setState(() => _error = 'اكتب عنوانك (المنطقة)');
        return;
      }
    }

    setState(() {
      _busy = true;
      _error = null;
      _rawError = null;
    });

    String? photoUrl;
    if (_role == 'courier' && _photo != null) {
      var bytes = await _photo!.readAsBytes();
      final ext = _photo!.name.contains('.') ? _photo!.name.split('.').last.toLowerCase() : 'jpg';
      if (bytes.length > 5 * 1024 * 1024) {
        final smaller = await ImagePicker()
            .pickImage(source: ImageSource.gallery, imageQuality: 35, maxWidth: 700);
        if (smaller != null) bytes = await smaller.readAsBytes();
      }
      if (bytes.length > 5 * 1024 * 1024) {
        setState(() {
          _busy = false;
          _error = 'الصورة أكبر من ٥ ميجا. اختار صورة أصغر.';
        });
        return;
      }
      try {
        photoUrl = await Api.uploadAvatar(email.replaceAll('@', '_at_'), bytes, ext);
      } on ApiError catch (e) {
        setState(() {
          _busy = false;
          _error = e.message;
        });
        return;
      }
    }

    final res = await Auth.accountRegister(
      email: email,
      name: _role == 'merchant' ? _storeName.text.trim() : name,
      password: _pass.text,
      code: _code.text.trim(),
      role: _role,
      age: _role == 'merchant' ? null : int.tryParse(_age.text.trim()),
      address: _address.text.trim().isEmpty ? null : _address.text.trim(),
      photoUrl: photoUrl,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    final r = res?['result']?.toString() ?? '';
    if (r == 'ok') {
      // لو السيرفر مرجّعش توكن مع التسجيل، بنعمل دخول على طول عشان
      // لوحة المحل والدليفري يلاقوا جلسة صالحة.
      if (Auth.appToken == null || Auth.appToken!.isEmpty) {
        await Auth.accountLogin(identifier: email, password: _pass.text);
      }
      AppState.instance.ownerMode = false;
      if (_role == 'merchant') {
        await Api.merchantCreateStore(
          name: _storeName.text.trim(),
          address: _address.text.trim().isEmpty ? null : _address.text.trim(),
          cashPhone: _wallet.text.trim().isEmpty ? null : _wallet.text.trim(),
        );
      }
      await Backend.ensureAnonymous();
      await Backend.ensureProfile();
      final serverRole = (res?['role'] ?? '').toString();
      final finalRole = serverRole.isEmpty ? _role : serverRole;
      AppState.instance.ownerMode = finalRole == 'owner';
      AppState.instance.signIn(name, '', newRole: finalRole);
      return;
    }
    setState(() {
      _rawError = 'account_register → ${r.isEmpty ? (res?['status'] ?? res?['body'] ?? 'error') : r}';
      _error = switch (r) {
        'exists' || 'email_exists' => 'فيه حساب بالبريد أو الرقم ده. ادخل بكلمة السر.',
        'bad_name' => 'الاسم لازم يكون ثلاثي (حروف بس).',
        'bad_phone' => 'رقم الموبايل لازم 11 رقم يبدأ بـ 01',
        'bad_password' => 'كلمة السر ٦ حروف أو أرقام على الأقل',
        'bad_email' => 'اكتب بريد إلكتروني صح',
        'bad_code' => 'الكود غلط. اتأكد منه أو ابعت كود جديد.',
        'code_used' => 'الكود ده اتستخدم. ابعت كود جديد.',
        'code_expired' => 'الكود انتهت صلاحيته. ابعت كود جديد.',
        'too_many' => 'محاولات كتير. استنى شوية وجرّب تاني.',
        _ => 'مش قادرين نعمل الحساب دلوقتي. جرّب تاني.',
      };
    });
  }

  // ---------------- مسار الرسالة (مقفول دلوقتي) ----------------
  Future<void> _sendSms(String phone) async {
    try {
      final auth = fb.FirebaseAuth.instance;
      await auth.verifyPhoneNumber(
        phoneNumber: '+20${phone.substring(1)}',
        timeout: const Duration(seconds: 60),
        verificationCompleted: (cred) async {
          await auth.signInWithCredential(cred);
          if (mounted) setState(() => _stage = 'signup');
        },
        verificationFailed: (e) => setState(() {
          _busy = false;
          _error = 'مش قادرين نبعت الرسالة دلوقتي.';
          _rawError = 'Firebase: ${e.code} — ${e.message ?? ''}';
        }),
        codeSent: (id, _) => setState(() {
          _verificationId = id;
          _stage = 'code';
          _busy = false;
        }),
        codeAutoRetrievalTimeout: (id) => _verificationId = id,
      );
    } catch (e) {
      setState(() {
        _busy = false;
        _error = 'مش قادرين نبعت الرسالة دلوقتي.';
        _rawError = e.toString();
      });
    }
  }

  Future<void> _next() async {
    if (_busy) return;
    switch (_stage) {
      case 'auth':
        await _doLogin();
      case 'signup':
        await _doSignup();
      case 'code':
        if (_code.text.trim().isEmpty) {
          setState(() => _error = 'اكتب الكود');
          return;
        }
        try {
          final cred = fb.PhoneAuthProvider.credential(
              verificationId: _verificationId ?? '', smsCode: _code.text.trim());
          await fb.FirebaseAuth.instance.signInWithCredential(cred);
          setState(() => _stage = 'signup');
        } catch (_) {
          setState(() => _error = 'الكود غلط أو انتهى.');
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = _stage == 'signup' ? 'حساب جديد' : (_stage == 'code' ? 'كود التحقق' : 'أهلاً بيك في مشوار');
    final sub = _stage == 'signup'
        ? 'اسمك، رقمك، وبريدك — وتبدأ على طول.'
        : (_stage == 'code' ? 'الكود اللي وصلك في الرسالة.' : 'سيدي سالم — طلبات من أي محل، وطرد بيوصلك.');
    final btn = _stage == 'signup' ? 'إنشاء حساب' : (_stage == 'code' ? 'تحقق' : 'دخول');

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 26, 18, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Center(child: Logo(size: 74)),
              const SizedBox(height: 16),
              Text(title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: ink)),
              const SizedBox(height: 6),
              Text(sub,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 13, color: muted, fontWeight: FontWeight.w600)),
              const SizedBox(height: 18),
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
                      const Text('البريد الإلكتروني', style: _label),
                      const SizedBox(height: 6),
                      TextField(
                        key: const ValueKey('login'),
                        controller: _login,
                        textDirection: TextDirection.ltr,
                        decoration: const InputDecoration(hintText: 'name@mail.com'),
                      ),
                      const SizedBox(height: 12),
                      _passField(key: 'password'),
                    ],
                    if (_stage == 'signup') ...[
                      const Text('انت مين؟', style: _label),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(child: _roleBtn('customer', 'عميل', Icons.person_outline)),
                          const SizedBox(width: 8),
                          Expanded(child: _roleBtn('merchant', 'صاحب محل', Icons.storefront)),
                          const SizedBox(width: 8),
                          Expanded(child: _roleBtn('courier', 'دليفري', Icons.delivery_dining)),
                        ],
                      ),
                      const SizedBox(height: 14),
                      const Text('الاسم الثلاثي', style: _label),
                      const SizedBox(height: 6),
                      TextField(
                        key: const ValueKey('name'),
                        controller: _name,
                        textCapitalization: TextCapitalization.words,
                        decoration: const InputDecoration(hintText: 'محمود أحمد خليفه'),
                      ),
                      const SizedBox(height: 12),
                      const Text('البريد الإلكتروني', style: _label),
                      const SizedBox(height: 6),
                      TextField(
                        key: const ValueKey('email'),
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        textDirection: TextDirection.ltr,
                        decoration: const InputDecoration(hintText: 'name@mail.com'),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: _busy ? null : _sendSignupCode,
                        icon: const Icon(Icons.mark_email_read_outlined, size: 18),
                        label: Text(_codeSent ? 'ابعت الكود تاني' : 'ابعت كود التحقق على البريد'),
                      ),
                      if (_codeSent) ...[
                        const SizedBox(height: 12),
                        const Text('الكود اللي وصلك على البريد', style: _label),
                        const SizedBox(height: 6),
                        TextField(
                          key: const ValueKey('emailcode'),
                          controller: _code,
                          keyboardType: TextInputType.number,
                          textAlign: TextAlign.center,
                          decoration: const InputDecoration(hintText: 'الكود'),
                        ),
                      ],
                      const SizedBox(height: 12),
                      _passField(key: 'newpassword'),
                      if (_role == 'merchant') ...[
                        const SizedBox(height: 12),
                        const Text('اسم المحل / الصيدلية / السوبر ماركت', style: _label),
                        const SizedBox(height: 6),
                        TextField(
                          key: const ValueKey('store'),
                          controller: _storeName,
                          decoration: const InputDecoration(hintText: 'مثال: بيتزا النيل'),
                        ),
                        const SizedBox(height: 12),
                        const Text('رقم الكاش / المحفظة (العميل يحوّل عليه الشحن)', style: _label),
                        const SizedBox(height: 6),
                        TextField(
                          key: const ValueKey('wallet'),
                          controller: _wallet,
                          keyboardType: TextInputType.phone,
                          textDirection: TextDirection.ltr,
                          decoration: const InputDecoration(hintText: '01xxxxxxxxx'),
                        ),
                      ] else ...[
                        const SizedBox(height: 12),
                        const Text('السن', style: _label),
                        const SizedBox(height: 6),
                        TextField(
                          key: const ValueKey('age'),
                          controller: _age,
                          keyboardType: TextInputType.number,
                          textDirection: TextDirection.ltr,
                          decoration: const InputDecoration(hintText: 'مثال: 24'),
                        ),
                        const SizedBox(height: 12),
                        Text(_role == 'courier' ? 'العنوان بالظبط' : 'العنوان',
                            style: _label),
                        const SizedBox(height: 6),
                        TextField(
                          key: const ValueKey('address'),
                          controller: _address,
                          decoration: const InputDecoration(hintText: 'مثال: شارع الجيش، سيدي سالم'),
                        ),
                      ],
                      if (_role == 'courier') ...[
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          onPressed: _busy ? null : _pickPhoto,
                          icon: const Icon(Icons.add_a_photo_outlined, size: 18),
                          label: Text(_photo == null ? 'ارفع صورتك الشخصية (مطلوبة)' : 'غيّر الصورة'),
                        ),
                        if (_photo != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text('الصورة: ${_photo!.name}',
                                style: const TextStyle(fontSize: 11.5, color: muted)),
                          ),
                      ],
                    ],
                    if (_stage == 'code') ...[
                      const Text('الكود', style: _label),
                      const SizedBox(height: 6),
                      TextField(
                        key: const ValueKey('code'),
                        controller: _code,
                        keyboardType: TextInputType.number,
                        textAlign: TextAlign.center,
                        decoration: const InputDecoration(hintText: 'الكود'),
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
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : Text(btn),
              ),
              if (_stage == 'auth') ...[
                TextButton(
                  onPressed: _busy
                      ? null
                      : () => Navigator.of(context).push(
                            MaterialPageRoute(builder: (_) => const ForgotPasswordScreen()),
                          ),
                  child: const Text('نسيت كلمة السر؟'),
                ),
                TextButton(
                  onPressed: _busy ? null : () => setState(() {
                        _stage = 'signup';
                        _error = null;
                        _rawError = null;
                      }),
                  child: const Text('حساب جديد'),
                ),
              ]
              else
                TextButton(onPressed: () => _reset(), child: const Text('رجوع')),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickPhoto() async {
    try {
      final x = await ImagePicker()
          .pickImage(source: ImageSource.gallery, imageQuality: 70, maxWidth: 900);
      if (x == null) return;
      setState(() {
        _photo = x;
        _error = null;
      });
    } catch (_) {
      setState(() => _error = 'مش قادرين نفتح الصور. جرّب تاني.');
    }
  }

  Widget _roleBtn(String value, String label, IconData icon) {
    final on = _role == value;
    return InkWell(
      onTap: _busy ? null : () => setState(() => _role = value),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: on ? brand : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: on ? brand : line, width: 1.5),
        ),
        child: Column(
          children: [
            Icon(icon, size: 22, color: on ? Colors.white : brandDark),
            const SizedBox(height: 4),
            Text(label,
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: on ? Colors.white : brandDark)),
          ],
        ),
      ),
    );
  }

  Widget _passField({required String key}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('كلمة السر', style: _label),
        const SizedBox(height: 6),
        TextField(
          key: ValueKey(key),
          controller: _pass,
          obscureText: !_showPass,
          textDirection: TextDirection.ltr,
          decoration: InputDecoration(
            hintText: '٦ حروف أو أرقام على الأقل',
            suffixIcon: IconButton(
              icon: Icon(_showPass ? Icons.visibility_off : Icons.visibility, size: 18, color: muted),
              onPressed: () => setState(() => _showPass = !_showPass),
            ),
          ),
        ),
      ],
    );
  }
}

const _label = TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: ink);
