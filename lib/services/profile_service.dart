import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../models/user_profile.dart';

/// Profil pengguna di Cloud Firestore (koleksi `users`, id = uid Firebase Auth).
///
/// Hanya profil pengguna yang sedang masuk yang dimuat dan didengarkan.
class ProfileService extends ChangeNotifier {
  ProfileService._() : _firestoreOverride = null;

  @visibleForTesting
  ProfileService.forTesting({FirebaseFirestore? firestore})
      : _firestoreOverride = firestore;

  static final ProfileService instance = ProfileService._();

  static const Duration _writeTimeout = Duration(seconds: 6);

  final FirebaseFirestore? _firestoreOverride;

  FirebaseFirestore get _db => _firestoreOverride ?? FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _users =>
      _db.collection('users');

  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _subscription;
  String? _listeningUid;
  UserProfile? _current;

  /// Profil pengguna yang sedang masuk (null bila belum dimuat).
  UserProfile? get current => _current;

  UserProfile? byId(String id) => _current?.id == id ? _current : null;

  /// Mulai mendengarkan profil [uid]; selesai setelah data pertama diterima.
  Future<void> listen(String uid) async {
    if (_listeningUid == uid && _subscription != null) return;

    await stop();
    _listeningUid = uid;

    final firstSnapshot = Completer<void>();

    _subscription = _users.doc(uid).snapshots().listen(
      (snapshot) {
        final data = snapshot.data();

        if (data == null) {
          _current = null;
        } else {
          try {
            _current = UserProfile.fromMap({...data, 'id': snapshot.id});
          } catch (error) {
            debugPrint('Profil tidak dapat dibaca: $error');
            _current = null;
          }
        }

        notifyListeners();
        if (!firstSnapshot.isCompleted) firstSnapshot.complete();
      },
      onError: (Object error) {
        debugPrint('Gagal membaca profil: $error');
        if (!firstSnapshot.isCompleted) firstSnapshot.complete();
      },
    );

    await firstSnapshot.future;
  }

  Future<void> stop() async {
    await _subscription?.cancel();
    _subscription = null;
    _listeningUid = null;
    _current = null;
    notifyListeners();
  }

  /// Membuat dokumen profil baru (saat daftar). Melempar galat bila gagal.
  Future<void> create(UserProfile profile) async {
    await _users
        .doc(profile.id)
        .set(profile.toMap())
        .timeout(const Duration(seconds: 15));
  }

  /// Menyimpan perubahan profil. Tampil langsung; bila offline, Firestore
  /// menyimpan antrean dan menyinkronkannya saat koneksi kembali.
  Future<void> save(UserProfile profile) async {
    if (_current?.id == profile.id) {
      _current = profile;
      notifyListeners();
    }

    try {
      await _users.doc(profile.id).set(profile.toMap()).timeout(_writeTimeout);
    } on TimeoutException {
      debugPrint('Penyimpanan profil menunggu koneksi.');
    } catch (error) {
      debugPrint('Gagal menyimpan profil: $error');
    }
  }

  Future<void> setOnline(String id, bool online) async {
    final profile = byId(id);
    if (profile == null) return;
    await save(profile.copyWith(isOnline: online));
  }
}