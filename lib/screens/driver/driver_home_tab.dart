import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../models/user_profile.dart';
import '../../services/auth_service.dart';
import '../../services/profile_service.dart';
import '../../services/ride_order_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/info_banner.dart';
import '../../widgets/mojek_button.dart';
import '../common/edit_profile_screen.dart';
import 'driver_trip_screen.dart';

class DriverHomeTab extends StatelessWidget {
  const DriverHomeTab({super.key, required this.onOpenOrders});

  final VoidCallback onOpenOrders;

  Future<void> _toggleOnline(
    BuildContext context,
    UserProfile profile,
    bool hasActiveTrip,
  ) async {
    if (!profile.isOnline && !profile.isReadyToDrive) {
      showSnack(context, 'Lengkapi profil dan data motor dulu.', error: true);
      Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => EditProfileScreen(profile: profile),
        ),
      );
      return;
    }

    if (profile.isOnline && hasActiveTrip) {
      showSnack(context, 'Selesaikan perjalanan aktif sebelum offline.',
          error: true);
      return;
    }

    await ProfileService.instance.setOnline(profile.id, !profile.isOnline);
  }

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

        final orders = RideOrderService.instance;
        final active = orders.activeOrderForDriver(profile.id);
        final now = DateTime.now();
        final today = orders
            .completedFor(profile.id)
            .where((o) => o.completedAt != null && isSameDay(o.completedAt!, now))
            .toList();
        final earnedToday = today.fold<int>(0, (sum, o) => sum + o.fare);
        final rating = orders.ratingOfDriver(profile.id);
        final incoming = orders.incomingFor(profile.id).length;

        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              'Halo, ${profile.displayName.split(' ').first}!',
              style: const TextStyle(fontSize: 25, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              'Siap mengantar teman-teman kampus hari ini?',
              style: TextStyle(color: AppTheme.secondaryTextColor),
            ),
            const SizedBox(height: 22),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: profile.isOnline
                    ? AppTheme.tintSurfaceColor
                    : AppTheme.surfaceColor,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: profile.isOnline
                      ? AppTheme.primaryLightColor
                      : AppTheme.borderColor,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    profile.isOnline
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked,
                    color: profile.isOnline
                        ? AppTheme.primaryLightColor
                        : AppTheme.secondaryTextColor,
                    size: 30,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          profile.isOnline ? 'Kamu sedang online' : 'Kamu offline',
                          style: const TextStyle(
                              fontSize: 17, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          profile.isOnline
                              ? 'Pesanan baru akan masuk ke daftar pesanan.'
                              : 'Aktifkan untuk mulai menerima pesanan.',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.secondaryTextColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Switch(
                    value: profile.isOnline,
                    onChanged: (_) =>
                        _toggleOnline(context, profile, active != null),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            if (active != null) ...[
              InfoBanner(
                icon: Icons.two_wheeler_rounded,
                title: 'Perjalanan sedang aktif',
                message: '${active.pickup.name} → ${active.destination.name}',
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => DriverTripScreen(orderId: active.id),
                  ),
                ),
              ),
              const SizedBox(height: 18),
            ] else if (profile.isOnline) ...[
              MojekButton(
                label: incoming == 0
                    ? 'Lihat Pesanan Masuk'
                    : 'Lihat $incoming Pesanan Masuk',
                icon: Icons.assignment_outlined,
                onPressed: onOpenOrders,
              ),
              const SizedBox(height: 18),
            ],
            const Text(
              'Aktivitas hari ini',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _Stat(
                    icon: Icons.route_rounded,
                    label: 'Perjalanan',
                    value: '${today.length}',
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _Stat(
                    icon: Icons.payments_outlined,
                    label: 'Pendapatan',
                    value: formatRupiah(earnedToday),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _Stat(
              icon: Icons.star_rounded,
              label: 'Rating',
              value: rating.count == 0
                  ? 'Belum ada'
                  : '${rating.average.toStringAsFixed(1)} dari ${rating.count} ulasan',
            ),
          ],
        );
      },
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.icon, required this.label, required this.value});

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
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
          Icon(icon, color: AppTheme.primaryLightColor),
          const SizedBox(height: 12),
          Text(
            value,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: AppTheme.secondaryTextColor,
            ),
          ),
        ],
      ),
    );
  }
}
