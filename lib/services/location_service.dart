import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

/// Pembungkus GPS dengan pesan galat yang ramah pengguna.
class LocationService {
  LocationService._();

  static Future<({LatLng? position, String? error})> currentPosition() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        return (position: null, error: 'Layanan lokasi (GPS) belum aktif.');
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied) {
        return (position: null, error: 'Izin lokasi ditolak.');
      }
      if (permission == LocationPermission.deniedForever) {
        return (
          position: null,
          error: 'Izin lokasi diblokir. Aktifkan lewat pengaturan perangkat.',
        );
      }

      final result = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 10),
        ),
      );

      return (
        position: LatLng(result.latitude, result.longitude),
        error: null,
      );
    } catch (_) {
      return (position: null, error: 'Tidak dapat membaca lokasimu.');
    }
  }
}
