import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../core/campus_places.dart';
import '../../models/place.dart';
import '../../services/geocoding_service.dart';
import '../../services/location_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/mojek_button.dart';
import '../../widgets/mojek_map.dart';

/// Memilih titik: cari alamat, atau geser peta (pin tetap di tengah).
/// Mengembalikan [Place] lewat Navigator.pop.
class LocationPickerScreen extends StatefulWidget {
  const LocationPickerScreen({
    super.key,
    required this.title,
    this.initial,
    this.autofocusSearch = false,
  });

  final String title;
  final LatLng? initial;

  /// Langsung membuka keyboard di kolom pencarian.
  final bool autofocusSearch;

  @override
  State<LocationPickerScreen> createState() => _LocationPickerScreenState();
}

class _LocationPickerScreenState extends State<LocationPickerScreen> {
  final MapController _mapController = MapController();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _searchController = TextEditingController();

  late LatLng _center = widget.initial ?? CampusPlaces.center;
  bool _locating = false;

  bool _searching = false;
  bool _searched = false;
  String? _searchError;
  List<SearchResult> _results = const [];

  @override
  void dispose() {
    _mapController.dispose();
    _nameController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _jumpTo(LatLng point, {String? name}) {
    _center = point;
    _mapController.move(point, 17);
    if (name != null) _nameController.text = name;
  }

  Future<void> _search() async {
    FocusScope.of(context).unfocus();

    setState(() {
      _searching = true;
      _searchError = null;
    });

    final outcome = await GeocodingService.instance.search(
      _searchController.text,
      near: _center,
    );
    if (!mounted) return;

    setState(() {
      _searching = false;
      _searched = outcome.error == null;
      _results = outcome.results;
      _searchError = outcome.error;
    });
  }

  void _clearSearch({bool clearText = true}) {
    if (clearText) _searchController.clear();
    setState(() {
      _searching = false;
      _searched = false;
      _searchError = null;
      _results = const [];
    });
  }

  void _pickResult(SearchResult result) {
    _jumpTo(result.position, name: result.title);
    _clearSearch();
  }

  Future<void> _useMyLocation() async {
    setState(() => _locating = true);
    final result = await LocationService.currentPosition();
    if (!mounted) return;
    setState(() => _locating = false);

    final position = result.position;
    if (position == null) {
      showSnack(context, result.error ?? 'Lokasi tidak tersedia.', error: true);
      return;
    }

    _jumpTo(position, name: 'Lokasi saya');
  }

  void _confirm() {
    final typed = _nameController.text.trim();
    final name = typed.isNotEmpty
        ? typed
        : (CampusPlaces.nearest(_center)?.name ?? 'Titik di peta');

    Navigator.pop(context, Place(name: name, position: _center));
  }

  bool get _showResultPanel =>
      !_searching && (_results.isNotEmpty || _searchError != null || _searched);

  Widget _buildResultPanel() {
    final Widget content;

    if (_searchError != null) {
      content = _message(_searchError!, color: AppTheme.errorColor);
    } else if (_results.isEmpty) {
      content = _message(
        'Tidak ada hasil. Coba kata kunci lain, tambahkan nama kota, '
        'atau geser peta.',
      );
    } else {
      content = ListView.separated(
        shrinkWrap: true,
        padding: EdgeInsets.zero,
        itemCount: _results.length,
        separatorBuilder: (_, _) =>
            const Divider(height: 1, color: AppTheme.borderColor),
        itemBuilder: (context, index) {
          final result = _results[index];

          return ListTile(
            dense: true,
            leading: const Icon(
              Icons.location_on_outlined,
              color: AppTheme.primaryLightColor,
            ),
            title: Text(
              result.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              result.subtitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                color: AppTheme.secondaryTextColor,
              ),
            ),
            onTap: () => _pickResult(result),
          );
        },
      );
    }

    return Material(
      elevation: 8,
      color: AppTheme.surfaceColor,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 300),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(child: content),
            const Divider(height: 1, color: AppTheme.borderColor),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 4, 6),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Data pencarian © OpenStreetMap contributors',
                      style: TextStyle(
                        fontSize: 10,
                        color: AppTheme.secondaryTextColor,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _clearSearch,
                    child: const Text('Tutup'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _message(String text, {Color color = AppTheme.secondaryTextColor}) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Text(text, style: TextStyle(color: color, height: 1.5)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
            child: TextField(
              controller: _searchController,
              autofocus: widget.autofocusSearch,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _search(),
              onChanged: (value) {
                if (value.isEmpty && (_searched || _results.isNotEmpty)) {
                  _clearSearch(clearText: false);
                }
              },
              decoration: InputDecoration(
                hintText: 'Cari alamat atau tempat (mis. Jalan Setia Budi)',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _searching
                    ? const Padding(
                        padding: EdgeInsets.all(14),
                        child: SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    : IconButton(
                        tooltip: 'Cari',
                        onPressed: _search,
                        icon: const Icon(
                          Icons.arrow_forward_rounded,
                          color: AppTheme.primaryLightColor,
                        ),
                      ),
              ),
            ),
          ),
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              children: [
                for (final place in CampusPlaces.all)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ActionChip(
                      label: Text(place.name),
                      onPressed: () => _jumpTo(place.position, name: place.name),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: MojekMap(
                    controller: _mapController,
                    center: _center,
                    zoom: 16,
                    onPositionChanged: (camera, hasGesture) {
                      _center = camera.center;
                    },
                  ),
                ),
                // Ujung bawah ikon tepat berada di titik tengah peta.
                const IgnorePointer(
                  child: Center(
                    child: Padding(
                      padding: EdgeInsets.only(bottom: 44),
                      child: Icon(
                        Icons.location_on_rounded,
                        size: 44,
                        color: AppTheme.errorColor,
                      ),
                    ),
                  ),
                ),
                Positioned(
                  right: 14,
                  bottom: 14,
                  child: FloatingActionButton.small(
                    heroTag: 'locate-me',
                    backgroundColor: AppTheme.surfaceColor,
                    foregroundColor: AppTheme.primaryLightColor,
                    onPressed: _locating ? null : _useMyLocation,
                    child: _locating
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.my_location_rounded),
                  ),
                ),
                if (_showResultPanel)
                  Positioned(
                    top: 6,
                    left: 12,
                    right: 12,
                    child: _buildResultPanel(),
                  ),
              ],
            ),
          ),
          Container(
            padding: EdgeInsets.fromLTRB(
              16,
              14,
              16,
              14 + MediaQuery.viewPaddingOf(context).bottom,
            ),
            decoration: const BoxDecoration(
              color: AppTheme.surfaceColor,
              border: Border(top: BorderSide(color: AppTheme.borderColor)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: _nameController,
                  maxLength: 60,
                  decoration: const InputDecoration(
                    hintText: 'Nama lokasi (opsional), mis. Kos Melati',
                    prefixIcon: Icon(Icons.edit_location_alt_outlined),
                    counterText: '',
                  ),
                ),
                const SizedBox(height: 12),
                MojekButton(
                  label: 'Pilih Lokasi Ini',
                  icon: Icons.check_rounded,
                  onPressed: _confirm,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
