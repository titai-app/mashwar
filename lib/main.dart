import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'package:firebase_core/firebase_core.dart';

import 'auth.dart';
import 'backend.dart';
import 'firebase_options.dart';
import 'data.dart';
import 'screens/auth.dart';
import 'screens/courier.dart';
import 'screens/dashboard.dart';
import 'screens/home.dart';
import 'screens/orders.dart';
import 'state.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.android);
  } catch (_) {
    // لو فايربيز مش متاح، التطبيق يفضل شغال بالبديل (كود الإيميل/التجريبي)
  }
  runApp(const MashwarApp());
}

class MashwarApp extends StatefulWidget {
  const MashwarApp({super.key});

  @override
  State<MashwarApp> createState() => _MashwarAppState();
}

class _MashwarAppState extends State<MashwarApp> {
  @override
  void initState() {
    super.initState();
    Future<void>(() async {
      await Backend.init();
      await AppState.instance.load();
      await Backend.ensureAnonymous();
      final t = await Auth.sessionToken();
      if (t != null && t.isNotEmpty) {
        await Backend.ensureProfile();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'مشوار سيدي سالم',
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: pageBg,
        colorScheme: ColorScheme.fromSeed(seedColor: brand, primary: brand),
        fontFamily: null,
        appBarTheme: const AppBarTheme(
          backgroundColor: pageBg,
          elevation: 0,
          foregroundColor: ink,
          centerTitle: false,
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: brand,
            foregroundColor: Colors.white,
            minimumSize: const Size.fromHeight(52),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFFF8FAF9),
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: line),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: line),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: brand, width: 1.4),
          ),
        ),
      ),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: const RootGate(),
    );
  }
}

class RootGate extends StatefulWidget {
  const RootGate({super.key});

  @override
  State<RootGate> createState() => _RootGateState();
}

class _RootGateState extends State<RootGate> {
  bool _splashDone = false;

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => _splashDone = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: AppState.instance,
      builder: (context, _) {
        final s = AppState.instance;
        if (!_splashDone || !s.ready) return const SplashScreen();
        if (!s.signedIn) return const PhoneScreen();
        switch (s.role) {
          case 'merchant':
          case 'owner':
            return Dashboard(onLogout: () => s.signOut());
          case 'courier':
            return CourierHome(onLogout: () => s.signOut());
          default:
            return const MainShell();
        }
      },
    );
  }
}

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: brand,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Logo(size: 104, onBrand: true),
            SizedBox(height: 18),
            Text('مشوار',
                style: TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w800)),
            SizedBox(height: 6),
            Text('اطلب من أي محل • اشحن طرد',
                style: TextStyle(color: Color(0xE6FFFFFF), fontSize: 14, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}

class Logo extends StatelessWidget {
  final double size;
  final bool onBrand;
  const Logo({super.key, this.size = 38, this.onBrand = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(size * 0.26),
        border: Border.all(color: ink, width: size * 0.05),
        boxShadow: onBrand
            ? [BoxShadow(color: const Color(0x55123429), blurRadius: size * 0.3, offset: const Offset(0, 8))]
            : null,
      ),
      child: CustomPaint(painter: _LogoPainter()),
    );
  }
}

class _LogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final orange = brand;
    // dotted path from bottom-left dot to the pin
    final path = Path()
      ..moveTo(w * 0.27, w * 0.76)
      ..cubicTo(w * 0.42, w * 0.76, w * 0.53, w * 0.71, w * 0.58, w * 0.6)
      ..cubicTo(w * 0.61, w * 0.53, w * 0.6, w * 0.45, w * 0.64, w * 0.38);
    final dotPaint = Paint()
      ..color = orange
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.058
      ..strokeCap = StrokeCap.round;
    for (final metric in path.computeMetrics()) {
      double d = 0;
      while (d < metric.length) {
        final pos = metric.getTangentForOffset(d)?.position;
        if (pos != null) canvas.drawCircle(pos, w * 0.029, Paint()..color = orange);
        d += w * 0.115;
      }
    }
    // start dot
    canvas.drawCircle(Offset(w * 0.27, w * 0.76), w * 0.062, Paint()..color = ink);
    // pin
    final pinCenter = Offset(w * 0.69, w * 0.31);
    final pinPath = Path()
      ..moveTo(pinCenter.dx, pinCenter.dy + w * 0.26)
      ..cubicTo(pinCenter.dx - w * 0.14, pinCenter.dy + w * 0.08,
          pinCenter.dx - w * 0.115, pinCenter.dy - w * 0.115, pinCenter.dx, pinCenter.dy - w * 0.115)
      ..cubicTo(pinCenter.dx + w * 0.115, pinCenter.dy - w * 0.115,
          pinCenter.dx + w * 0.14, pinCenter.dy + w * 0.08, pinCenter.dx, pinCenter.dy + w * 0.26);
    canvas.drawPath(pinPath, Paint()..color = orange);
    canvas.drawCircle(pinCenter, w * 0.042, Paint()..color = Colors.white);
    dotPaint.strokeWidth = w * 0.01;
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Bottom navigation shell: الرئيسية / السلة / طلباتي
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: AppState.instance,
      builder: (context, _) {
        final count = AppState.instance.count;
        return Scaffold(
          body: IndexedStack(
            index: _index,
            children: const [HomeScreen(), CartScreen(), MyOrdersScreen()],
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _index,
            onDestinationSelected: (i) => setState(() => _index = i),
            backgroundColor: Colors.white,
            indicatorColor: brandSoft,
            destinations: [
              const NavigationDestination(
                  icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'الرئيسية'),
              NavigationDestination(
                icon: Badge(
                  isLabelVisible: count > 0,
                  label: Text('$count'),
                  backgroundColor: brand,
                  child: const Icon(Icons.shopping_cart_outlined),
                ),
                selectedIcon: const Icon(Icons.shopping_cart),
                label: 'السلة',
              ),
              const NavigationDestination(
                  icon: Icon(Icons.receipt_long_outlined), selectedIcon: Icon(Icons.receipt_long), label: 'طلباتي'),
            ],
          ),
        );
      },
    );
  }
}
