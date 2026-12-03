import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import '../../widgets/profile_avatar.dart';
import '../../widgets/rating_stars.dart';
import '../../widgets/route_summary.dart';
import '../../widgets/status_style.dart';
import '../common/chat_screen.dart';
import '../common/order_detail_screen.dart';

/// Memantau perjalanan: peta, posisi driver, ETA, chat, batal, dan SOS.
class TripTrackingScreen extends StatefulWidget {
  const TripTrackingScreen({super.key, required this.orderId});

  final String orderId;

  @override
  State<TripTrackingScreen> createState() => _TripTrackingScreenState();
}

class _TripTrackingScreenState extends State<TripTrackingScreen> {
  static const List<String> _cancelReasons = [
    'Salah memilih lokasi',
    'Terlalu lama menunggu',
    'Rencana berubah',
  ];

  bool _ratingPrompted = false;

  @override
  void initState() {
    super.initState();
    RideOrderService.instance.addListener(_maybePromptRating);
  }

  @override
  void dispose() {
    RideOrderService.instance.removeListener(_maybePromptRating);
    super.dispose();
  }

  /// Menawarkan rating satu kali ketika perjalanan baru saja selesai.
  void _maybePromptRating() {
    if (_ratingPrompted || !mounted) return;

    final order = RideOrderService.instance.findById(widget.orderId);
    if (order == null ||
        order.status != RideStatus.completed ||
        order.isRated ||
        !order.hasDriver) {
      return;
    }

    _ratingPrompted = true;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showRatingSheet(
        context,
        orderId: order.id,
        passengerId: order.passengerId,
        driverName: order.driverName ?? 'driver',
      );
    });
  }

  Future<void> _cancel(RideOrder order) async {
    final me = AuthService.instance.currentProfile;
    if (me == null) return;

    final reason = await showReasonSheet(
      context,
      title: 'Kenapa kamu membatalkan?',
      reasons: _cancelReasons,
      confirmLabel: 'Batalkan Pesanan',
    );

    if (reason == null || !mounted) return;

    final error =
        RideOrderService.instance.cancelByPassenger(order.id, me.id, reason);

    if (!mounted) return;
    showSnack(context, error ?? 'Pesanan dibatalkan.', error: error != null);
  }

  void _openChat(RideOrder order) {
    Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => ChatScreen(orderId: order.id)),
    );
  }

  Future<void> _showSos(RideOrder order) async {
    final summary = 'MOJEK - perjalanan saya\n'
        'Driver: ${order.driverName ?? '-'} (${order.driverPlate ?? '-'})\n'
        'Motor: ${order.driverVehicle ?? '-'}\n'
        'Dari: ${order.pickup.name}\n'
        'Ke: ${order.destination.name}\n'
        'Waktu pesan: ${formatDateTime(order.createdAt)}';

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppTheme.surfaceColor,
        title: const Row(
          children: [
            Icon(Icons.emergency_outlined, color: AppTheme.errorColor),
            SizedBox(width: 10),
            Text('Bantuan darurat'),
          ],
        ),
        content: const Text(
          'Dalam keadaan darurat, segera hubungi 112 atau minta bantuan orang '
          'di sekitarmu.\n\nKamu juga bisa menyalin detail perjalanan untuk '
          'dikirim ke keluarga atau teman lewat aplikasi pesan.',
          style: TextStyle(color: AppTheme.secondaryTextColor, height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Tutup'),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: summary));
              if (dialogContext.mounted) Navigator.pop(dialogContext);
              if (mounted) showSnack(context, 'Detail perjalanan disalin.');
            },
            icon: const Icon(Icons.copy_rounded, size: 18),
            label: const Text('Salin detail'),
          ),
        ],
      ),
    );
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
        final order = RideOrderService.instance.findById(widget.orderId);

        if (order == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Perjalanan')),
            body: const Center(child: Text('Pesanan tidak ditemukan.')),
          );
        }

        final driverPos = TripSimulator.instance.positionOf(order.id);

        return Scaffold(
          appBar: AppBar(title: const Text('Perjalananmu')),
          body: Column(
            children: [
              Expanded(flex: 9, child: _buildMap(order, driverPos)),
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
                      children: _buildPanel(order, driverPos),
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

  Widget _buildMap(RideOrder order, LatLng? driverPos) {
    final pickup = order.pickup.position;
    final destination = order.destination.position;

    final List<LatLng> fit;
    final List<LatLng> line;

    // Sisa rute jalan (null bila belum siap -> garis lurus).
    final remaining = TripSimulator.instance.remainingRouteOf(order.id);
    final isRoad = TripSimulator.instance.isRoadRouteOf(order.id);

    switch (order.status) {
      case RideStatus.driverOnTheWay:
        line = remaining ?? [driverPos ?? pickup, pickup];
        fit = line;
      case RideStatus.passengerPickedUp:
        line = remaining ?? [driverPos ?? pickup, destination];
        fit = line;
      case RideStatus.waiting:
      case RideStatus.accepted:
      case RideStatus.completed:
      case RideStatus.cancelled:
        fit = [pickup, destination];
        line = [pickup, destination];
    }

    return MojekMap(
      // Peta dibuat ulang saat status berganti atau rute jalan siap,
      // agar kamera menyesuaikan.
      key: ValueKey('${order.status.name}-$isRoad'),
      fitPoints: fit,
      polylines: [routeLine(line)],
      markers: [
        MapMarkers.pickup(pickup),
        MapMarkers.destination(destination),
        if (driverPos != null) MapMarkers.driver(driverPos),
      ],
    );
  }

  List<Widget> _buildPanel(RideOrder order, LatLng? driverPos) {
    final widgets = <Widget>[StatusChip(status: order.status)];

    // ETA saat driver bergerak.
    if (driverPos != null &&
        (order.status == RideStatus.driverOnTheWay ||
            order.status == RideStatus.passengerPickedUp)) {
      final target = order.status == RideStatus.driverOnTheWay
          ? order.pickup.position
          : order.destination.position;
      final meters = TripSimulator.instance.remainingMetersOf(order.id) ??
          distanceMeters(driverPos, target);
      final arrived = meters < 30;

      widgets.addAll([
        const SizedBox(height: 14),
        Row(
          children: [
            const Icon(Icons.schedule_rounded,
                color: AppTheme.primaryLightColor, size: 20),
            const SizedBox(width: 8),
            Text(
              arrived
                  ? (order.status == RideStatus.driverOnTheWay
                      ? 'Driver sudah tiba di lokasi jemput'
                      : 'Hampir sampai di tujuan')
                  : '${formatEta(etaFor(meters))} lagi • ${formatDistance(meters)}',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ]);
    }

    if (order.status == RideStatus.waiting) {
      widgets.addAll([
        const SizedBox(height: 16),
        const Row(
          children: [
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            SizedBox(width: 12),
            Expanded(
              child: Text(
                'Mencari driver terdekat. Pesanan akan muncul di daftar driver yang online.',
                style: TextStyle(
                  color: AppTheme.secondaryTextColor,
                  height: 1.4,
                  fontSize: 13,
                ),
              ),
            ),
          ],
        ),
      ]);
    }

    if (order.hasDriver && order.status.isActive) {
      widgets.addAll([const SizedBox(height: 16), _driverCard(order)]);
    }

    widgets.addAll([
      const SizedBox(height: 16),
      _box(
        child: Column(
          children: [
            RouteSummary(
              pickup: order.pickup.name,
              destination: order.destination.name,
            ),
            const SizedBox(height: 12),
            const Divider(color: AppTheme.borderColor, height: 1),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    order.payment.label,
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppTheme.secondaryTextColor,
                    ),
                  ),
                ),
                Text(
                  formatRupiah(order.fare),
                  style: const TextStyle(
                    fontSize: 18,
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

    // Aksi sesuai status.
    final canCancel = order.status == RideStatus.waiting ||
        order.status == RideStatus.accepted ||
        order.status == RideStatus.driverOnTheWay;

    if (order.status.isActive) {
      widgets.addAll([
        const SizedBox(height: 14),
        MojekButton(
          label: 'Chat dengan Driver',
          icon: Icons.chat_bubble_outline_rounded,
          style: MojekButtonStyle.outlined,
          onPressed: () => _openChat(order),
        ),
      ]);
    }

    if (order.status == RideStatus.passengerPickedUp) {
      widgets.addAll([
        const SizedBox(height: 12),
        MojekButton(
          label: 'Bantuan Darurat',
          icon: Icons.emergency_outlined,
          style: MojekButtonStyle.danger,
          onPressed: () => _showSos(order),
        ),
      ]);
    }

    if (canCancel) {
      widgets.addAll([
        const SizedBox(height: 12),
        MojekButton(
          label: 'Batalkan Pesanan',
          icon: Icons.cancel_outlined,
          style: MojekButtonStyle.danger,
          onPressed: () => _cancel(order),
        ),
      ]);
    }

    if (order.status == RideStatus.completed) {
      widgets.addAll([
        const SizedBox(height: 14),
        if (order.isRated)
          Row(
            children: [
              const Text('Ratingmu: '),
              RatingStars(value: order.rating!.toDouble(), size: 22),
            ],
          )
        else
          MojekButton(
            label: 'Beri Rating Driver',
            icon: Icons.star_rounded,
            onPressed: () => showRatingSheet(
              context,
              orderId: order.id,
              passengerId: order.passengerId,
              driverName: order.driverName ?? 'driver',
            ),
          ),
        const SizedBox(height: 12),
        MojekButton(
          label: 'Lihat Rincian',
          icon: Icons.receipt_long_outlined,
          style: MojekButtonStyle.outlined,
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute<void>(
              builder: (_) => OrderDetailScreen(orderId: order.id),
            ),
          ),
        ),
      ]);
    }

    if (order.status == RideStatus.cancelled) {
      widgets.addAll([
        const SizedBox(height: 14),
        Text(
          'Dibatalkan oleh ${order.cancelledBy?.label ?? '-'}'
          '${order.cancelReason == null ? '' : '. Alasan: ${order.cancelReason}'}',
          style: const TextStyle(color: AppTheme.secondaryTextColor, height: 1.5),
        ),
      ]);
    }

    return widgets;
  }

  Widget _driverCard(RideOrder order) {
    return _box(
      child: Row(
        children: [
          ProfileAvatar(name: order.driverName ?? 'Driver', radius: 24),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  order.driverName ?? 'Driver',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 3),
                Text(
                  order.driverVehicle ?? '-',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppTheme.secondaryTextColor,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: AppTheme.tintSurfaceColor,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppTheme.tintColor),
            ),
            child: Text(
              order.driverPlate ?? '-',
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                letterSpacing: 1,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _box({required Widget child}) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppTheme.surfaceColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppTheme.borderColor),
        ),
        child: child,
      );
}