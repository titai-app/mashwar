import 'package:flutter/material.dart';

import '../data.dart';
import 'courier.dart';
import 'dashboard.dart';
import 'main_shell.dart';

/// حساب المالك بيدخل كل حاجة: العميل + المحل + الدليفري + لوحة المالك.
/// الشريط اللي فوق بيبدّل بين الأوضاع، وكل وضع شغال بشاشته الأصلية زي ما هي.
class OwnerShell extends StatefulWidget {
  const OwnerShell({super.key, required this.onLogout});

  final VoidCallback onLogout;

  @override
  State<OwnerShell> createState() => _OwnerShellState();
}

class _OwnerShellState extends State<OwnerShell> {
  int _mode = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(bottom: BorderSide(color: line)),
              ),
              child: Row(
                children: [
                  _chip(0, 'العميل', Icons.person_outline),
                  const SizedBox(width: 8),
                  _chip(1, 'لوحة التحكم', Icons.storefront_outlined),
                  const SizedBox(width: 8),
                  _chip(2, 'الدليفري', Icons.delivery_dining),
                ],
              ),
            ),
            Expanded(
              child: IndexedStack(
                index: _mode,
                children: [
                  const MainShell(),
                  Dashboard(onLogout: widget.onLogout),
                  CourierHome(onLogout: widget.onLogout),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _chip(int value, String label, IconData icon) {
    final on = _mode == value;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _mode = value),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: on ? brand : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: on ? brand : line, width: 1.4),
          ),
          child: Column(
            children: [
              Icon(icon, size: 20, color: on ? Colors.white : brandDark),
              const SizedBox(height: 3),
              Text(label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: on ? Colors.white : brandDark)),
            ],
          ),
        ),
      ),
    );
  }
}
