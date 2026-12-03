import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

/// Satu hasil pencarian alamat/tempat.
class SearchResult {
  const SearchResult({
    required this.title,
    required this.subtitle,
    required this.position,
  });

  /// Nama singkat (mis. "Perpustakaan Pusat").
  final String title;

  /// Alamat lengkap.
  final String subtitle;
  final LatLng position;
}

/// Pencarian alamat dan tempat lewat Nominatim (OpenStreetMap).
///
/// Mengikuti kebijakan penggunaan Nominatim:
/// - maksimal 1 permintaan per detik (ditahan otomatis),
/// - User-Agent yang jelas,
/// - tidak dipakai untuk autocomplete; pencarian hanya dijalankan saat
///   pengguna menekan cari/enter.
///
/// Server publik cocok untuk prototipe. Untuk rilis, pakai geocoder sendiri
/// atau penyedia berbayar; cukup ganti isi [search].
/// Lihat https://operations.osmfoundation.org/policies/nominatim/
class GeocodingService {
  GeocodingService({http.Client? client}) : _client = client ?? http.Client();

  static final GeocodingService instance = GeocodingService();

  static const Duration minInterval = Duration(seconds: 1);
  static const Duration timeout = Duration(seconds: 8);
  static const String userAgent = 'MOJEK-student-prototype/0.2 (com.mojek.app)';

  final http.Client _client;
  DateTime? _lastRequest;

  /// Mencari [query]. Hasil diprioritaskan di sekitar [near] (bukan batasan
  /// mutlak). Mengembalikan pesan galat ramah pengguna bila gagal.
  Future<({List<SearchResult> results, String? error})> search(
    String query, {
    LatLng? near,
  }) async {
    final text = query.trim();

    if (text.length < 3) {
      return (
        results: const <SearchResult>[],
        error: 'Ketik minimal 3 huruf.',
      );
    }

    final last = _lastRequest;
    if (last != null) {
      final wait = minInterval - DateTime.now().difference(last);
      if (wait > Duration.zero) await Future<void>.delayed(wait);
    }
    _lastRequest = DateTime.now();

    final params = <String, String>{
      'q': text,
      'format': 'jsonv2',
      'limit': '8',
      'countrycodes': 'id',
      'accept-language': 'id',
    };

    if (near != null) {
      const span = 0.25; // sekitar 28 km ke tiap arah
      params['viewbox'] = '${near.longitude - span},${near.latitude + span},'
          '${near.longitude + span},${near.latitude - span}';
    }

    try {
      final response = await _client
          .get(
            Uri.https('nominatim.openstreetmap.org', '/search', params),
            headers: {'User-Agent': userAgent, 'Accept': 'application/json'},
          )
          .timeout(timeout);

      if (response.statusCode != 200) {
        return (
          results: const <SearchResult>[],
          error: 'Layanan pencarian sedang bermasalah (${response.statusCode}).',
        );
      }

      final data = jsonDecode(response.body);
      if (data is! List) {
        return (
          results: const <SearchResult>[],
          error: 'Jawaban layanan pencarian tidak dikenali.',
        );
      }

      final results = <SearchResult>[];

      for (final item in data) {
        if (item is! Map) continue;

        final lat = double.tryParse('${item['lat']}');
        final lon = double.tryParse('${item['lon']}');
        if (lat == null || lon == null) continue;

        final display = (item['display_name'] as String?)?.trim() ?? '';
        final name = (item['name'] as String?)?.trim() ?? '';

        final title = name.isNotEmpty
            ? name
            : (display.isNotEmpty ? display.split(',').first.trim() : 'Titik');

        results.add(
          SearchResult(
            title: title,
            subtitle: display.isEmpty ? title : display,
            position: LatLng(lat, lon),
          ),
        );
      }

      return (results: results, error: null);
    } on TimeoutException {
      return (
        results: const <SearchResult>[],
        error: 'Pencarian terlalu lama. Periksa koneksi internetmu.',
      );
    } catch (_) {
      return (
        results: const <SearchResult>[],
        error: 'Tidak dapat terhubung. Periksa koneksi internetmu.',
      );
    }
  }
}
