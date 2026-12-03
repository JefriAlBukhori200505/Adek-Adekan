import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../models/enums.dart';
import '../models/user_profile.dart';
import 'chat_service.dart';
import 'notification_service.dart';
import 'profile_service.dart';
import 'ride_order_service.dart';

/// Autentikasi dengan Firebase Authentication (email dan kata sandi).
///
/// Peran (penumpang/driver) disimpan di profil Firestore. Satu email hanya
/// bisa punya satu akun, jadi tombol masuk harus sesuai peran akunnya.
class AuthService extends ChangeNotifier {
  AuthService._();

  static final AuthService instance = AuthService._();

  FirebaseAuth get _auth => FirebaseAuth.instance;

  StreamSubscription<User?>? _authSubscription;
  String? _currentUserId;

  /// True selama daftar/masuk sedang berjalan (perubahan status auth diabaikan
  /// agar tidak berebut dengan proses tersebut).
  bool _busy = false;

  /// True selama sesi sedang disiapkan (memuat profil dan pesanan).
  bool _loading = false;

  bool get isLoading => _loading;
  bool get isLoggedIn => _currentUserId != null;
  String? get currentUserId => _currentUserId;

  UserProfile? get currentProfile {
    final id = _currentUserId;
    return id == null ? null : ProfileService.instance.byId(id);
  }

  UserRole? get currentRole => currentProfile?.role;

  /// Dipanggil sekali saat aplikasi mulai: memulihkan sesi yang tersimpan.
  Future<void> initialize() async {
    final restored = await _auth.authStateChanges().first;

    if (restored != null) {
      final ok = await _startSession(restored.uid);
      if (!ok) await _auth.signOut();
    }

    _authSubscription ??= _auth.authStateChanges().listen(_onAuthChanged);
  }

  Future<void> _onAuthChanged(User? user) async {
    if (_busy) return;

    if (user == null) {
      if (_currentUserId != null) await _endSession();
      return;
    }

    if (user.uid == _currentUserId) return;

    final ok = await _startSession(user.uid);
    if (!ok) await _auth.signOut();
  }

  Future<bool> _startSession(String uid) async {
    _loading = true;
    notifyListeners();

    try {
      await ProfileService.instance.listen(uid);
      final profile = ProfileService.instance.current;

      if (profile == null) {
        await ProfileService.instance.stop();
        return false;
      }

      _currentUserId = uid;
      RideOrderService.instance.start(userId: uid, role: profile.role);
      NotificationService.instance.start(uid);
      ChatService.instance.start();
      return true;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> _endSession() async {
    _currentUserId = null;
    RideOrderService.instance.stop();
    NotificationService.instance.stop();
    ChatService.instance.stop();
    await ProfileService.instance.stop();
    notifyListeners();
  }

  /// Mengembalikan pesan galat, atau null bila berhasil.
  Future<String?> register({
    required String email,
    required String password,
    required String name,
    required UserRole role,
  }) async {
    _busy = true;

    try {
      final credential = await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );

      final user = credential.user;
      if (user == null) return 'Pendaftaran gagal. Coba lagi.';

      try {
        await ProfileService.instance.create(
          UserProfile(
            id: user.uid,
            role: role,
            email: email.trim().toLowerCase(),
            name: name.trim(),
          ),
        );
      } catch (error) {
        debugPrint('Gagal membuat profil: $error');
        // Batalkan akun agar email tidak terkunci tanpa profil.
        try {
          await user.delete();
        } catch (_) {}
        return 'Gagal menyimpan profil. Periksa koneksi internet lalu coba lagi.';
      }

      final ok = await _startSession(user.uid);
      if (!ok) {
        await _auth.signOut();
        return 'Gagal menyiapkan akun. Coba masuk kembali.';
      }

      return null;
    } on FirebaseAuthException catch (error) {
      return _messageFor(error);
    } catch (error) {
      debugPrint('Daftar gagal: $error');
      return 'Terjadi kesalahan. Coba lagi.';
    } finally {
      _busy = false;
    }
  }

  Future<String?> login({
    required String email,
    required String password,
    required UserRole role,
  }) async {
    _busy = true;

    try {
      final credential = await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );

      final uid = credential.user?.uid;
      if (uid == null) return 'Masuk gagal. Coba lagi.';

      await ProfileService.instance.listen(uid);
      final profile = ProfileService.instance.current;

      if (profile == null) {
        await _auth.signOut();
        await ProfileService.instance.stop();
        return 'Data profil tidak ditemukan untuk akun ini.';
      }

      if (profile.role != role) {
        await _auth.signOut();
        await ProfileService.instance.stop();
        return 'Akun ini terdaftar sebagai ${profile.role.label}. '
            'Masuk lewat tombol ${profile.role.label}.';
      }

      final ok = await _startSession(uid);
      if (!ok) {
        await _auth.signOut();
        return 'Gagal menyiapkan akun. Coba lagi.';
      }

      return null;
    } on FirebaseAuthException catch (error) {
      return _messageFor(error);
    } catch (error) {
      debugPrint('Masuk gagal: $error');
      return 'Terjadi kesalahan. Coba lagi.';
    } finally {
      _busy = false;
    }
  }

  Future<void> logout() async {
    final profile = currentProfile;

    // Driver otomatis offline saat keluar.
    if (profile != null && profile.isOnline) {
      try {
        await ProfileService.instance.setOnline(profile.id, false);
      } catch (_) {}
    }

    await _auth.signOut();
    await _endSession();
  }

  String _messageFor(FirebaseAuthException error) {
    switch (error.code) {
      case 'invalid-credential':
      case 'invalid-login-credentials':
      case 'wrong-password':
      case 'user-not-found':
        return 'Email atau kata sandi salah.';
      case 'email-already-in-use':
        return 'Email ini sudah terdaftar. Silakan masuk.';
      case 'weak-password':
        return 'Kata sandi terlalu lemah (minimal 6 karakter).';
      case 'invalid-email':
        return 'Format email tidak valid.';
      case 'user-disabled':
        return 'Akun ini dinonaktifkan.';
      case 'too-many-requests':
        return 'Terlalu banyak percobaan. Coba lagi beberapa menit lagi.';
      case 'network-request-failed':
        return 'Tidak ada koneksi internet.';
      case 'operation-not-allowed':
        return 'Metode email/kata sandi belum diaktifkan di Firebase Console.';
      default:
        return 'Terjadi kesalahan (${error.code}).';
    }
  }
}