import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../core/formatters.dart';
import '../../core/geo.dart';
import '../../models/enums.dart';
import '../../models/ride_order.dart';
import '../../services/auth_service.dart';
import '../../services/chat_service.dart';
import '../../services/ride_order_service.dart';
import '../../services/trip_simulator.dart';
import '../../theme/app_theme.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/mojek_button.dart';
import '../../widgets/mojek_map.dart';
import '../../widgets/route_summary.dart';
import '../../widgets/status_style.dart';
import '../common/chat_screen.dart';

/// Perjalanan aktif di sisi driver: peta, langkah status, chat, lepas pesanan.
class DriverTripScreen extends StatelessWidget {
  const DriverTripScreen({super.key, required this.orderId});

  final String orderId;

  static const List<String> _releaseReasons = [
    'Motor bermasalah',
    'Lokasi jemput terlalu jauh',
    'Keadaan darurat',
  ];

  String _primaryLabel(RideStatus status) {
    switch (status) {
      case RideStatus.accepted:
        return 'Mulai Menuju Lokasi Jemput';
      case RideStatus.driverOnTheWay:
        return 'Penumpang Sudah Dijemput';
      case RideStatus.passengerPickedUp:
        return 'Selesaikan Perjalanan';
      case RideStatus.waiting:
      case RideStatus.completed:
      case RideStatus.cancelled:
        return '';
    }
  }

  void _advance(BuildContext context, RideOrder order) {
    final me = AuthService.instance.currentProfile;
    if (me == null) return;

    final error = RideOrderService.instance.advance(order.id, me.id);

    if (error != null) {
      showSnack(context, error, error: true);
      return;
    }

    if (order.status == RideStatus.passengerPickedUp) {
      showSnack(context, 'Perjalanan selesai. Total ${formatRupiah(order.fare)}.');
    }
  }

