import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../core/fare_calculator.dart';
import '../core/geo.dart';
import '../models/enums.dart';
import '../models/place.dart';
import '../models/ride_order.dart';
import '../models/user_profile.dart';
import 'notification_service.dart';

/// Sumber kebenaran pesanan, disimpan di Cloud Firestore (koleksi `orders`).
///
/// - Penumpang mendengarkan pesanannya sendiri.
/// - Driver mendengarkan pesanan `waiting` dan pesanan yang ia pegang.
///
/// Perubahan diterapkan langsung ke cache lokal (layar tidak menunggu
/// jaringan) lalu ditulis ke Firestore. Aturan keamanan di server menjaga
/// agar perpindahan status tetap sah, mis. dua driver tidak bisa menerima
/// pesanan yang sama. Bila server menolak, cache kembali ke keadaan server.
///
/// Setiap operasi mengembalikan `String?`: pesan galat bila ditolak oleh
/// pemeriksaan lokal, atau null bila berhasil.
class RideOrderService extends ChangeNotifier {
  RideOrderService._() : _firestoreOverride = null;

  @visibleForTesting
  RideOrderService.forTesting({FirebaseFirestore? firestore})
      : _firestoreOverride = firestore;

  static final RideOrderService instance = RideOrderService._();

  static const int minimumTripMeters = 50;
  static const Duration _flushTimeout = Duration(seconds: 3);

  final FirebaseFirestore? _firestoreOverride;

  FirebaseFirestore get _db => _firestoreOverride ?? FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _col => _db.collection('orders');

  final List<StreamSubscription<QuerySnapshot<Map<String, dynamic>>>>
      _subscriptions = [];
  final List<Future<void>> _inFlight = [];

  Map<String, RideOrder> _waiting = {};
  Map<String, RideOrder> _mine = {};
  List<RideOrder> _orders = const []; // terlama -> terbaru
  UserRole? _role;

  // ------------------------------------------------------------- Sesi

  /// Mulai mendengarkan pesanan sesuai peran pengguna yang masuk.
  void start({required String userId, required UserRole role}) {
    stop();
    _role = role;

    if (role == UserRole.driver) {
      _listen(
        _col.where('status', isEqualTo: RideStatus.waiting.name),
        (orders) => _waiting = orders,
      );
      _listen(
        _col.where('driverId', isEqualTo: userId),
        (orders) => _mine = orders,
      );
    } else {
      _listen(
        _col.where('passengerId', isEqualTo: userId),
        (orders) => _mine = orders,
      );
    }
  }

  void stop() {
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }

