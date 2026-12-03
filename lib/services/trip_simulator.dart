import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../core/route_path.dart';
import '../models/enums.dart';
import '../models/ride_order.dart';
import 'auth_service.dart';
import 'ride_order_service.dart';
import 'routing_service.dart';

class _Run {
  _Run(this.status, this.path, this.progress);

  final RideStatus status;

  /// Mulai dari garis lurus; diganti rute jalan bila berhasil diambil.
  RoutePath path;
  bool isRoadRoute = false;

  /// Bergerak setelah rute siap (atau gagal -> garis lurus).
  bool ready = false;
  double progress;

  /// Progres terakhir yang dikirim ke Firestore (khusus perangkat driver).
  double lastWritten = -1;
}

/// Mensimulasikan posisi driver yang bergerak, tersinkron antar perangkat.
///
/// - **Perangkat driver** menggerakkan titik dan menulis `legProgress` ke
///   Firestore setiap ±2 detik.
/// - **Perangkat penumpang** membaca `legProgress` dan menggambar titik di
///   rute jalan yang sama (rute OSRM sama untuk kedua perangkat).
///
/// Posisinya masih simulasi (bukan GPS driver). Layar hanya memakai
/// [positionOf], [remainingRouteOf], dan [remainingMetersOf].
class TripSimulator extends ChangeNotifier {
  TripSimulator._();

  static final TripSimulator instance = TripSimulator._();

  /// Lama satu tahap (detik); progres naik per detik.
  static const int secondsPerLeg = 24;

  final RoutingService _routing = RoutingService.instance;
  final Map<String, _Run> _runs = {};
  final Map<String, LatLng> _positions = {};
  Timer? _timer;
  bool _attached = false;
  int _tickCount = 0;

  void attach() {
    if (_attached) return;
    _attached = true;
    RideOrderService.instance.addListener(_sync);
    _sync();
  }

  LatLng? positionOf(String orderId) => _positions[orderId];

  /// Sisa lintasan dari posisi driver sampai akhir tahap (untuk digambar).
  List<LatLng>? remainingRouteOf(String orderId) {
    final run = _runs[orderId];
    return run?.path.remainingFrom(run.progress);
  }

  /// Sisa jarak (meter) menyusuri lintasan.
  double? remainingMetersOf(String orderId) {
    final run = _runs[orderId];
    return run?.path.remainingMeters(run.progress);
  }

  /// True bila lintasan sudah memakai rute jalan (bukan garis lurus).
  bool isRoadRouteOf(String orderId) => _runs[orderId]?.isRoadRoute ?? false;

  LatLng _start(RideOrder order) => LatLng(
        order.pickup.position.latitude + 0.006,
        order.pickup.position.longitude + 0.006,
      );

  (LatLng, LatLng) _legOf(RideOrder order) {
    if (order.status == RideStatus.driverOnTheWay) {
      return (_start(order), order.pickup.position);
    }
    return (order.pickup.position, order.destination.position);
  }

  Future<void> _loadRoute(String id, _Run run, LatLng from, LatLng to) async {
    final info = await _routing.route(from, to);

    // Status sudah berganti atau pesanan selesai selagi menunggu.
    if (_runs[id] != run) return;

    if (info != null && info.points.length >= 2) {
      run.path = RoutePath(info.points);
      run.isRoadRoute = true;
    }

    _positions[id] = run.path.at(run.progress);
    run.ready = true;
    notifyListeners();
  }

  void _sync() {
    final live = <String>{};

    for (final order in RideOrderService.instance.orders) {
      final moving = order.status == RideStatus.driverOnTheWay ||
          order.status == RideStatus.passengerPickedUp;
      if (!moving) continue;

      live.add(order.id);
      final existing = _runs[order.id];

      if (existing == null || existing.status != order.status) {
        final leg = _legOf(order);
        final run = _Run(
          order.status,
          RoutePath([leg.$1, leg.$2]),
          order.legProgress,
        );

        _runs[order.id] = run;
        _positions[order.id] = run.path.at(run.progress);
        unawaited(_loadRoute(order.id, run, leg.$1, leg.$2));
      }
    }

    _runs.removeWhere((id, _) => !live.contains(id));
    _positions.removeWhere((id, _) => !live.contains(id));

    if (_runs.isEmpty) {
      _timer?.cancel();
      _timer = null;
    } else {
      _timer ??= Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    }

    notifyListeners();
  }

  void _tick() {
    _tickCount++;
    const step = 1 / secondsPerLeg;
    final me = AuthService.instance.currentUserId;

    for (final entry in _runs.entries) {
      final run = entry.value;
      if (!run.ready) continue;

      final order = RideOrderService.instance.findById(entry.key);
      if (order == null) continue;

      if (me != null && order.driverId == me) {
        // Perangkat driver: menggerakkan titik dan melaporkan progres.
        run.progress = math.min(1.0, run.progress + step);

        final shouldWrite = run.progress != run.lastWritten &&
            (_tickCount.isEven || run.progress >= 1.0);
        if (shouldWrite) {
          run.lastWritten = run.progress;
          RideOrderService.instance.updateLegProgress(
            order.id,
            me,
            run.progress,
          );
        }
      } else {
        // Perangkat lain (penumpang): mengikuti progres dari Firestore,
        // bergerak halus di antara dua pembaruan tetapi tidak jauh mendahului.
        var next = run.progress + step;
        if (order.legProgress > next) next = order.legProgress;

        final cap = math.min(1.0, order.legProgress + 0.25);
        if (next > cap) next = cap;

        run.progress = math.max(run.progress, next);
      }

      _positions[entry.key] = run.path.at(run.progress);
    }

    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}