import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../models/enums.dart';
import '../../models/ride_order.dart';
import '../../services/auth_service.dart';
import '../../services/ride_order_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/info_banner.dart';
import '../../widgets/mojek_button.dart';
import '../../widgets/mojek_map.dart';
import '../../widgets/route_summary.dart';
import 'driver_trip_screen.dart';

/// Detail permintaan: driver melihat titik jemput di peta lalu terima/tolak.
class OrderRequestScreen extends StatelessWidget {
  const OrderRequestScreen({super.key, required this.orderId});

  final String orderId;

  void _accept(BuildContext context, RideOrder order) {
    final profile = AuthService.instance.currentProfile;
    if (profile == null) return;

    final error = RideOrderService.instance.acceptOrder(order.id, profile);

    if (error != null) {
      showSnack(context, error, error: true);
      return;
    }

    Navigator.pushReplacement(
      context,
      MaterialPageRoute<void>(
        builder: (_) => DriverTripScreen(orderId: order.id),
      ),
    );
  }

  Future<void> _decline(BuildContext context, RideOrder order) async {
    final profile = AuthService.instance.currentProfile;
    if (profile == null) return;

    final confirmed = await confirmDialog(
      context,
      title: 'Tolak pesanan?',
      message: 'Pesanan ini tidak akan ditawarkan lagi kepadamu.',
      confirmLabel: 'Tolak',
      destructive: true,
    );

    if (!confirmed || !context.mounted) return;

    RideOrderService.instance.declineOrder(order.id, profile.id);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: RideOrderService.instance,
      builder: (context, _) {
        final order = RideOrderService.instance.findById(orderId);

        if (order == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Pesanan')),
            body: const Center(child: Text('Pesanan tidak ditemukan.')),
          );
        }

        final available = order.status == RideStatus.waiting;

        return Scaffold(
          appBar: AppBar(title: const Text('Permintaan Perjalanan')),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.all(18),
              children: [
                if (!available) ...[
                  const InfoBanner(
                    icon: Icons.info_outline,
                    color: AppTheme.warningColor,
                    title: 'Pesanan tidak tersedia lagi',
                    message: 'Sudah diambil driver lain atau dibatalkan.',
                  ),
                  const SizedBox(height: 14),
                ],
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: SizedBox(
                    height: 230,
                    child: MojekMap(
                      fitPoints: [
                        order.pickup.position,
                        order.destination.position,
                      ],
                      polylines: [
                        routeLine([
                          order.pickup.position,
                          order.destination.position,
                        ]),
                      ],
                      markers: [
                        MapMarkers.pickup(order.pickup.position),
                        MapMarkers.destination(order.destination.position),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Container(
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
                        '${order.passengerName} • MOJEK ${order.service.label}',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 14),
                      RouteSummary(
                        pickup: order.pickup.name,
                        destination: order.destination.name,
                      ),
                      const Divider(color: AppTheme.borderColor, height: 28),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${formatDistance(order.distanceMeters)} • ${order.payment.label}',
                              style: const TextStyle(
                                fontSize: 13,
                                color: AppTheme.secondaryTextColor,
                              ),
                            ),
                          ),
                          Text(
                            formatRupiah(order.fare),
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.primaryLightColor,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                MojekButton(
                  label: 'Terima Pesanan',
                  icon: Icons.check_rounded,
                  onPressed: available ? () => _accept(context, order) : null,
                ),
                const SizedBox(height: 12),
                MojekButton(
                  label: 'Tolak',
                  style: MojekButtonStyle.danger,
                  onPressed: available ? () => _decline(context, order) : null,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
