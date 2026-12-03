import 'package:flutter/material.dart';

import '../../core/campus_places.dart';
import '../../models/place.dart';
import '../../services/location_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/dialogs.dart';
import 'location_picker_screen.dart';

/// Sheet untuk memilih lokasi: GPS, peta, favorit, atau lokasi kampus.
Future<Place?> choosePlace(
  BuildContext context, {
  required String title,
  List<Place> favorites = const [],
}) {
  return showModalBottomSheet<Place>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppTheme.surfaceColor,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (sheetContext) => _PlaceChooser(title: title, favorites: favorites),
  );
}

class _PlaceChooser extends StatelessWidget {
  const _PlaceChooser({required this.title, required this.favorites});

  final String title;
  final List<Place> favorites;

  Future<void> _useGps(BuildContext context) async {
    final result = await LocationService.currentPosition();
    if (!context.mounted) return;

    final position = result.position;
    if (position == null) {
      showSnack(context, result.error ?? 'Lokasi tidak tersedia.', error: true);
      return;
    }

    Navigator.pop(context, Place(name: 'Lokasi saya', position: position));
  }

  Future<void> _pickOnMap(BuildContext context, {bool search = false}) async {
    final place = await Navigator.push<Place>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            LocationPickerScreen(title: title, autofocusSearch: search),
      ),
    );

    if (place != null && context.mounted) Navigator.pop(context, place);
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      maxChildSize: 0.92,
      minChildSize: 0.4,
      builder: (context, scrollController) {
        return ListView(
          controller: scrollController,
          padding: const EdgeInsets.fromLTRB(8, 16, 8, 24),
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(height: 8),
            ListTile(
              leading: const Icon(Icons.my_location_rounded,
                  color: AppTheme.primaryLightColor),
              title: const Text('Lokasi saya saat ini'),
              subtitle: const Text('Pakai GPS perangkat'),
              onTap: () => _useGps(context),
            ),
            ListTile(
              leading: const Icon(Icons.search_rounded,
                  color: AppTheme.primaryLightColor),
              title: const Text('Cari alamat atau tempat'),
              subtitle: const Text('Ketik nama jalan, gedung, atau tempat'),
              onTap: () => _pickOnMap(context, search: true),
            ),
            ListTile(
              leading: const Icon(Icons.map_outlined,
                  color: AppTheme.primaryLightColor),
              title: const Text('Pilih di peta'),
              subtitle: const Text('Geser peta untuk menentukan titik'),
              onTap: () => _pickOnMap(context),
            ),
            if (favorites.isNotEmpty) ...[
              _header('Favoritmu'),
              for (final place in favorites)
                ListTile(
                  leading: const Icon(Icons.star_rounded,
                      color: AppTheme.warningColor),
                  title: Text(place.name),
                  onTap: () => Navigator.pop(context, place),
                ),
            ],
            _header('Lokasi kampus'),
            for (final place in CampusPlaces.all)
              ListTile(
                leading: const Icon(Icons.school_outlined,
                    color: AppTheme.primaryLightColor),
                title: Text(place.name),
                onTap: () => Navigator.pop(context, place),
              ),
          ],
        );
      },
    );
  }

  Widget _header(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
        child: Text(
          text,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: AppTheme.secondaryTextColor,
          ),
        ),
      );
}
