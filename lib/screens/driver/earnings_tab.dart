import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../models/ride_order.dart';
import '../../services/auth_service.dart';
import '../../services/ride_order_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/order_card.dart';
import '../common/order_detail_screen.dart';

/// Rekap pendapatan driver: hari ini, 7 hari, total, dan grafik harian.
class EarningsTab extends StatelessWidget {
  const EarningsTab({super.key});

  int _sum(Iterable<RideOrder> orders) =>
      orders.fold<int>(0, (total, o) => total + o.fare);

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: RideOrderService.instance,
      builder: (context, _) {
        final profile = AuthService.instance.currentProfile;
        if (profile == null) return const SizedBox.shrink();

        final completed = RideOrderService.instance.completedFor(profile.id);

        if (completed.isEmpty) {
          return const EmptyState(
            icon: Icons.payments_outlined,
            title: 'Belum ada pendapatan',
            message: 'Selesaikan perjalanan pertamamu dan rekapnya akan '
                'muncul di sini.',
          );
        }

        final now = DateTime.now();
        final days = [
          for (var i = 6; i >= 0; i--) now.subtract(Duration(days: i)),
        ];
        final perDay = [
          for (final day in days)
            _sum(completed.where(
              (o) => o.completedAt != null && isSameDay(o.completedAt!, day),
            )),
        ];
        final maxValue = perDay.fold<int>(0, (a, b) => a > b ? a : b);

        return ListView(
          padding: const EdgeInsets.all(18),
          children: [
            Row(
              children: [
                Expanded(child: _Total('Hari ini', perDay.last)),
                const SizedBox(width: 12),
                Expanded(
                  child: _Total(
                    '7 hari',
                    perDay.fold<int>(0, (a, b) => a + b),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(child: _Total('Total', _sum(completed))),
              ],
            ),
            const SizedBox(height: 20),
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
                  const Text(
                    '7 hari terakhir',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 120,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        for (var i = 0; i < days.length; i++)
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 4),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  Expanded(
                                    child: Align(
                                      alignment: Alignment.bottomCenter,
                                      child: FractionallySizedBox(
                                        heightFactor: maxValue == 0
                                            ? 0.04
                                            : (perDay[i] / maxValue)
                                                .clamp(0.04, 1.0)
                                                .toDouble(),
                                        child: Container(
                                          decoration: BoxDecoration(
                                            color: i == days.length - 1
                                                ? AppTheme.primaryLightColor
                                                : AppTheme.tintColor,
                                            borderRadius:
                                                BorderRadius.circular(6),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    formatWeekday(days[i]),
                                    style: const TextStyle(
                                      fontSize: 10,
                                      color: AppTheme.secondaryTextColor,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'Angka memakai tarif penuh; potongan komisi belum diterapkan.',
              style: TextStyle(fontSize: 11, color: AppTheme.secondaryTextColor),
            ),
            const SizedBox(height: 22),
            const Text(
              'Perjalanan selesai',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 14),
            for (final order in completed.take(20)) ...[
              OrderCard(
                order: order,
                showStatus: false,
                subtitle: formatDateTime(order.completedAt ?? order.createdAt),
                footer: order.passengerName,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => OrderDetailScreen(orderId: order.id),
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

class _Total extends StatelessWidget {
  const _Total(this.label, this.amount);

  final String label;
  final int amount;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.surfaceColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              color: AppTheme.secondaryTextColor,
            ),
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              formatRupiah(amount),
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }
}
