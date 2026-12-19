import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'api.dart';
import 'config.dart';
import 'courier.dart';
import 'dashboard.dart';
import 'login.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (BackendConfig.enabled) {
    await Session.load();
    await Api.loadAppToken();
  }
  runApp(const MerchantApp());
}

class MerchantApp extends StatelessWidget {
  const MerchantApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'مشوار سيدي سالم — المحلات',
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) => Directionality(textDirection: TextDirection.rtl, child: child!),
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFFF7FAF8),
        colorScheme: ColorScheme.fromSeed(seedColor: brand, primary: brand),
      ),
      home: const Splash(),
    );
  }
}

class Splash extends StatefulWidget {
  const Splash({super.key});
  @override
  State<Splash> createState() => _SplashState();
}

class _SplashState extends State<Splash> {
  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 1300), () {
      if (mounted) setState(() => _done = true);
    });
  }

  bool _done = false;

  @override
  Widget build(BuildContext context) {
    if (_done) return const Root();
    return const Scaffold(
      backgroundColor: Color(0xFF1F2937),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image(image: AssetImage('assets/logo.png'), width: 128, height: 128),
            SizedBox(height: 18),
            Text('مشوار المحلات',
                style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
            SizedBox(height: 6),
            Text('سيدي سالم', style: TextStyle(color: Color(0xCCFFFFFF), fontSize: 13)),
          ],
        ),
      ),
    );
  }
}

class Root extends StatefulWidget {
  const Root({super.key});

  @override
  State<Root> createState() => _RootState();
}

class _RootState extends State<Root> {
  @override
  Widget build(BuildContext context) {
    if (!BackendConfig.enabled) {
      return const Scaffold(
        body: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'التطبيق مش متوصل بالسيرفر في النسخة دي.\nلازم يتعمل بناء جديد بمفاتيح السيرفر.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15, height: 1.6),
            ),
          ),
        ),
      );
    }
    if (Api.appToken != null && Api.appRole == 'courier') {
      return CourierHome(onLogout: () async {
        await Api.clearAppToken();
        if (mounted) setState(() {});
      });
    }
    if (!Session.logged) return LoginScreen(onDone: () => setState(() {}));
    return FutureBuilder<String>(
      future: Api.myRole(),
      builder: (context, snap) {
        if (!snap.hasData) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        return snap.data == 'courier'
            ? CourierHome(onLogout: () => setState(() {}))
            : Dashboard(onLogout: () => setState(() {}));
      },
    );
  }
}
