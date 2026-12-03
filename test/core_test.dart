import 'package:flutter_test/flutter_test.dart';
import 'package:mojek_frontend/core/fare_calculator.dart';
import 'package:mojek_frontend/core/formatters.dart';
import 'package:mojek_frontend/core/validators.dart';
import 'package:mojek_frontend/models/enums.dart';

void main() {
  group('formatRupiah', () {
    test('memberi pemisah ribuan', () {
      expect(formatRupiah(0), 'Rp0');
      expect(formatRupiah(8000), 'Rp8.000');
      expect(formatRupiah(1250000), 'Rp1.250.000');
    });

    test('menangani nilai negatif', () {
      expect(formatRupiah(-8000), '-Rp8.000');
    });
  });

  group('formatDistance', () {
    test('meter dan kilometer', () {
      expect(formatDistance(450), '450 m');
      expect(formatDistance(1500), '1.5 km');
    });
  });

  group('FareCalculator', () {
    test('Reguler 1 km garis lurus', () {
      final quote = FareCalculator.quote(
        straightLineMeters: 1000,
        service: ServiceType.regular,
        studentDiscount: false,
      );

      expect(quote.distanceMeters, 1300);
      expect(quote.grossFare, 8000);
      expect(quote.discount, 0);
      expect(quote.total, 8000);
    });

    test('Prioritas lebih mahal dari Reguler pada jarak sama', () {
      final regular = FareCalculator.quote(
        straightLineMeters: 1000,
        service: ServiceType.regular,
        studentDiscount: false,
      );
      final priority = FareCalculator.quote(
        straightLineMeters: 1000,
        service: ServiceType.priority,
        studentDiscount: false,
      );

      expect(priority.total, greaterThan(regular.total));
      expect(priority.grossFare, 12000);
    });

    test('diskon mahasiswa 10 persen', () {
      final quote = FareCalculator.quote(
        straightLineMeters: 1000,
        service: ServiceType.regular,
        studentDiscount: true,
      );

      expect(quote.discount, 800);
      expect(quote.total, 7200);
    });

    test('tarif tidak pernah di bawah tarif dasar', () {
      final quote = FareCalculator.quote(
        straightLineMeters: 0,
        service: ServiceType.regular,
        studentDiscount: false,
      );

      expect(quote.total, ServiceType.regular.baseFare);
    });
  });

  group('Validators', () {
    test('email', () {
      expect(Validators.email('a@b.co'), isNull);
      expect(Validators.email('bukan-email'), isNotNull);
    });

    test('kata sandi minimal 6 karakter', () {
      expect(Validators.password('123456'), isNull);
      expect(Validators.password('12345'), isNotNull);
    });

    test('nomor HP Indonesia', () {
      expect(Validators.phone('081234567890'), isNull);
      expect(Validators.phone('+62 812-3456-7890'), isNull);
      expect(Validators.phone('12345'), isNotNull);
    });

    test('plat nomor', () {
      expect(Validators.plate('BK 1234 AB'), isNull);
      expect(Validators.plate('bk1234ab'), isNull);
      expect(Validators.plate('1234'), isNotNull);
    });

    test('NIM opsional', () {
      expect(Validators.optionalStudentId(''), isNull);
      expect(Validators.optionalStudentId('2105181001'), isNull);
      expect(Validators.optionalStudentId('abc'), isNotNull);
    });
  });

  group('RideStatus', () {
    test('urutan tahap berikutnya', () {
      expect(RideStatus.accepted.next, RideStatus.driverOnTheWay);
      expect(RideStatus.driverOnTheWay.next, RideStatus.passengerPickedUp);
      expect(RideStatus.passengerPickedUp.next, RideStatus.completed);
      expect(RideStatus.completed.next, isNull);
      expect(RideStatus.waiting.next, isNull);
      expect(RideStatus.cancelled.next, isNull);
    });

    test('enumByName memakai fallback bila tidak dikenal', () {
      expect(enumByName(RideStatus.values, 'completed', RideStatus.waiting),
          RideStatus.completed);
      expect(enumByName(RideStatus.values, 'xyz', RideStatus.waiting),
          RideStatus.waiting);
    });
  });
}
