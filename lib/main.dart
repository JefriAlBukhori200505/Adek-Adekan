import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'models/enums.dart';
import 'screens/driver/driver_shell.dart';
import 'screens/landing_screen.dart';
import 'screens/passenger/passenger_shell.dart';
import 'services/auth_service.dart';
import 'services/trip_simulator.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Di Android, konfigurasi dibaca dari android/app/google-services.json
  // (sesuai langkah modul), jadi tidak perlu firebase_options.dart.
  await Firebase.initializeApp();

  await _activateAppCheck();

  // Simulator didaftarkan sebelum layar mana pun mendengarkan pesanan.
  TripSimulator.instance.attach();

  // Memulihkan sesi login (bila ada) sebelum layar pertama tampil.
  await AuthService.instance.initialize();

  runApp(const MojekApp());
}

/// App Check dibutuhkan oleh Firebase AI Logic (chatbot).
///
/// - Mode debug: memakai penyedia debug. Token debug dicetak di log saat
///   pertama kali jalan, lalu harus didaftarkan di Firebase Console.
/// - Mode rilis: memakai Play Integrity (butuh aplikasi dari Google Play).
Future<void> _activateAppCheck() async {
  try {
    await FirebaseAppCheck.instance.activate(
      providerAndroid: kDebugMode
          ? const AndroidDebugProvider()
          : const AndroidPlayIntegrityProvider(),
    );
  } catch (error) {
    debugPrint('App Check gagal diaktifkan: $error');
  }
}

class MojekApp extends StatelessWidget {
  const MojekApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'MOJEK',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      themeMode: ThemeMode.dark,
      home: const AuthGate(),
    );
  }
}

/// Menampilkan beranda sesuai peran bila sudah masuk, atau halaman awal.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AuthService.instance,
      builder: (context, _) {
        final auth = AuthService.instance;

        if (auth.isLoading) return const _LoadingScreen();

        final profile = auth.currentProfile;
        if (profile == null) return const LandingScreen();

        return profile.role == UserRole.driver
            ? DriverShell(key: ValueKey(profile.id))
            : PassengerShell(key: ValueKey(profile.id));
      },
    );
  }
}

class _LoadingScreen extends StatelessWidget {
  const _LoadingScreen();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(child: CircularProgressIndicator()),
    );
  }
}