    _subscriptions.clear();
    _waiting = {};
    _mine = {};
    _orders = const [];
    _role = null;
    notifyListeners();
  }

  void _listen(
    Query<Map<String, dynamic>> query,
    void Function(Map<String, RideOrder> orders) assign,
  ) {
    _subscriptions.add(
      query.snapshots().listen(
        (snapshot) {
          final orders = <String, RideOrder>{};

          for (final doc in snapshot.docs) {
            try {
              orders[doc.id] = RideOrder.fromMap({...doc.data(), 'id': doc.id});
            } catch (error) {
              debugPrint('Pesanan tidak dapat dibaca (${doc.id}): $error');
            }
          }

          assign(orders);
          _rebuild();
        },
        onError: (Object error) => debugPrint('Gagal membaca pesanan: $error'),
      ),
    );
  }

  void _rebuild() {
    final merged = <String, RideOrder>{..._waiting, ..._mine};
    _orders = merged.values.toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    notifyListeners();
  }

  // ---------------------------------------------------------------- Query

  List<RideOrder> get orders => List.unmodifiable(_orders);

  RideOrder? findById(String id) {
    for (final order in _orders) {
      if (order.id == id) return order;
    }
    return null;
  }

  /// Semua pesanan penumpang, terbaru lebih dulu.
  List<RideOrder> ordersForPassenger(String passengerId) => _orders
      .where((o) => o.passengerId == passengerId)
      .toList()
      .reversed
      .toList();

  /// Pesanan penumpang yang belum selesai/dibatalkan.
  RideOrder? activeOrderForPassenger(String passengerId) {
    for (final order in _orders.reversed) {
      if (order.passengerId == passengerId && order.status.isOpen) return order;
    }
    return null;
  }

  /// Perjalanan yang sedang dijalankan driver.
  RideOrder? activeOrderForDriver(String driverId) {
    for (final order in _orders.reversed) {
      if (order.driverId == driverId && order.status.isActive) return order;
    }
    return null;
  }

  /// Pesanan yang bisa diambil driver. Prioritas tampil lebih dulu,
  /// lalu yang paling lama menunggu.
  List<RideOrder> incomingFor(String driverId) {
    final result = _orders
        .where((o) =>
            o.status == RideStatus.waiting && !o.declinedBy.contains(driverId))
        .toList();

    result.sort((a, b) {
      final priority = (b.service == ServiceType.priority ? 1 : 0) -
          (a.service == ServiceType.priority ? 1 : 0);
      if (priority != 0) return priority;
      return a.createdAt.compareTo(b.createdAt);
    });

    return result;
  }

  /// Perjalanan selesai milik driver, terbaru lebih dulu.
  List<RideOrder> completedFor(String driverId) => _orders
      .where((o) => o.driverId == driverId && o.status == RideStatus.completed)
      .toList()
      .reversed
      .toList();

  ({double average, int count}) ratingOfDriver(String driverId) {
    final ratings = _orders
        .where((o) => o.driverId == driverId && o.rating != null)
        .map((o) => o.rating!)
        .toList();

    if (ratings.isEmpty) return (average: 0, count: 0);

    final sum = ratings.fold<int>(0, (a, b) => a + b);
    return (average: sum / ratings.length, count: ratings.length);
  }

  // ------------------------------------------------------------- Penulisan

  /// Menerapkan perubahan ke cache lokal dan memberi tahu layar.
  void _apply(RideOrder updated) {
    _waiting.remove(updated.id);
    _mine.remove(updated.id);

    if (_role == UserRole.driver && updated.status == RideStatus.waiting) {
      _waiting[updated.id] = updated;
    } else {
      _mine[updated.id] = updated;
    }

    _rebuild();
  }

  /// Menulis ke Firestore tanpa menunggu (offline-first). Urutan penulisan
  /// terjaga karena setiap operasi langsung diserahkan ke SDK.
  void _write(Future<void> Function() operation) {
    final future = operation().catchError((Object error) {
      debugPrint('Gagal menyimpan ke Firestore: $error');
    });

    _inFlight.add(future);
    unawaited(future.whenComplete(() => _inFlight.remove(future)));
  }

  /// Menunggu penulisan yang sedang berjalan (maksimal beberapa detik, agar
  /// tidak menggantung saat offline).
  Future<void> flushWrites() async {
    if (_inFlight.isEmpty) return;

    await Future.wait(List<Future<void>>.of(_inFlight)).timeout(
      _flushTimeout,
      onTimeout: () => <void>[],
    );
  }

  void _notify(String? userId, String title, String body, String orderId) {
    if (userId == null) return;
    NotificationService.instance.push(
      userId: userId,
      title: title,
      body: body,
      orderId: orderId,
    );
  }

  // ------------------------------------------------------------- Operasi

  ({RideOrder? order, String? error}) createOrder({
    required UserProfile passenger,
    required Place pickup,
    required Place destination,
    required ServiceType service,
    required PaymentMethod payment,
  }) {
    if (passenger.role != UserRole.passenger) {
      return (order: null, error: 'Hanya penumpang yang dapat memesan.');
    }
    if (activeOrderForPassenger(passenger.id) != null) {
      return (
        order: null,
        error: 'Kamu masih punya pesanan aktif. Selesaikan dulu.',
      );
    }

    final straight = distanceMeters(pickup.position, destination.position);
    if (straight < minimumTripMeters) {
      return (
        order: null,
        error: 'Jarak jemput dan tujuan terlalu dekat.',
      );
    }

    final quote = FareCalculator.quote(
      straightLineMeters: straight,
      service: service,
      studentDiscount: passenger.isStudent,
    );

    final id = _col.doc().id;
    final order = RideOrder(
      id: id,
      passengerId: passenger.id,
      passengerName: passenger.displayName,
      pickup: pickup,
      destination: destination,
      service: service,
      payment: payment,
      distanceMeters: quote.distanceMeters,
      grossFare: quote.grossFare,
      discount: quote.discount,
      createdAt: DateTime.now(),
    );

    _apply(order);
    _write(() => _col.doc(id).set(order.toMap()));

    return (order: order, error: null);
  }

  String? acceptOrder(String orderId, UserProfile driver) {
    final order = findById(orderId);

    if (order == null) return 'Pesanan tidak ditemukan.';
    if (driver.role != UserRole.driver) return 'Hanya driver yang dapat menerima.';
    if (order.status != RideStatus.waiting) {
      return 'Pesanan sudah diterima driver lain atau dibatalkan.';
    }
    if (order.declinedBy.contains(driver.id)) {
      return 'Kamu sudah menolak pesanan ini.';
    }
    if (!driver.isOnline) return 'Aktifkan status online dulu.';
    if (!driver.isReadyToDrive) {
      return 'Lengkapi profil dan data kendaraanmu dulu.';
    }
    if (activeOrderForDriver(driver.id) != null) {
      return 'Selesaikan perjalanan aktifmu dulu.';
    }

    final now = DateTime.now();

    _apply(order.copyWith(
      status: RideStatus.accepted,
      driverId: driver.id,
      driverName: driver.displayName,
      driverVehicle: driver.vehicleModel,
      driverPlate: driver.vehiclePlate,
      acceptedAt: now,
    ));

    _write(() => _col.doc(orderId).update({
          'status': RideStatus.accepted.name,
          'driverId': driver.id,
          'driverName': driver.displayName,
          'driverVehicle': driver.vehicleModel,
          'driverPlate': driver.vehiclePlate,
          'acceptedAt': now.toIso8601String(),
        }));

    _notify(
      order.passengerId,
      'Driver menerima pesananmu',
      '${driver.displayName} (${driver.vehiclePlate}) akan menjemputmu.',
      order.id,
    );

    return null;
  }

  /// Driver menolak pesanan yang masih menunggu.
  String? declineOrder(String orderId, String driverId) {
    final order = findById(orderId);

    if (order == null) return 'Pesanan tidak ditemukan.';
    if (order.status != RideStatus.waiting) {
      return 'Pesanan ini sudah tidak tersedia.';
    }
    if (order.declinedBy.contains(driverId)) return null;

    _apply(order.copyWith(declinedBy: [...order.declinedBy, driverId]));

    _write(() => _col.doc(orderId).update({
          'declinedBy': FieldValue.arrayUnion([driverId]),
        }));

    return null;
  }

  /// Driver memajukan status satu tahap.
  String? advance(String orderId, String driverId) {
    final order = findById(orderId);

    if (order == null) return 'Pesanan tidak ditemukan.';
    if (order.driverId != driverId) return 'Ini bukan pesananmu.';

    final next = order.status.next;
    if (next == null || !order.status.isActive) {
      return 'Status pesanan tidak dapat dilanjutkan.';
    }

    final completedAt = next == RideStatus.completed ? DateTime.now() : null;

    _apply(order.copyWith(
      status: next,
      completedAt: completedAt,
      legProgress: 0,
    ));

    _write(() => _col.doc(orderId).update({
          'status': next.name,
          'legProgress': 0.0,
          if (completedAt != null) 'completedAt': completedAt.toIso8601String(),
        }));

    switch (next) {
      case RideStatus.driverOnTheWay:
        _notify(order.passengerId, 'Driver menuju lokasimu',
            'Bersiaplah di ${order.pickup.name}.', order.id);
      case RideStatus.passengerPickedUp:
        _notify(order.passengerId, 'Perjalanan dimulai',
            'Menuju ${order.destination.name}.', order.id);
      case RideStatus.completed:
        _notify(order.passengerId, 'Perjalanan selesai',
            'Jangan lupa beri rating untuk driver.', order.id);
      case RideStatus.waiting:
      case RideStatus.accepted:
      case RideStatus.cancelled:
        break;
    }

    return null;
  }

  /// Driver melaporkan progres tahap perjalanan (0..1) agar penumpang bisa
  /// melihat titik driver bergerak. Dipanggil oleh [TripSimulator].
  void updateLegProgress(String orderId, String driverId, double progress) {
    final order = findById(orderId);
    if (order == null || order.driverId != driverId || !order.status.isActive) {
      return;
    }

    final value = progress.clamp(0.0, 1.0).toDouble();
    _write(() => _col.doc(orderId).update({'legProgress': value}));
  }

  /// Penumpang membatalkan, selama belum dijemput.
  String? cancelByPassenger(String orderId, String passengerId, String reason) {
    final order = findById(orderId);

    if (order == null) return 'Pesanan tidak ditemukan.';
    if (order.passengerId != passengerId) return 'Ini bukan pesananmu.';

    final cancellable = order.status == RideStatus.waiting ||
        order.status == RideStatus.accepted ||
        order.status == RideStatus.driverOnTheWay;
    if (!cancellable) {
      return 'Pesanan tidak dapat dibatalkan pada tahap ini.';
    }

    _apply(order.copyWith(
      status: RideStatus.cancelled,
      cancelledBy: UserRole.passenger,
      cancelReason: reason,
    ));

    _write(() => _col.doc(orderId).update({
          'status': RideStatus.cancelled.name,
          'cancelledBy': UserRole.passenger.name,
          'cancelReason': reason,
        }));

    _notify(order.driverId, 'Pesanan dibatalkan penumpang',
        '${order.pickup.name} → ${order.destination.name}. Alasan: $reason',
        order.id);

    return null;
  }

  /// Driver melepas pesanan sebelum penumpang dijemput. Pesanan kembali
  /// menunggu driver lain, dan driver ini tidak ditawari lagi.
  String? releaseByDriver(String orderId, String driverId, String reason) {
    final order = findById(orderId);

    if (order == null) return 'Pesanan tidak ditemukan.';
    if (order.driverId != driverId) return 'Ini bukan pesananmu.';

    final releasable = order.status == RideStatus.accepted ||
        order.status == RideStatus.driverOnTheWay;
    if (!releasable) {
      return 'Pesanan tidak dapat dilepas setelah penumpang dijemput.';
    }

    _apply(order.copyWith(
      status: RideStatus.waiting,
      clearDriver: true,
      declinedBy: [...order.declinedBy, driverId],
      legProgress: 0,
    ));

    _write(() => _col.doc(orderId).update({
          'status': RideStatus.waiting.name,
          'driverId': null,
          'driverName': null,
          'driverVehicle': null,
          'driverPlate': null,
          'acceptedAt': null,
          'declinedBy': FieldValue.arrayUnion([driverId]),
          'legProgress': 0.0,
        }));

    _notify(order.passengerId, 'Driver melepas pesanan',
        'Kami mencarikan driver lain untukmu. Alasan: $reason', order.id);

    return null;
  }

  String? rateOrder(
    String orderId,
    String passengerId,
    int rating, {
    String? review,
  }) {
    final order = findById(orderId);

    if (order == null) return 'Pesanan tidak ditemukan.';
    if (order.passengerId != passengerId) return 'Ini bukan pesananmu.';
    if (order.status != RideStatus.completed) {
      return 'Rating hanya untuk perjalanan yang selesai.';
    }
    if (order.isRated) return 'Perjalanan ini sudah diberi rating.';
    if (rating < 1 || rating > 5) return 'Rating harus 1 sampai 5.';

    final trimmed = review?.trim();
    final text = (trimmed == null || trimmed.isEmpty) ? null : trimmed;

    _apply(order.copyWith(rating: rating, review: text));

    _write(() => _col.doc(orderId).update({
          'rating': rating,
          if (text != null) 'review': text,
        }));

    _notify(order.driverId, 'Kamu mendapat rating $rating/5',
        text ?? 'Terima kasih sudah mengantar!', order.id);

    return null;
  }
}