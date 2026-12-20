import 'package:flutter/material.dart';

import '../auth.dart';
import '../data.dart';

/// شاشة «نسيت كلمة السر» — خطوتين:
/// 1) البريد → «ابعت الكود» (send-email-code)
/// 2) الكود + كلمة السر الجديدة + تأكيد → account_reset_password
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _email = TextEditingController();
  final _code = TextEditingController();
  final _pass = TextEditingController();
  final _confirm = TextEditingController();

  String _stage = 'email'; // email | code | done
  bool _busy = false;
  bool _showPass = false;
  String? _error;
  String? _rawError;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _pass.dispose();
    _confirm.dispose();
    super.dispose();
  }

  bool _isEmail(String v) => RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v);

  Future<void> _sendCode() async {
    final email = _email.text.trim().toLowerCase();
    if (!_isEmail(email)) {
      setState(() => _error = 'اكتب بريد إلكتروني صح');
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
    if (r == 'ok' || r == 'sent') {
      setState(() {
        _stage = 'code';
        _error = null;
      });
      return;
    }
    setState(() {
      _rawError = 'send-email-code → ${r.isEmpty ? (res?['status'] ?? res?['body'] ?? 'error') : r}';
      _error = switch (r) {
        'bad_email' => 'اكتب بريد إلكتروني صح.',
        'rate_limited' => 'طلبت كود كتير. استنى شوية وجرّب تاني.',
        'not_configured' => 'الإرسال مش متظبط على السيرفر. كلّم صاحب التطبيق.',
        'send_failed' => 'الكود اتكوّن بس الإيميل مخرجش. جرّب تاني.',
        'offline' => 'مفيش نت دلوقتي.',
        _ => 'مش قادرين نبعت الكود دلوقتي. جرّب تاني.',
      };
    });
  }

  Future<void> _reset() async {
    final email = _email.text.trim().toLowerCase();
    final code = _code.text.trim();
    if (code.length < 4) {
      setState(() => _error = 'اكتب الكود اللي وصلك على البريد');
      return;
    }
    if (_pass.text.length < 6) {
      setState(() => _error = 'كلمة السر الجديدة ٦ حروف أو أرقام على الأقل');
      return;
    }
    if (_pass.text != _confirm.text) {
      setState(() => _error = 'كلمتين السر مش زي بعض');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _rawError = null;
    });
    final res = await Auth.accountResetPassword(
      email: email,
      code: code,
      newPassword: _pass.text,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    final r = res?['result']?.toString() ?? '';
    if (r == 'ok') {
      setState(() => _stage = 'done');
      return;
    }
    setState(() {
      final left = res?['attempts_left'];
      _rawError = 'account_reset_password → ${r.isEmpty ? (res?['status'] ?? res?['body'] ?? 'error') : r}';
      _error = switch (r) {
        'bad_email' => 'اكتب بريد إلكتروني صح.',
        'bad_password' => 'كلمة السر ضعيفة. ٦ حروف أو أرقام على الأقل.',
        'too_many' => 'محاولات كتير. استنى شوية وابعت كود جديد.',
        'bad_code' => left == null
            ? 'الكود غلط.'
            : 'الكود غلط. فاضل $left محاولات.',
        'code_used' => 'الكود ده اتستخدم خلاص. اطلب كود جديد.',
        'code_expired' => 'الكود انتهت صلاحيته. اطلب كود جديد.',
        'not_found' => 'مفيش حساب بالبريد ده.',
        'offline' => 'مفيش نت دلوقتي.',
        _ => 'مش قادرين نغيّر كلمة السر دلوقتي. جرّب تاني.',
      };
    });
  }

  Widget _label(String t) =>
      Text(t, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: ink));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('نسيت كلمة السر')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 20, 18, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_stage == 'done') ...[
                const Icon(Icons.check_circle_outline, size: 56, color: brand),
                const SizedBox(height: 12),
                const Text('كلمة السر اتغيّرت',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: ink)),
                const SizedBox(height: 6),
                const Text('ادخل بالبريد وكلمة السر الجديدة.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: muted)),
                const SizedBox(height: 18),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('رجوع للدخول'),
                ),
              ] else if (_stage == 'email') ...[
                const Text('هنبعت كود على بريدك، وبعدها تكتب الكود وكلمة السر الجديدة.',
                    style: TextStyle(fontSize: 13, color: muted, fontWeight: FontWeight.w600)),
                const SizedBox(height: 16),
                _label('البريد الإلكتروني'),
                const SizedBox(height: 6),
                TextField(
                  key: const ValueKey('fp_email'),
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  textDirection: TextDirection.ltr,
                  decoration: const InputDecoration(hintText: 'name@mail.com'),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 10),
                  Text(_error!,
                      style: const TextStyle(
                          fontSize: 12, color: Color(0xFFD13A3F), fontWeight: FontWeight.w700)),
                ],
                if (_rawError != null) ...[
                  const SizedBox(height: 4),
                  Text(_rawError!,
                      style: const TextStyle(fontSize: 9.5, color: Color(0xFF9CA3AF)),
                      textDirection: TextDirection.ltr),
                ],
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _busy ? null : _sendCode,
                  child: _busy
                      ? const SizedBox(
                          height: 18, width: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Text('ابعت الكود'),
                ),
              ] else ...[
                Text('بعتنا كود على ${_email.text.trim()}',
                    style: const TextStyle(fontSize: 13, color: muted, fontWeight: FontWeight.w600)),
                const SizedBox(height: 16),
                _label('الكود'),
                const SizedBox(height: 6),
                TextField(
                  key: const ValueKey('fp_code'),
                  controller: _code,
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.center,
                  decoration: const InputDecoration(hintText: 'الكود اللي وصلك'),
                ),
                const SizedBox(height: 12),
                _label('كلمة السر الجديدة'),
                const SizedBox(height: 6),
                TextField(
                  key: const ValueKey('fp_pass'),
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
                const SizedBox(height: 12),
                _label('تأكيد كلمة السر'),
                const SizedBox(height: 6),
                TextField(
                  key: const ValueKey('fp_confirm'),
                  controller: _confirm,
                  obscureText: !_showPass,
                  textDirection: TextDirection.ltr,
                  decoration: const InputDecoration(hintText: 'اكتبها تاني'),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 10),
                  Text(_error!,
                      style: const TextStyle(
                          fontSize: 12, color: Color(0xFFD13A3F), fontWeight: FontWeight.w700)),
                ],
                if (_rawError != null) ...[
                  const SizedBox(height: 4),
                  Text(_rawError!,
                      style: const TextStyle(fontSize: 9.5, color: Color(0xFF9CA3AF)),
                      textDirection: TextDirection.ltr),
                ],
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _busy ? null : _reset,
                  child: _busy
                      ? const SizedBox(
                          height: 18, width: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Text('تغيير كلمة السر'),
                ),
                TextButton(
                  onPressed: _busy ? null : _sendCode,
                  child: const Text('ابعت الكود تاني'),
                ),
                TextButton(
                  onPressed: _busy
                      ? null
                      : () => setState(() {
                            _stage = 'email';
                            _error = null;
                            _rawError = null;
                          }),
                  child: const Text('غيّر البريد'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
