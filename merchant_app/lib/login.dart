import 'package:flutter/material.dart';

import 'api.dart';
import 'signup.dart';
import 'config.dart';

/// دخول المحلات وصاحب التطبيق والدليفري: رقم + كلمة سر.
class LoginScreen extends StatefulWidget {
  final VoidCallback onDone;
  const LoginScreen({super.key, required this.onDone});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final phone = TextEditingController();
  final pass = TextEditingController();
  bool busy = false;
  bool show = false;
  String? error;
  String? rawError;

  @override
  void dispose() {
    phone.dispose();
    pass.dispose();
    super.dispose();
  }

  String _norm(String raw) {
    var p = raw.replaceAll(RegExp(r'[\s\-()]'), '');
    if (p.startsWith('+20')) p = '0${p.substring(3)}';
    if (p.startsWith('20') && p.length == 12) p = '0${p.substring(2)}';
    return p;
  }

  Future<void> _submit() async {
    final p = _norm(phone.text);
    if (!RegExp(r'^01[0-9]{9}$').hasMatch(p)) {
      setState(() => error = 'اكتب رقم موبايل مصري صح (11 رقم يبدأ ب 01)');
      return;
    }
    if (pass.text.isEmpty) {
      setState(() => error = 'اكتب كلمة السر');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final d = await Api.loginWithPhone(p, pass.text);
      final r = d['result']?.toString();
      if (r == 'pending_approval') {
        // التوكن اتحفظ، والداشبورد هيعرض شاشة «مستني الموافقة»
        widget.onDone();
        return;
      }
      if (r != 'ok') {
        setState(() {
          busy = false;
          rawError = 'account_login → $r';
          error = switch (r) {
            'bad_credentials' => 'الرقم أو كلمة السر غلط.',
            'locked' => 'محاولات كتير. استنى ٥ دقايق.',
            'password_not_set' => 'كلمة السر مش متظبطة، كلّم صاحب التطبيق.',
            _ => 'مش قادرين ندخل دلوقتي. جرّب تاني.',
          };
        });
        return;
      }
      widget.onDone();
    } on ApiError catch (e) {
      setState(() {
        busy = false;
        error = e.message;
        rawError = e.message;
      });
    } catch (e) {
      setState(() {
        busy = false;
        error = 'مش قادرين ندخل دلوقتي. اتأكد من النت وجرّب تاني.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(child: Image.asset('assets/logo.png', width: 88, height: 88)),
                const SizedBox(height: 12),
                const Text('مشوار سيدي سالم',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: brandDark)),
                const SizedBox(height: 4),
                const Text('دخول المحلات وصاحب التطبيق',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 14, color: Color(0xFF5B6B63))),
                const SizedBox(height: 22),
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
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: busy ? null : _submit,
                  child: busy
                      ? const SizedBox(
                          height: 18,
                          width: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Text('دخول'),
                ),
                const SizedBox(height: 14),
                OutlinedButton(
                  onPressed: busy ? null : () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => SignupScreen(onDone: widget.onDone)),
                    );
                    if (mounted) widget.onDone();
                  },
                  child: const Text('حساب جديد (محل أو مندوب)'),
                ),
                const SizedBox(height: 10),
                const Text(
                  'الحسابات الجديدة بتتعمل هنا، وبتفضل مستنية موافقة صاحب التطبيق.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: Color(0xFF6B7280), height: 1.6),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
