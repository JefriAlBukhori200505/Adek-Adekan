import 'package:latlong2/latlong.dart';

import 'geo.dart';

/// Lintasan berupa deretan titik (mis. rute jalan) yang bisa dilalui
/// berdasarkan fraksi jarak 0..1.
///
/// Dipakai simulator agar titik driver bergerak menyusuri jalan, bukan garis
/// lurus. Untuk garis lurus cukup buat dengan dua titik.
class RoutePath {
  RoutePath(List<LatLng> points)
      : assert(points.length >= 2, 'Lintasan butuh minimal 2 titik'),
        points = List<LatLng>.unmodifiable(points),
        _cumulative = _cumulativeOf(points);

  final List<LatLng> points;

  /// Jarak kumulatif (meter) dari titik pertama ke tiap titik.
  final List<double> _cumulative;

  static List<double> _cumulativeOf(List<LatLng> points) {
    final result = <double>[0];
    for (var i = 1; i < points.length; i++) {
      result.add(result.last + distanceMeters(points[i - 1], points[i]));
    }
    return result;
  }

  /// Panjang total lintasan (meter).
  double get length => _cumulative.last;

  double _clamp(double t) => t.clamp(0.0, 1.0).toDouble();

  /// Posisi pada fraksi [t] (0 = awal, 1 = akhir) menurut jarak tempuh.
  LatLng at(double t) {
    if (length == 0) return points.first;
    return _atDistance(length * _clamp(t));
  }

  LatLng _atDistance(double target) {
    var i = 1;
    while (i < _cumulative.length - 1 && _cumulative[i] < target) {
      i++;
    }

    final segmentStart = _cumulative[i - 1];
    final segmentLength = _cumulative[i] - segmentStart;
    if (segmentLength == 0) return points[i];

    final fraction = ((target - segmentStart) / segmentLength).clamp(0.0, 1.0);
    return lerpLatLng(points[i - 1], points[i], fraction.toDouble());
  }

  /// Sisa jarak (meter) dari fraksi [t] sampai akhir.
  double remainingMeters(double t) => length * (1 - _clamp(t));

  /// Sisa lintasan dari posisi pada fraksi [t] sampai akhir
  /// (selalu minimal 2 titik, siap digambar sebagai garis).
  List<LatLng> remainingFrom(double t) {
    final target = length * _clamp(t);
    final rest = <LatLng>[_atDistance(target)];

    for (var i = 1; i < points.length; i++) {
      if (_cumulative[i] > target) rest.add(points[i]);
    }

    if (rest.length < 2) rest.add(points.last);
    return rest;
  }
}