import 'package:flutter/material.dart';

import '../../core/fare_calculator.dart';
import '../../core/formatters.dart';
import '../../core/geo.dart';
import '../../models/enums.dart';
import '../../models/place.dart';
import '../../services/auth_service.dart';
import '../../services/ride_order_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/mojek_button.dart';
import '../../widgets/mojek_map.dart';
import '../../widgets/status_style.dart';
import '../common/place_chooser.dart';
import 'trip_tracking_screen.dart';

class BookingScreen extends StatefulWidget {
  const BookingScreen({super.key, this.initialDestination});

  final Place? initialDestination;

  @override
  State<BookingScreen> createState() => _BookingScreenState();
}

class _BookingScreenState extends State<BookingScreen> {
  Place? _pickup;
  late Place? _destination = widget.initialDestination;
  ServiceType _service = ServiceType.regular;
  PaymentMethod _payment = PaymentMethod.cash;

  bool get _isStudent =>
      AuthService.instance.currentProfile?.isStudent ?? false;

  FareQuote? _quoteFor(ServiceType service) {
    final pickup = _pickup;
    final destination = _destination;
    if (pickup == null || destination == null) return null;

    return FareCalculator.quote(
      straightLineMeters: distanceMeters(pickup.position, destination.position),
      service: service,
      studentDiscount: _isStudent,
    );
  }

  Future<void> _choose({required bool isPickup}) async {
    final favorites = AuthService.instance.currentProfile?.favorites ?? const [];

    final place = await choosePlace(
      context,
      title: isPickup ? 'Pilih lokasi jemput' : 'Pilih tujuan',
      favorites: favorites,
    );

    if (place == null || !mounted) return;

    setState(() {
      if (isPickup) {
        _pickup = place;
      } else {
        _destination = place;
      }
    });
  }

  void _swap() {
    setState(() {
      final temp = _pickup;
      _pickup = _destination;
      _destination = temp;
    });
  }

