import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:mojek_frontend/models/enums.dart';
import 'package:mojek_frontend/models/place.dart';
import 'package:mojek_frontend/models/ride_order.dart';
import 'package:mojek_frontend/models/user_profile.dart';
import 'package:mojek_frontend/services/ride_order_service.dart';

void main() {
  late FakeFirebaseFirestore firestore;
  late RideOrderService service;

  final pickup = Place(name: 'Gerbang', position: LatLng(-6.2000, 106.8166));
  final destination = Place(name: 'Kos', position: LatLng(-6.2100, 106.8266));

  const passenger = UserProfile(
    id: 'p1',
    role: UserRole.passenger,
    email: 'budi@mail.com',
    name: 'Budi',
    studentId: '2105181001',
  );
  const passenger2 = UserProfile(
    id: 'p2',
    role: UserRole.passenger,
    email: 'sari@mail.com',
    name: 'Sari',
  );
  const driver = UserProfile(
    id: 'd1',
    role: UserRole.driver,
    email: 'andi@mail.com',
    name: 'Andi',
    phone: '081234567890',
    vehicleModel: 'Honda Beat',
    vehiclePlate: 'BK 1234 AB',
    isOnline: true,
  );

  setUp(() {
    firestore = FakeFirebaseFirestore();
    service = RideOrderService.forTesting(firestore: firestore);
  });

  RideOrder? create(UserProfile who, {ServiceType? type}) {
    final result = service.createOrder(
      passenger: who,
      pickup: pickup,
      destination: destination,
      service: type ?? ServiceType.regular,
      payment: PaymentMethod.cash,
    );
    return result.order;
  }

  test('membuat pesanan dengan tarif dan diskon mahasiswa', () {
    final order = create(passenger)!;

    expect(order.status, RideStatus.waiting);
    expect(order.discount, greaterThan(0));
    expect(order.fare, order.grossFare - order.discount);
  });

  test('menolak pesanan jarak terlalu dekat', () {
    final result = service.createOrder(
      passenger: passenger,
      pickup: pickup,
      destination: pickup,
      service: ServiceType.regular,
      payment: PaymentMethod.cash,
    );

    expect(result.order, isNull);
    expect(result.error, isNotNull);
  });

  test('menolak pesanan kedua selama masih ada pesanan aktif', () {
    expect(create(passenger), isNotNull);
    expect(create(passenger), isNull);
  });

  test('alur lengkap sampai selesai lalu rating satu kali', () {
    final order = create(passenger)!;

    expect(service.acceptOrder(order.id, driver), isNull);
    expect(service.advance(order.id, driver.id), isNull);
    expect(service.advance(order.id, driver.id), isNull);
    expect(service.advance(order.id, driver.id), isNull);

    final done = service.findById(order.id)!;
    expect(done.status, RideStatus.completed);
    expect(done.completedAt, isNotNull);
    expect(service.advance(order.id, driver.id), isNotNull);

    expect(service.rateOrder(order.id, passenger.id, 5, review: 'Ramah'), isNull);
    expect(service.rateOrder(order.id, passenger.id, 4), isNotNull);
    expect(service.ratingOfDriver(driver.id).average, 5);
  });

  test('driver offline atau data belum lengkap tidak bisa menerima', () {
    final order = create(passenger)!;

    expect(service.acceptOrder(order.id, driver.copyWith(isOnline: false)),
        isNotNull);
    expect(service.acceptOrder(order.id, driver.copyWith(vehiclePlate: '')),
        isNotNull);
  });

  test('driver lain tidak bisa memajukan status', () {
    final order = create(passenger)!;
    service.acceptOrder(order.id, driver);

    expect(service.advance(order.id, 'd2'), isNotNull);
  });

  test('penumpang bisa batal sebelum dijemput, tidak setelahnya', () {
    final first = create(passenger)!;
    expect(service.cancelByPassenger(first.id, passenger.id, 'Rencana berubah'),
        isNull);
    expect(service.findById(first.id)!.status, RideStatus.cancelled);

    final second = create(passenger)!;
    service.acceptOrder(second.id, driver);
    service.advance(second.id, driver.id);
    service.advance(second.id, driver.id); // sudah dijemput

    expect(service.cancelByPassenger(second.id, passenger.id, 'x'), isNotNull);
  });

  test('driver melepas pesanan: kembali menunggu dan tidak ditawarkan lagi', () {
    final order = create(passenger)!;
    service.acceptOrder(order.id, driver);

    expect(service.releaseByDriver(order.id, driver.id, 'Motor bermasalah'),
        isNull);

    final released = service.findById(order.id)!;
    expect(released.status, RideStatus.waiting);
    expect(released.driverId, isNull);
    expect(service.incomingFor(driver.id), isEmpty);
    expect(service.incomingFor('d2').length, 1);
  });

  test('pesanan Prioritas tampil lebih dulu di daftar driver', () {
    final regular = create(passenger)!;
    final priority = create(passenger2, type: ServiceType.priority)!;

    final ids = service.incomingFor(driver.id).map((o) => o.id).toList();
    expect(ids, [priority.id, regular.id]);
  });

  test('perubahan tertulis ke Firestore dan terbaca instance lain', () async {
    final order = create(passenger)!;
    service.acceptOrder(order.id, driver);
    await service.flushWrites();

    final doc = await firestore.collection('orders').doc(order.id).get();
    expect(doc.data()!['status'], 'accepted');
    expect(doc.data()!['driverId'], driver.id);

    // Perangkat penumpang membaca lewat Firestore.
    final passengerView = RideOrderService.forTesting(firestore: firestore);
    passengerView.start(userId: passenger.id, role: UserRole.passenger);
    await pumpEventQueue();

    expect(passengerView.findById(order.id)?.status, RideStatus.accepted);
    passengerView.stop();
  });

  test('driver hanya melihat pesanan menunggu lewat Firestore', () async {
    final order = create(passenger)!;
    await service.flushWrites();

    final driverView = RideOrderService.forTesting(firestore: firestore);
    driverView.start(userId: driver.id, role: UserRole.driver);
    await pumpEventQueue();

    expect(driverView.incomingFor(driver.id).map((o) => o.id), [order.id]);
    driverView.stop();
  });
}