  Future<void> _release(BuildContext context, RideOrder order) async {
    final me = AuthService.instance.currentProfile;
    if (me == null) return;

    final reason = await showReasonSheet(
      context,
      title: 'Kenapa kamu melepas pesanan?',
      reasons: _releaseReasons,
      confirmLabel: 'Lepas Pesanan',
    );

    if (reason == null || !context.mounted) return;

    final error =
        RideOrderService.instance.releaseByDriver(order.id, me.id, reason);

    if (!context.mounted) return;

    if (error != null) {
      showSnack(context, error, error: true);
      return;
    }

    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        RideOrderService.instance,
        TripSimulator.instance,
        ChatService.instance,
      ]),
      builder: (context, _) {
        final order = RideOrderService.instance.findById(orderId);
        final me = AuthService.instance.currentProfile;

        if (order == null || me == null || order.driverId != me.id) {
          return Scaffold(
            appBar: AppBar(title: const Text('Perjalanan')),
            body: const Center(
              child: Text('Pesanan ini tidak lagi menjadi tugasmu.'),
            ),
          );
        }

        final driverPos = TripSimulator.instance.positionOf(order.id);

        return Scaffold(
          appBar: AppBar(title: const Text('Perjalanan Aktif')),
          body: Column(
            children: [
              Expanded(flex: 9, child: _map(order, driverPos)),
              Expanded(
                flex: 11,
                child: Container(
                  width: double.infinity,
                  decoration: const BoxDecoration(
                    color: AppTheme.backgroundColor,
                    border: Border(top: BorderSide(color: AppTheme.borderColor)),
                  ),
                  child: SafeArea(
                    top: false,
                    child: ListView(
                      padding: const EdgeInsets.all(18),
                      children: _panel(context, order, driverPos),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _map(RideOrder order, LatLng? driverPos) {
    final pickup = order.pickup.position;
    final destination = order.destination.position;

    final bool toPickup = order.status == RideStatus.accepted ||
        order.status == RideStatus.driverOnTheWay;
    final target = toPickup ? pickup : destination;
    final from = driverPos ?? pickup;

    // Sisa rute jalan saat bergerak (null bila belum siap -> garis lurus).
    final moving = order.status == RideStatus.driverOnTheWay ||
        order.status == RideStatus.passengerPickedUp;
    final remaining =
        moving ? TripSimulator.instance.remainingRouteOf(order.id) : null;
    final isRoad = TripSimulator.instance.isRoadRouteOf(order.id);

    return MojekMap(
      key: ValueKey('${order.status.name}-$isRoad'),
      fitPoints:
          remaining ?? (toPickup ? [from, pickup] : [pickup, destination]),
      polylines: [routeLine(remaining ?? [from, target])],
      markers: [
        MapMarkers.pickup(pickup),
        MapMarkers.destination(destination),
        if (driverPos != null) MapMarkers.driver(driverPos),
      ],
    );
  }

  List<Widget> _panel(BuildContext context, RideOrder order, LatLng? driverPos) {
    final widgets = <Widget>[StatusChip(status: order.status)];

    if (driverPos != null &&
        (order.status == RideStatus.driverOnTheWay ||
            order.status == RideStatus.passengerPickedUp)) {
      final target = order.status == RideStatus.driverOnTheWay
          ? order.pickup.position
          : order.destination.position;
      final meters = TripSimulator.instance.remainingMetersOf(order.id) ??
          distanceMeters(driverPos, target);

      widgets.addAll([
        const SizedBox(height: 12),
        Text(
          meters < 30
              ? 'Sudah tiba di titik tujuan tahap ini'
              : '${formatDistance(meters)} lagi • ±${formatEta(etaFor(meters))}',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ]);
    }

    widgets.addAll([
      const SizedBox(height: 14),
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppTheme.surfaceColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppTheme.borderColor),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Penumpang: ${order.passengerName}',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            RouteSummary(
              pickup: order.pickup.name,
              destination: order.destination.name,
            ),
            const Divider(color: AppTheme.borderColor, height: 26),
            Row(
              children: [
                Expanded(
                  child: Text(
                    order.payment == PaymentMethod.cash
                        ? 'Terima tunai dari penumpang'
                        : order.payment.label,
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppTheme.secondaryTextColor,
                    ),
                  ),
                ),
                Text(
                  formatRupiah(order.fare),
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.primaryLightColor,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ]);

    if (order.status.isActive) {
      widgets.addAll([
        const SizedBox(height: 16),
        MojekButton(
          label: _primaryLabel(order.status),
          icon: Icons.arrow_forward_rounded,
          onPressed: () => _advance(context, order),
        ),
        const SizedBox(height: 12),
        MojekButton(
          label: 'Chat Penumpang',
          icon: Icons.chat_bubble_outline_rounded,
          style: MojekButtonStyle.outlined,
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute<void>(
              builder: (_) => ChatScreen(orderId: order.id),
            ),
          ),
        ),
      ]);
    }

    final releasable = order.status == RideStatus.accepted ||
        order.status == RideStatus.driverOnTheWay;

    if (releasable) {
      widgets.addAll([
        const SizedBox(height: 12),
        MojekButton(
          label: 'Lepas Pesanan',
          style: MojekButtonStyle.danger,
          onPressed: () => _release(context, order),
        ),
      ]);
    }

    if (order.status == RideStatus.completed) {
      widgets.addAll([
        const SizedBox(height: 16),
        const Text(
          'Perjalanan selesai. Terima kasih sudah mengantar!',
          style: TextStyle(color: AppTheme.secondaryTextColor),
        ),
        const SizedBox(height: 12),
        MojekButton(
          label: 'Kembali ke Beranda',
          onPressed: () => Navigator.pop(context),
        ),
      ]);
    }

    if (order.status == RideStatus.cancelled) {
      widgets.addAll([
        const SizedBox(height: 16),
        Text(
          'Dibatalkan penumpang'
          '${order.cancelReason == null ? '' : '. Alasan: ${order.cancelReason}'}',
          style: const TextStyle(color: AppTheme.secondaryTextColor, height: 1.5),
        ),
        const SizedBox(height: 12),
        MojekButton(
          label: 'Kembali',
          onPressed: () => Navigator.pop(context),
        ),
      ]);
    }

    return widgets;
  }
}