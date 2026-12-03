import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

/// Rute jalan antara dua titik.
class RouteInfo {
  const RouteInfo({
    required this.points,
    required this.distanceMeters,
    required this.duration,
  });

  /// Titik-titik sepanjang jalan, dari awal sampai akhir.
  final List<LatLng> points;
  final double distanceMeters;

  /// Perkiraan waktu tempuh menurut server routing (profil mobil).
  final Duration duration;
}

/// Rute mengikuti jalan lewat OSRM (berbasis data OpenStreetMap).
///
/// Server demo publik `router.project-osrm.org` gratis tanpa API key, tetapi
/// hanya untuk prototipe: tanpa jaminan layanan, dan profilnya mobil (bukan
/// motor). Untuk rilis, jalankan OSRM sendiri atau pakai penyedia berbayar;
/// cukup ganti isi [route].
/// Lihat https://github.com/Project-OSRM/osrm-backend/wiki/Demo-server
class RoutingService {
  RoutingService({http.Client? client}) : _client = client ?? http.Client();

  static final RoutingService instance = RoutingService();

  static const String host = 'router.project-osrm.org';
  static const Duration timeout = Duration(seconds: 8);
  static const String userAgent = 'MOJEK-student-prototype/0.2 (com.mojek.app)';
  static const int _maxCache = 50;

  final http.Client _client;
  final Map<String, RouteInfo> _cache = {};

  String _key(LatLng from, LatLng to) =>
      '${from.latitude.toStringAsFixed(5)},${from.longitude.toStringAsFixed(5)}'
      '>${to.latitude.toStringAsFixed(5)},${to.longitude.toStringAsFixed(5)}';

  /// Mengembalikan rute, atau null bila gagal (offline, server bermasalah,
  /// atau tidak ada jalan). Pemanggil sebaiknya kembali ke garis lurus.
  Future<RouteInfo?> route(LatLng from, LatLng to) async {
    final key = _key(from, to);
    final cached = _cache[key];
    if (cached != null) return cached;

    try {
      // OSRM memakai urutan longitude,latitude.
      final coordinates = '${from.longitude},${from.latitude};'
          '${to.longitude},${to.latitude}';

      final response = await _client
          .get(
            Uri.https(host, '/route/v1/driving/$coordinates', {
              'overview': 'full',
              'geometries': 'geojson',
            }),
            headers: {'User-Agent': userAgent, 'Accept': 'application/json'},
          )
          .timeout(timeout);

      if (response.statusCode != 200) return null;

      final data = jsonDecode(response.body);
      if (data is! Map || data['code'] != 'Ok') return null;

      final routes = data['routes'];
      if (routes is! List || routes.isEmpty) return null;

      final first = routes.first;
      if (first is! Map) return null;

      final geometry = first['geometry'];
      final raw = geometry is Map ? geometry['coordinates'] : null;
      if (raw is! List) return null;

      final points = <LatLng>[];
      for (final item in raw) {
        if (item is List &&
            item.length >= 2 &&
            item[0] is num &&
            item[1] is num) {
          points.add(
            LatLng((item[1] as num).toDouble(), (item[0] as num).toDouble()),
          );
        }
      }

      if (points.length < 2) return null;

      final info = RouteInfo(
        points: points,
        distanceMeters: ((first['distance'] as num?) ?? 0).toDouble(),
        duration: Duration(seconds: ((first['duration'] as num?) ?? 0).round()),
      );

      if (_cache.length >= _maxCache) _cache.clear();
      _cache[key] = info;
      return info;
    } catch (_) {
      return null;
    }
  }
}