import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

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
  String role = 'merchant';
  final address = TextEditingController();
  XFile? photo;
  bool uploading = false;
  bool busy = false;
  String? error;

/// اسم ثلاثي: ٣ مقاطع على الأقل، حروف عربية أو إنجليزية بس.
bool isFullName(String raw) {
  final t = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
  if (t.isEmpty) return false;
  final parts = t.split(' ');
  if (parts.length < 3) return false;
  if (!RegExp(r'^[\u0621-\u064Aa-zA-Z ]+$').hasMatch(t)) return false;
  return parts.every((p) => p.length >= 2);
}

  Future<void> _pickPhoto() async {
    try {
      final x = await ImagePicker().pickImage(
          source: ImageSource.gallery, imageQuality: 70, maxWidth: 900);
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
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (signup) {
        if (!isFullName(name.text)) {
          setState(() {
            busy = false;
            error = 'اكتب اسم ثلاثي (٣ مقاطع على الأقل، حروف بس، من غير أرقام).';
          });
          return;
        }
        if (role == 'courier' && address.text.trim().isEmpty) {
          setState(() {
            busy = false;
            error = 'اكتب عنوانك (المنطقة).';
          });
          return;
        }
        if (role == 'courier' && photo == null) {
          setState(() {
            busy = false;
            error = 'لازم ترفع صورتك الشخصية قبل التسجيل.';
          });
          return;
        }
        if (role == 'courier') {
          setState(() {
            busy = false;
            error = 'تسجيل الدليفري محتاج تأكيد الرقم، وده هيتفتح قريب. كلّمنا على واتساب ونعملك الحساب.';
          });
          return;
        }
        if (false) {
          await Api.signupCourier(
              email.text.trim(), pass.text, name.text.trim(), phone.text.trim(), address.text.trim());
        } else {
          await Api.signup(email.text.trim(), pass.text, name.text.trim(), phone.text.trim());
        }
        var photoUrl = '';
        if (role == 'courier' && photo != null) {
          setState(() => uploading = true);
          final bytes = await photo!.readAsBytes();
          final ext = photo!.name.contains('.') ? photo!.name.split('.').last.toLowerCase() : 'jpg';
          photoUrl = await Api.uploadPhoto(bytes, ext);
          await Api.setMyPhoto(photoUrl);
          if (mounted) setState(() => uploading = false);
        }
        // نفس الحساب بيشتغل كمان بالرقم + كلمة السر
        await Api.registerPhoneAccount(
            name.text.trim(), phone.text.trim(), pass.text, role == 'courier' ? 'courier' : 'merchant', photoUrl);
      } else if (role == 'courier') {
        final d = await Api.loginWithPhone(phone.text.trim(), pass.text);
        if (d['result'] != 'ok') {
          setState(() {
            busy = false;
            error = switch (d['result']) {
              'bad_credentials' => 'الرقم أو كلمة السر غلط.',
              'locked' => 'محاولات كتير. استنى ٥ دقايق.',
              _ => 'مش قادرين ندخل دلوقتي. جرّب تاني.',
            };
          });
          return;
        }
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
                  Row(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          onTap: () => setState(() => role = 'merchant'),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 11),
                            decoration: BoxDecoration(
                              color: role == 'merchant' ? brand : Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: const Color(0xFFDCE7E1)),
                            ),
                            child: Text('محل',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    color: role == 'merchant' ? Colors.white : brandDark)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: GestureDetector(
                          onTap: () => setState(() => role = 'courier'),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 11),
                            decoration: BoxDecoration(
                              color: role == 'courier' ? brand : Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: const Color(0xFFDCE7E1)),
                            ),
                            child: Text('دليفري',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    color: role == 'courier' ? Colors.white : brandDark)),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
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
                  if (role == 'courier') ...[
                    const SizedBox(height: 12),
                    TextField(
                      controller: address,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                          labelText: 'عنوانك (المنطقة)', border: OutlineInputBorder()),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: uploading ? null : _pickPhoto,
                      icon: const Icon(Icons.add_a_photo_outlined, size: 18),
                      label: Text(photo == null ? 'ارفع صورتك الشخصية (مطلوبة)' : 'غيّر الصورة'),
                    ),
                    if (photo != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text('الصورة: ${photo!.name}',
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 12, color: Color(0xFF5B6B63))),
                      ),
                  ],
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
