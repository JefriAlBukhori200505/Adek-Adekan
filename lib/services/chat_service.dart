import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../models/chat_message.dart';
import '../models/ride_order.dart';
import '../models/user_profile.dart';
import 'notification_service.dart';

/// Chat penumpang–driver per pesanan (subkoleksi `orders/{id}/messages`).
///
/// Langganan pesan dibuat otomatis saat [messagesFor] dipanggil pertama kali
/// untuk suatu pesanan, jadi layar tidak perlu mengelolanya.
class ChatService extends ChangeNotifier {
  ChatService._() : _firestoreOverride = null;

  @visibleForTesting
  ChatService.forTesting({FirebaseFirestore? firestore})
      : _firestoreOverride = firestore;

  static final ChatService instance = ChatService._();

  static const int maxLength = 500;

  final FirebaseFirestore? _firestoreOverride;

  FirebaseFirestore get _db => _firestoreOverride ?? FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> _messages(String orderId) =>
      _db.collection('orders').doc(orderId).collection('messages');

  final Map<String, List<ChatMessage>> _byOrder = {};
  final Map<String, StreamSubscription<QuerySnapshot<Map<String, dynamic>>>>
      _subscriptions = {};
  bool _active = false;

  /// Dipanggil saat sesi masuk dimulai.
  void start() {
    _active = true;
  }

  /// Dipanggil saat keluar: menutup semua langganan chat.
  void stop() {
    _active = false;

    for (final subscription in _subscriptions.values) {
      unawaited(subscription.cancel());
    }

    _subscriptions.clear();
    _byOrder.clear();
    notifyListeners();
  }

  List<ChatMessage> messagesFor(String orderId) {
    _watch(orderId);
    return List.unmodifiable(_byOrder[orderId] ?? const <ChatMessage>[]);
  }

  void _watch(String orderId) {
    if (!_active || _subscriptions.containsKey(orderId)) return;

    _subscriptions[orderId] =
        _messages(orderId).orderBy('sentAt').snapshots().listen(
      (snapshot) {
        final list = <ChatMessage>[];

        for (final doc in snapshot.docs) {
          try {
            list.add(ChatMessage.fromMap({...doc.data(), 'id': doc.id}));
          } catch (error) {
            debugPrint('Pesan tidak dapat dibaca: $error');
          }
        }

        _byOrder[orderId] = list;
        notifyListeners();
      },
      onError: (Object error) => debugPrint('Gagal membaca chat: $error'),
    );
  }

  /// Mengembalikan pesan galat, atau null bila berhasil.
  String? send({
    required RideOrder order,
    required UserProfile sender,
    required String text,
  }) {
    final trimmed = text.trim();

    if (!_active) return 'Chat belum siap.';
    if (trimmed.isEmpty) return 'Pesan tidak boleh kosong.';
    if (trimmed.length > maxLength) return 'Pesan terlalu panjang.';
    if (!order.status.isActive) {
      return 'Chat hanya tersedia selama perjalanan berlangsung.';
    }

    final isPassenger = sender.id == order.passengerId;
    final isDriver = sender.id == order.driverId;
    if (!isPassenger && !isDriver) return 'Kamu bukan bagian pesanan ini.';

    final doc = _messages(order.id).doc();
    final message = ChatMessage(
      id: doc.id,
      orderId: order.id,
      senderId: sender.id,
      senderName: sender.displayName,
      text: trimmed,
      sentAt: DateTime.now(),
    );

    // Tampil langsung; Firestore menyinkronkan dan mengirim ke pihak lain.
    _byOrder.putIfAbsent(order.id, () => <ChatMessage>[]).add(message);
    notifyListeners();

    unawaited(
      doc.set(message.toMap()).catchError((Object error) {
        debugPrint('Gagal mengirim pesan: $error');
      }),
    );

    final recipient = isPassenger ? order.driverId : order.passengerId;
    if (recipient != null) {
      NotificationService.instance.push(
        userId: recipient,
        title: 'Pesan dari ${sender.displayName}',
        body: trimmed,
        orderId: order.id,
      );
    }

    return null;
  }
}