import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'l10n/app_strings.dart';
import 'screens/home_screen.dart';
import 'screens/lock_screen.dart';
import 'services/security_service.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MyVaultApp());
}

class MyVaultApp extends StatefulWidget {
  const MyVaultApp({super.key});

  @override
  State<MyVaultApp> createState() => _MyVaultAppState();
}

class _MyVaultAppState extends State<MyVaultApp> {
  bool _isDarkMode = false;
  bool _isArabic = true;
  String? _pin;
  bool _biometricEnabled = false;
  bool _unlocked = false;
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    _initPrefs();
  }

  Future<void> _initPrefs() async {
    final dark = await SecurityService.isDarkMode();
    final arabic = await SecurityService.isArabic();
    final pin = await SecurityService.getPin();
    final bio = await SecurityService.isBiometricEnabled();

    if (mounted) {
      setState(() {
        _isDarkMode = dark;
        _isArabic = arabic;
        _pin = pin;
        _biometricEnabled = bio;
        _unlocked = (pin == null || pin.isEmpty);
        _initialized = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings(_isArabic);

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: strings.appName,
      locale: _isArabic ? const Locale('ar') : const Locale('en'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      themeMode: _isDarkMode ? ThemeMode.dark : ThemeMode.light,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF1565C0),
        brightness: Brightness.light,
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF42A5F5),
        brightness: Brightness.dark,
      ),
      home: !_initialized
          ? const Scaffold(body: Center(child: CircularProgressIndicator()))
          : (!_unlocked && _pin != null)
              ? LockScreen(
                  expectedPin: _pin!,
                  biometricEnabled: _biometricEnabled,
                  strings: strings,
                  onUnlocked: () => setState(() => _unlocked = true),
                )
              : HomeScreen(
                  strings: strings,
                  isDarkMode: _isDarkMode,
                  onThemeChanged: (v) async {
                    await SecurityService.setDarkMode(v);
                    setState(() => _isDarkMode = v);
                  },
                  onLanguageChanged: (v) async {
                    await SecurityService.setArabic(v);
                    setState(() => _isArabic = v);
                  },
                ),
    );
  }
}
