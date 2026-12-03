import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../models/enums.dart';
import '../../services/auth_service.dart';
import '../../services/profile_service.dart';
import '../../services/ride_order_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/info_banner.dart';
import '../../widgets/order_card.dart';
import 'driver_trip_screen.dart';
import 'order_request_screen.dart';

class IncomingOrdersTab extends StatelessWidget {
  const IncomingOrdersTab({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        ProfileService.instance,
        RideOrderService.instance,
      ]),
      builder: (context, _) {
        final profile = AuthService.instance.currentProfile;
        if (profile == null) return const SizedBox.shrink();

        if (!profile.isOnline) {
          return const EmptyState(
            icon: Icons.power_settings_new_rounded,
            title: 'Kamu sedang offline',
            message: 'Aktifkan status online di Beranda untuk melihat dan '
                'menerima pesanan.',
          );
        }

        final service = RideOrderService.instance;
        final active = service.activeOrderForDriver(profile.id);

        if (active != null) {
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              InfoBanner(
                icon: Icons.two_wheeler_rounded,
                title: 'Selesaikan perjalanan aktifmu dulu',
                message: '${active.pickup.name} → ${active.destination.name}',
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => DriverTripScreen(orderId: active.id),
                  ),
                ),
              ),
            ],
          );
        }

        final orders = service.incomingFor(profile.id);

        if (orders.isEmpty) {
          return const EmptyState(
            icon: Icons.assignment_outlined,
            title: 'Belum ada pesanan',
            message: 'Pesanan dari penumpang akan muncul di sini secara '
                'otomatis. Tetap online ya.',
          );
        }

        return ListView(
          padding: const EdgeInsets.all(18),
          children: [
            Text(
              '${orders.length} pesanan menunggu',
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            const Text(
              'Pesanan Prioritas ditampilkan paling atas.',
              style: TextStyle(fontSize: 13, color: AppTheme.secondaryTextColor),
            ),
            const SizedBox(height: 16),
            for (final order in orders) ...[
              OrderCard(
                order: order,
                showStatus: false,
                subtitle:
                    '${order.passengerName} • ${formatTime(order.createdAt)}',
                footer:
                    '${formatDistance(order.distanceMeters)} • ${order.payment.label}',
                badge: order.service == ServiceType.priority ? 'PRIORITAS' : null,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => OrderRequestScreen(orderId: order.id),
                  ),
                ),
              ),
              const SizedBox(height: 14),
            ],
          ],
        );
      },
    );
  }
}
