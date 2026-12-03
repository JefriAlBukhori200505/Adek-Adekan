import 'package:flutter/material.dart';

import '../../models/ride_order.dart';
import '../../services/auth_service.dart';
import '../../services/ride_order_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/order_card.dart';
import '../common/order_detail_screen.dart';
import 'trip_tracking_screen.dart';

class HistoryTab extends StatelessWidget {
  const HistoryTab({super.key});

  void _open(BuildContext context, RideOrder order) {
    final Widget page = order.status.isOpen
        ? TripTrackingScreen(orderId: order.id)
        : OrderDetailScreen(orderId: order.id);

    Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: RideOrderService.instance,
      builder: (context, _) {
        final profile = AuthService.instance.currentProfile;
        if (profile == null) return const SizedBox.shrink();

        final orders = RideOrderService.instance.ordersForPassenger(profile.id);

        if (orders.isEmpty) {
          return const EmptyState(
            icon: Icons.receipt_long_outlined,
            title: 'Belum ada perjalanan',
            message: 'Pesanan yang kamu buat akan muncul di sini. '
                'Ayo pesan perjalanan pertamamu bersama MOJEK!',
          );
        }

        return ListView(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
          children: [
            const Text(
              'Semua perjalananmu',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            const Text(
              'Ketuk pesanan untuk melihat rincian atau memantau perjalanan.',
              style: TextStyle(
                fontSize: 13,
                height: 1.5,
                color: AppTheme.secondaryTextColor,
              ),
            ),
            const SizedBox(height: 18),
            for (final order in orders) ...[
              OrderCard(order: order, onTap: () => _open(context, order)),
              const SizedBox(height: 14),
            ],
          ],
        );
      },
    );
  }
}
