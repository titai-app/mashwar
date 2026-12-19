import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../api.dart';
import '../data.dart';
import '../config.dart';

/// تسجيل حساب جديد في تطبيق المحلات: محل أو مندوب.
class SignupScreen extends StatefulWidget {
  final VoidCallback onDone;
  const SignupScreen({super.key, required this.onDone});

  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> {
  final name = TextEditingController();
  final email = TextEditingController();
  final phone = TextEditingController();
  final pass = TextEditingController();
  final address = TextEditingController();
  final storeName = TextEditingController();

  String role = 'merchant'; // merchant | courier
  XFile? photo;
  bool busy = false;
  bool show = false;
  bool registered = false;
  String? error;
  String? rawError;

  @override
  void dispose() {
    name.dispose();
    email.dispose();
    phone.dispose();
    pass.dispose();
    address.dispose();
    storeName.dispose();
    super.dispose();
  }

  String _norm(String raw) {
    var p = raw.replaceAll(RegExp(r'[\s\-()]'), '');
    if (p.startsWith('+20')) p = '0${p.substring(3)}';
    if (p.startsWith('20') && p.length == 12) p = '0${p.substring(2)}';
    return p;
  }

  bool _isEmail(String v) => RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v);

  bool _fullName(String v) {
    final t = v.trim().replaceAll(RegExp(r'\s+'), ' ');
    return t.length >= 5 &&
        t.split(' ').length >= 3 &&
        RegExp(r'^[\u0621-\u064Aa-zA-Z ]+$').hasMatch(t);
  }

  Future<void> _pick() async {
    try {
      final x = await ImagePicker()
          .pickImage(source: ImageSource.gallery, imageQuality: 70, maxWidth: 900);
      if (x == null) return;
      setState(() {
        photo = x;
        error = null;
      });
    } catch (_) {
      setState(() => error = 'مش قادرين نفتح الصور. جرّب تاني.');
    }
  }

  Future<void> _submit() async {
    final p = _norm(phone.text);
    if (!_fullName(name.text)) {
      setState(() => error = 'الاسم لازم يكون ثلاثي (٣ مقاطع على الأقل، حروف بس).');
      return;
    }
    if (!_isEmail(email.text.trim())) {
      setState(() => error = 'اكتب بريد إلكتروني صح');
      return;
    }
    if (!RegExp(r'^01[0-9]{9}$').hasMatch(p)) {
      setState(() => error = 'الرقم لازم 11 رقم يبدأ بـ 01');
      return;
    }
    if (pass.text.length < 6) {
      setState(() => error = 'كلمة السر ٦ حروف أو أرقام على الأقل');
      return;
    }
    if (address.text.trim().isEmpty) {
      setState(() => error = 'اكتب العنوان');
      return;
    }
    if (role == 'courier' && photo == null) {
      setState(() => error = 'لازم ترفع صورتك الشخصية قبل التسجيل.');
      return;
    }
    if (role == 'merchant' && storeName.text.trim().length < 2) {
      setState(() => error = 'اكتب اسم المحل');
      return;
    }

    setState(() {
      busy = true;
      error = null;
      rawError = null;
    });
    try {
      String? photoUrl;
      if (role == 'courier' && photo != null) {
        var bytes = await photo!.readAsBytes();
        final ext = photo!.name.contains('.') ? photo!.name.split('.').last.toLowerCase() : 'jpg';
        // الحد ٥ ميجا — لو أكبر بنصغّرها ونحاول تاني
        if (bytes.length > 5 * 1024 * 1024) {
          final smaller = await ImagePicker()
              .pickImage(source: ImageSource.gallery, imageQuality: 35, maxWidth: 700);
          if (smaller != null) bytes = await smaller.readAsBytes();
        }
        if (bytes.length > 5 * 1024 * 1024) {
          setState(() {
            busy = false;
            error = 'الصورة أكبر من ٥ ميجا. اختار صورة أصغر.';
          });
          return;
        }
        photoUrl = await Api.uploadAvatar(p, bytes, ext);
      }
      final d = await Api.registerAccount(
        name: name.text.trim(),
        phone: p,
        password: pass.text,
        role: role,
        email: email.text.trim().toLowerCase(),
        photoUrl: photoUrl,
        address: address.text.trim(),
      );
      if (!mounted) return;
      setState(() => busy = false);
      final r = d['result']?.toString();
      if (r == 'ok') {
        if (role == 'merchant') {
          // المحل بيتعمل مقفول ومربوط برقمه، والمالك هو اللي يفتحه بعد الموافقة
          await Api.merchantCreateStore(
              name: storeName.text.trim(), address: address.text.trim());
        }
        widget.onDone();
        return;
      }
      setState(() {
        error = switch (r) {
          'exists' => 'الرقم ده عليه حساب قبل كده. ادخل بكلمة السر.',
          'bad_name' => 'الاسم لازم يكون ثلاثي (حروف بس).',
          'bad_phone' => 'الرقم لازم 11 رقم يبدأ بـ 01',
          'bad_password' => 'كلمة السر ٦ حروف أو أرقام على الأقل',
          'phone_not_verified' => 'التسجيل مش متاح دلوقتي، جرّب بعد شوية.',
          _ => 'مش قادرين نعمل الحساب دلوقتي. جرّب تاني.',
        };
        rawError = 'result: $r';
      });
    } on ApiError catch (e) {
      setState(() {
        busy = false;
        error = e.message;
      });
    } catch (e) {
      setState(() {
        busy = false;
        error = 'مش قادرين نعمل الحساب دلوقتي. اتأكد من النت وجرّب تاني.';
        rawError = e.toString();
      });
    }
  }