  Future<void> _submit() async {
    final profile = AuthService.instance.currentProfile;
    final pickup = _pickup;
    final destination = _destination;
    final quote = _quoteFor(_service);

    if (profile == null) return;
    if (pickup == null || destination == null || quote == null) {
      showSnack(context, 'Pilih lokasi jemput dan tujuan dulu.', error: true);
      return;
    }

    final confirmed = await confirmDialog(
      context,
      title: 'Konfirmasi pesanan',
      message: 'Jemput: ${pickup.name}\n'
          'Tujuan: ${destination.name}\n'
          'Layanan: MOJEK ${_service.label}\n'
          'Bayar: ${_payment.label}\n'
          'Total: ${formatRupiah(quote.total)}',
      confirmLabel: 'Kirim Pesanan',
      cancelLabel: 'Periksa Lagi',
    );

    if (!confirmed || !mounted) return;

    final result = RideOrderService.instance.createOrder(
      passenger: profile,
      pickup: pickup,
      destination: destination,
      service: _service,
      payment: _payment,
    );

    if (result.error != null) {
      showSnack(context, result.error!, error: true);
      return;
    }

    await RideOrderService.instance.flushWrites();
    if (!mounted) return;

    Navigator.pushReplacement(
      context,
      MaterialPageRoute<void>(
        builder: (_) => TripTrackingScreen(orderId: result.order!.id),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pickup = _pickup;
    final destination = _destination;
    final quote = _quoteFor(_service);

    return Scaffold(
      appBar: AppBar(title: const Text('Pesan Perjalanan')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Text(
              'Mau pergi ke mana?',
              style: TextStyle(fontSize: 25, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              'Pilih titik jemput dan tujuan, lalu pilih layanan.',
              style: TextStyle(color: AppTheme.secondaryTextColor, height: 1.5),
            ),
            const SizedBox(height: 22),
            _PlaceField(
              label: 'Lokasi jemput',
              place: pickup,
              hint: 'Pilih lokasi jemput',
              icon: Icons.my_location,
              onTap: () => _choose(isPickup: true),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: IconButton(
                tooltip: 'Tukar lokasi',
                onPressed: pickup == null && destination == null ? null : _swap,
                icon: const Icon(Icons.swap_vert_rounded,
                    color: AppTheme.primaryLightColor),
              ),
            ),
            _PlaceField(
              label: 'Tujuan',
              place: destination,
              hint: 'Pilih tujuan',
              icon: Icons.location_on_outlined,
              onTap: () => _choose(isPickup: false),
            ),
            if (pickup != null && destination != null) ...[
              const SizedBox(height: 18),
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: SizedBox(
                  height: 170,
                  child: MojekMap(
                    key: ValueKey('${pickup.position}-${destination.position}'),
                    interactive: false,
                    fitPoints: [pickup.position, destination.position],
                    polylines: [routeLine([pickup.position, destination.position])],
                    markers: [
                      MapMarkers.pickup(pickup.position),
                      MapMarkers.destination(destination.position),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 26),
            const Text(
              'Pilih layanan',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 14),
            for (final service in ServiceType.values) ...[
              _ServiceOption(
                service: service,
                priceText: _quoteFor(service) == null
                    ? 'Mulai ${formatRupiah(service.baseFare)}'
                    : formatRupiah(_quoteFor(service)!.total),
                selected: _service == service,
                onTap: () => setState(() => _service = service),
              ),
              const SizedBox(height: 12),
            ],
            const SizedBox(height: 8),
            const Text(
              'Pembayaran',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            for (final method in PaymentMethod.values)
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  color: AppTheme.surfaceColor,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _payment == method
                        ? AppTheme.primaryLightColor
                        : AppTheme.borderColor,
                  ),
                ),
                child: ListTile(
                  onTap: () => setState(() => _payment = method),
                  leading: Icon(
                    method == PaymentMethod.cash
                        ? Icons.payments_outlined
                        : Icons.account_balance_wallet_outlined,
                    color: AppTheme.primaryLightColor,
                  ),
                  title: Text(method.label),
                  subtitle: Text(
                    method.description,
                    style: const TextStyle(fontSize: 12),
                  ),
                  trailing: Icon(
                    _payment == method
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked,
                    color: _payment == method
                        ? AppTheme.primaryLightColor
                        : AppTheme.secondaryTextColor,
                  ),
                ),
              ),
            const SizedBox(height: 12),
            _FareSummary(quote: quote, isStudent: _isStudent),
            const SizedBox(height: 22),
            MojekButton(
              label: 'Konfirmasi Pesanan',
              icon: Icons.check_circle_outline,
              onPressed: quote == null ? null : _submit,
            ),
          ],
        ),
      ),
    );
  }
}

class _PlaceField extends StatelessWidget {
  const _PlaceField({
    required this.label,
    required this.place,
    required this.hint,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final Place? place;
  final String hint;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 9),
        Material(
          color: AppTheme.surfaceColor,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(14),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppTheme.borderColor),
              ),
              child: Row(
                children: [
                  Icon(icon, color: AppTheme.primaryLightColor),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      place?.name ?? hint,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: place == null
                            ? AppTheme.secondaryTextColor
                            : AppTheme.textColor,
                      ),
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded,
                      color: AppTheme.secondaryTextColor),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ServiceOption extends StatelessWidget {
  const _ServiceOption({
    required this.service,
    required this.priceText,
    required this.selected,
    required this.onTap,
  });

  final ServiceType service;
  final String priceText;
  final bool selected;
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
            border: Border.all(
              color:
                  selected ? AppTheme.primaryLightColor : AppTheme.borderColor,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: AppTheme.tintColor,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(service.icon,
                    color: AppTheme.primaryLightColor, size: 27),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('MOJEK ${service.label}',
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    Text(
                      service.description,
                      style: const TextStyle(
                        color: AppTheme.secondaryTextColor,
                        fontSize: 12,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      priceText,
                      style: const TextStyle(
                        color: AppTheme.primaryLightColor,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                selected
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
                color: selected
                    ? AppTheme.primaryLightColor
                    : AppTheme.secondaryTextColor,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FareSummary extends StatelessWidget {
  const _FareSummary({required this.quote, required this.isStudent});

  final FareQuote? quote;
  final bool isStudent;

  @override
  Widget build(BuildContext context) {
    Widget row(String label, String value, {bool bold = false, Color? color}) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  color: bold
                      ? AppTheme.textColor
                      : AppTheme.secondaryTextColor,
                  fontWeight: bold ? FontWeight.bold : FontWeight.normal,
                ),
              ),
            ),
            Text(
              value,
              style: TextStyle(
                fontSize: bold ? 20 : 14,
                fontWeight: bold ? FontWeight.bold : FontWeight.w500,
                color: color ??
                    (bold ? AppTheme.primaryLightColor : AppTheme.textColor),
              ),
            ),
          ],
        ),
      );
    }

    final q = quote;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.surfaceColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.receipt_long_outlined,
                  color: AppTheme.primaryLightColor),
              SizedBox(width: 10),
              Text('Estimasi tarif',
                  style: TextStyle(fontWeight: FontWeight.w600)),
            ],
          ),
          const SizedBox(height: 12),
          if (q == null)
            const Text(
              'Pilih lokasi jemput dan tujuan untuk melihat tarif.',
              style: TextStyle(color: AppTheme.secondaryTextColor),
            )
          else ...[
            row('Jarak (perkiraan)', formatDistance(q.distanceMeters)),
            row('Tarif', formatRupiah(q.grossFare)),
            if (q.discount > 0)
              row('Diskon mahasiswa', '-${formatRupiah(q.discount)}',
                  color: AppTheme.primaryLightColor),
            const Divider(color: AppTheme.borderColor, height: 20),
            row('Total', formatRupiah(q.total), bold: true),
          ],
          const SizedBox(height: 10),
          Text(
            isStudent
                ? 'Diskon mahasiswa aktif.'
                : 'Isi NIM di profil untuk diskon mahasiswa.',
            style: const TextStyle(
              color: AppTheme.secondaryTextColor,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}
