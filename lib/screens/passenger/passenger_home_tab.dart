import 'package:flutter/material.dart';

import '../../core/campus_places.dart';
import '../../core/fare_calculator.dart';
import '../../models/place.dart';
import '../../services/auth_service.dart';
import '../../services/profile_service.dart';
import '../../services/ride_order_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/info_banner.dart';
import '../common/edit_profile_screen.dart';
import 'ai_chat_screen.dart';
import 'booking_screen.dart';
import 'trip_tracking_screen.dart';

class PassengerHomeTab extends StatelessWidget {
  const PassengerHomeTab({super.key, required this.onOpenHistory});

  final VoidCallback onOpenHistory;

  void _push(BuildContext context, Widget page) {
    Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        RideOrderService.instance,
        ProfileService.instance,
      ]),
      builder: (context, _) {
        final profile = AuthService.instance.currentProfile;
        if (profile == null) return const SizedBox.shrink();

        final active = RideOrderService.instance.activeOrderForPassenger(profile.id);
        final firstName = profile.displayName.split(' ').first;

        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              'Halo, $firstName! 👋',
              style: const TextStyle(fontSize: 25, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              'Mau pergi ke mana hari ini?',
              style: TextStyle(color: AppTheme.secondaryTextColor),
            ),
            const SizedBox(height: 22),
            if (active != null) ...[
              InfoBanner(
                icon: active.status.isActive
                    ? Icons.two_wheeler_rounded
                    : Icons.hourglass_top_rounded,
                title: 'Pesanan aktif',
                message: '${active.status.label} • '
                    '${active.pickup.name} → ${active.destination.name}',
                onTap: () =>
                    _push(context, TripTrackingScreen(orderId: active.id)),
              ),
              const SizedBox(height: 18),
            ] else
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: AppTheme.surfaceColor,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppTheme.borderColor),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.two_wheeler,
                            size: 34, color: AppTheme.primaryLightColor),
                        SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Perjalanan hemat mahasiswa',
                                style: TextStyle(
                                    fontSize: 17, fontWeight: FontWeight.bold),
                              ),
                              SizedBox(height: 5),
                              Text(
                                'Pilih titik di peta dan lihat driver menjemputmu.',
                                style: TextStyle(
                                  color: AppTheme.secondaryTextColor,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    ElevatedButton.icon(
                      onPressed: () => _push(context, const BookingScreen()),
                      icon: const Icon(Icons.search),
                      label: const Text('Pesan Perjalanan'),
                    ),
                  ],
                ),
              ),
            if (active == null) ...[
              const SizedBox(height: 24),
              const Text(
                'Tujuan cepat',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final Place place in [
                    ...profile.favorites,
                    ...CampusPlaces.all.take(4),
                  ])
                    ActionChip(
                      avatar: Icon(
                        profile.favorites.contains(place)
                            ? Icons.star_rounded
                            : Icons.school_outlined,
                        size: 16,
                        color: profile.favorites.contains(place)
                            ? AppTheme.warningColor
                            : AppTheme.primaryLightColor,
                      ),
                      label: Text(place.name),
                      onPressed: () => _push(
                        context,
                        BookingScreen(initialDestination: place),
                      ),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 24),
            const Text(
              'Layanan MOJEK',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _ServiceCard(
                    icon: Icons.receipt_long_outlined,
                    title: 'Riwayat',
                    subtitle: 'Lihat semua perjalanan',
                    onTap: onOpenHistory,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _ServiceCard(
                    icon: Icons.smart_toy_outlined,
                    title: 'Asisten',
                    subtitle: 'Tanya MOJEK',
                    onTap: () => _push(context, const AiChatScreen()),
                  ),
                ),
              ],
            ),
            if (!profile.isStudent) ...[
              const SizedBox(height: 24),
              InfoBanner(
                icon: Icons.school_outlined,
                title:
                    'Diskon mahasiswa ${(FareCalculator.studentDiscountRate * 100).round()}%',
                message: 'Isi NIM di profilmu untuk mendapat potongan tarif.',
                onTap: () =>
                    _push(context, EditProfileScreen(profile: profile)),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _ServiceCard extends StatelessWidget {
  const _ServiceCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppTheme.surfaceColor,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppTheme.borderColor),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 28, color: AppTheme.primaryLightColor),
              const SizedBox(height: 14),
              Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 5),
              Text(
                subtitle,
                style: const TextStyle(
                  color: AppTheme.secondaryTextColor,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
