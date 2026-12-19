import 'package:flutter/material.dart';

import 'api.dart';

class LoginScreen extends StatefulWidget {
  final VoidCallback onDone;
  const LoginScreen({super.key, required this.onDone});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final email = TextEditingController();
  final pass = TextEditingController();
  final name = TextEditingController();
  final phone = TextEditingController();
  bool signup = false;
  bool busy = false;
  String? error;

  Future<void> _submit() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (signup) {
        await Api.signup(email.text.trim(), pass.text, name.text.trim(), phone.text.trim());
      } else {
        await Api.login(email.text.trim(), pass.text);
      }
      widget.onDone();
    } on ApiError catch (e) {
      setState(() => error = e.message);
    } catch (e) {
      setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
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
                Center(
                  child: Image.asset('assets/logo.png', width: 88, height: 88),
                ),
                const SizedBox(height: 12),
                const Text('مشوار سيدي سالم',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: brandDark)),
                const SizedBox(height: 4),
                Text(signup ? 'حساب محل جديد' : 'دخول المحلات وصاحب التطبيق',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 14, color: Color(0xFF5B6B63))),
                const SizedBox(height: 24),
                if (signup) ...[
                  TextField(
                    controller: name,
                    keyboardType: TextInputType.name,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(labelText: 'اسم المسؤول', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: phone,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(labelText: 'رقم الموبايل', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 12),
                ],
                TextField(
                  controller: email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'الإيميل', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: pass,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'الباسورد', border: OutlineInputBorder()),
                ),
                if (error != null) ...[
                  const SizedBox(height: 12),
                  Text(error!, style: const TextStyle(color: Colors.red, fontSize: 13)),
                ],
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: busy ? null : _submit,
                  style: FilledButton.styleFrom(
                      backgroundColor: brand, padding: const EdgeInsets.symmetric(vertical: 16)),
                  child: busy
                      ? const SizedBox(
                          height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : Text(signup ? 'إنشاء الحساب' : 'دخول', style: const TextStyle(fontSize: 16)),
                ),
                TextButton(
                  onPressed: busy ? null : () => setState(() => signup = !signup),
                  child: Text(signup ? 'عندي حساب بالفعل' : 'حساب محل جديد', style: const TextStyle(color: brandDark)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
