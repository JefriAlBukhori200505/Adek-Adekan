import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../models/app_notification.dart';

/// Notifikasi di dalam aplikasi (koleksi `notifications`).
///
/// Ini BUKAN push notification ke layar kunci; untuk itu dibutuhkan
/// Firebase Cloud Messaging (dan idealnya Cloud Functions). Bila belum ada
/// sesi masuk, [push] tidak melakukan apa pun.
class NotificationService extends ChangeNotifier {
  NotificationService._() : _firestoreOverride = null;

  @visibleForTesting
  NotificationService.forTesting({FirebaseFirestore? firestore})
      : _firestoreOverride = firestore;

  static final NotificationService instance = NotificationService._();

  final FirebaseFirestore? _firestoreOverride;

  FirebaseFirestore get _db => _firestoreOverride ?? FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _col =>
      _db.collection('notifications');

  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _subscription;
  String? _userId;
  List<AppNotification> _items = const [];

  /// Mulai mendengarkan notifikasi milik [userId].
  void start(String userId) {
    stop();
    _userId = userId;

    _subscription =
        _col.where('userId', isEqualTo: userId).snapshots().listen(
      (snapshot) {
        final items = <AppNotification>[];

        for (final doc in snapshot.docs) {
          try {
            items.add(AppNotification.fromMap({...doc.data(), 'id': doc.id}));
          } catch (error) {
            debugPrint('Notifikasi tidak dapat dibaca: $error');
          }
        }

        _items = items;
        notifyListeners();
      },
      onError: (Object error) =>
          debugPrint('Gagal membaca notifikasi: $error'),
    );
  }

  void stop() {
    unawaited(_subscription?.cancel());
    _subscription = null;
    _userId = null;
    _items = const [];
    notifyListeners();
  }

  List<AppNotification> forUser(String userId) {
    final result = _items.where((item) => item.userId == userId).toList();
    result.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return result;
  }

  int unreadCount(String userId) =>
      _items.where((item) => item.userId == userId && !item.isRead).length;

  /// Mengirim notifikasi ke [userId] (bisa pengguna lain).
  void push({
    required String userId,
    required String title,
    required String body,
    String? orderId,
  }) {
    if (_userId == null) return;

    final doc = _col.doc();
    final item = AppNotification(
      id: doc.id,
      userId: userId,
      title: title,
      body: body,
      createdAt: DateTime.now(),
      orderId: orderId,
    );

    unawaited(
      doc.set(item.toMap()).catchError((Object error) {
        debugPrint('Gagal mengirim notifikasi: $error');
      }),
    );
  }

  Future<void> markAllRead(String userId) async {
    final unread = _items
        .where((item) => item.userId == userId && !item.isRead)
        .toList();
    if (unread.isEmpty) return;

    _items = [
      for (final item in _items)
        (item.userId == userId && !item.isRead) ? item.markRead() : item,
    ];
    notifyListeners();

    final batch = _db.batch();
    for (final item in unread) {
      batch.update(_col.doc(item.id), {'isRead': true});
    }

    try {
      await batch.commit().timeout(const Duration(seconds: 6));
    } catch (error) {
      debugPrint('Gagal menandai notifikasi dibaca: $error');
    }
  }
}