  Future<void> _checkApproval() async {
    setState(() => busy = true);
    final d = await Api.myAccount();
    if (!mounted) return;
    setState(() => busy = false);
    if (d['result'] == 'ok' && d['is_approved'] == true) {
      widget.onDone();
      return;
    }
    if (d['result'] == 'unavailable') {
      setState(() => error = 'التحقق مش متاح دلوقتي. جرّب تدخل عادي بعد شوية.');
      return;
    }
    setState(() => error = 'لسه مستني موافقة صاحب التطبيق.');
  }

  @override
  Widget build(BuildContext context) {
    if (registered) return _pending();
    return Scaffold(
      appBar: AppBar(title: const Text('حساب جديد')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Text('انت إيه؟',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: brandDark)),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(child: _roleBtn('merchant', 'محل', Icons.storefront)),
                const SizedBox(width: 10),
                Expanded(child: _roleBtn('courier', 'مندوب', Icons.delivery_dining)),
              ],
            ),
            const SizedBox(height: 16),
            TextField(
              controller: name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                  labelText: 'الاسم الثلاثي', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: email,
              keyboardType: TextInputType.emailAddress,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(
                  labelText: 'البريد الإلكتروني', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: phone,
              keyboardType: TextInputType.phone,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(
                  labelText: 'رقم الموبايل', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: pass,
              obscureText: !show,
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(
                labelText: 'كلمة السر',
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  icon: Icon(show ? Icons.visibility_off : Icons.visibility, size: 19),
                  onPressed: () => setState(() => show = !show),
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: address,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                  labelText: 'العنوان (المنطقة)', border: OutlineInputBorder()),
            ),
            if (role == 'merchant') ...[
              const SizedBox(height: 12),
              TextField(
                controller: storeName,
                decoration: const InputDecoration(
                    labelText: 'اسم المحل', border: OutlineInputBorder()),
              ),
            ],
            if (role == 'courier') ...[
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: busy ? null : _pick,
                icon: const Icon(Icons.add_a_photo_outlined, size: 18),
                label: Text(photo == null ? 'ارفع صورتك الشخصية (مطلوبة)' : 'غيّر الصورة'),
              ),
              if (photo != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text('الصورة: ${photo!.name}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 12, color: Color(0xFF6B7280))),
                ),
            ],
            if (error != null) ...[
              const SizedBox(height: 12),
              Text(error!,
                  style: const TextStyle(
                      fontSize: 12.5, color: Color(0xFFB91C1C), fontWeight: FontWeight.w700)),
            ],
            if (rawError != null) ...[
              const SizedBox(height: 4),
              Text(rawError!,
                  style: const TextStyle(fontSize: 9.5, color: Color(0xFF9CA3AF)),
                  textDirection: TextDirection.ltr),
            ],
            const SizedBox(height: 18),
            FilledButton(
              onPressed: busy ? null : _submit,
              child: busy
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text('إنشاء الحساب'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _roleBtn(String value, String label, IconData icon) {
    final on = role == value;
    return InkWell(
      onTap: busy ? null : () => setState(() => role = value),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: on ? brand : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: on ? brand : const Color(0xFFDDE5E0), width: 1.5),
        ),
        child: Column(
          children: [
            Icon(icon, color: on ? Colors.white : brandDark, size: 26),
            const SizedBox(height: 6),
            Text(label,
                style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: on ? Colors.white : brandDark)),
          ],
        ),
      ),
    );
  }

  Widget _pending() {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(26),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.check_circle_outline, size: 56, color: brand),
                const SizedBox(height: 14),
                Text(
                    role == 'merchant'
                        ? 'محلك اتسجل ومستني موافقة صاحب التطبيق'
                        : 'تم إنشاء حسابك، مستني موافقة صاحب التطبيق',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: brandDark)),
                const SizedBox(height: 8),
                Text(
                    role == 'merchant'
                        ? 'بعد الموافقة هتقدر تفتح محلك وتستقبل طلبات.'
                        : 'أول ما تتم الموافقة، هتقدر تدخل وتشوف المشاوير.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 13, color: Color(0xFF6B7280), height: 1.7)),
                if (error != null) ...[
                  const SizedBox(height: 10),
                  Text(error!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 12.5, color: Color(0xFFB45309))),
                ],
                const SizedBox(height: 18),
                FilledButton(
                  onPressed: busy ? null : _checkApproval,
                  child: const Text('تحقق من الموافقة'),
                ),
                TextButton(
                  onPressed: () async {
                    await Api.clearAppToken();
                    widget.onDone();
                  },
                  child: const Text('رجوع'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
