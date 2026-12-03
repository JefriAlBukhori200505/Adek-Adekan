import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../models/enums.dart';
import '../../models/ride_order.dart';
import '../../services/auth_service.dart';
import '../../services/ride_order_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/mojek_button.dart';
import '../../widgets/mojek_map.dart';
import '../../widgets/profile_avatar.dart';
import '../../widgets/rating_stars.dart';
import '../../widgets/route_summary.dart';
import '../../widgets/status_style.dart';

/// Rincian dan struk perjalanan (untuk penumpang maupun driver).
class OrderDetailScreen extends StatelessWidget {
  const OrderDetailScreen({super.key, required this.orderId});

  final String orderId;

  @override
  Widget build(BuildContext context) {
    final service = RideOrderService.instance;

    return ListenableBuilder(
      listenable: service,
      builder: (context, _) {
        final order = service.findById(orderId);

        return Scaffold(
          appBar: AppBar(title: const Text('Rincian Perjalanan')),
          body: order == null
              ? const Center(child: Text('Pesanan tidak ditemukan.'))
              : _buildBody(context, order),
        );
      },
    );
  }

  Widget _buildBody(BuildContext context, RideOrder order) {
    final me = AuthService.instance.currentProfile;
    final isPassenger = me != null && me.id == order.passengerId;
    final canRate = isPassenger &&
        order.status == RideStatus.completed &&
        !order.isRated &&
        order.hasDriver;

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          StatusChip(status: order.status),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: SizedBox(
              height: 190,
              child: MojekMap(
                interactive: false,
                fitPoints: [order.pickup.position, order.destination.position],
                polylines: [
                  routeLine([order.pickup.position, order.destination.position]),
                ],
                markers: [
                  MapMarkers.pickup(order.pickup.position),
                  MapMarkers.destination(order.destination.position),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          _card(
            child: RouteSummary(
              pickup: order.pickup.name,
              destination: order.destination.name,
            ),
          ),
          const SizedBox(height: 14),
          _card(
            child: Column(
              children: [
                _row('Layanan', 'MOJEK ${order.service.label}'),
                _row('Jarak (perkiraan)', formatDistance(order.distanceMeters)),
                _row('Dipesan', formatDateTime(order.createdAt)),
                if (order.completedAt != null)
                  _row('Selesai', formatDateTime(order.completedAt!)),
                _row('Pembayaran', order.payment.label),
                const Divider(color: AppTheme.borderColor, height: 24),
                _row('Tarif', formatRupiah(order.grossFare)),
                if (order.discount > 0)
                  _row('Diskon mahasiswa', '-${formatRupiah(order.discount)}',
                      valueColor: AppTheme.primaryLightColor),
                _row('Total', formatRupiah(order.fare), bold: true),
              ],
            ),
          ),
          if (order.hasDriver) ...[
            const SizedBox(height: 14),
            _card(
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
                          '${order.driverVehicle ?? '-'} • ${order.driverPlate ?? '-'}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.secondaryTextColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (order.isRated) ...[
            const SizedBox(height: 14),
            _card(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Rating',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  RatingStars(value: order.rating!.toDouble(), size: 24),
                  if (order.review != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      order.review!,
                      style: const TextStyle(
                        color: AppTheme.secondaryTextColor,
                        height: 1.5,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
          if (order.status == RideStatus.cancelled) ...[
            const SizedBox(height: 14),
            _card(
              child: Text(
                'Dibatalkan oleh ${order.cancelledBy?.label ?? '-'}'
                '${order.cancelReason == null ? '' : '\nAlasan: ${order.cancelReason}'}',
                style: const TextStyle(height: 1.5),
              ),
            ),
          ],
          if (canRate) ...[
            const SizedBox(height: 20),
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
          ],
        ],
      ),
    );
  }

  Widget _card({required Widget child}) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppTheme.surfaceColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppTheme.borderColor),
        ),
        child: child,
      );

  Widget _row(
    String label,
    String value, {
    bool bold = false,
    Color? valueColor,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: bold ? AppTheme.textColor : AppTheme.secondaryTextColor,
                fontWeight: bold ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            value,
            style: TextStyle(
              fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
              fontSize: bold ? 17 : 14,
              color: valueColor ??
                  (bold ? AppTheme.primaryLightColor : AppTheme.textColor),
            ),
          ),
        ],
      ),
    );
  }
}
