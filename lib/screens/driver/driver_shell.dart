import 'package:flutter/material.dart';

import '../../services/auth_service.dart';
import '../../services/ride_order_service.dart';
import '../common/notification_bell.dart';
import '../common/profile_tab.dart';
import 'driver_home_tab.dart';
import 'earnings_tab.dart';
import 'incoming_orders_tab.dart';

/// Kerangka driver: satu Scaffold dengan empat tab.
class DriverShell extends StatefulWidget {
  const DriverShell({super.key});

  @override
  State<DriverShell> createState() => _DriverShellState();
}

class _DriverShellState extends State<DriverShell> {
  static const List<String> _titles = [
    'Beranda Driver',
    'Pesanan Masuk',
    'Pendapatan',
    'Profil',
  ];

  int _index = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _titles[_index],
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: const [NotificationBell(), SizedBox(width: 4)],
      ),
      body: SafeArea(
        child: IndexedStack(
          index: _index,
          children: [
            DriverHomeTab(onOpenOrders: () => setState(() => _index = 1)),
            const IncomingOrdersTab(),
            const EarningsTab(),
            const ProfileTab(),
          ],
        ),
      ),
      bottomNavigationBar: ListenableBuilder(
        listenable: RideOrderService.instance,
        builder: (context, _) {
          final id = AuthService.instance.currentUserId;
          final incoming =
              id == null ? 0 : RideOrderService.instance.incomingFor(id).length;

          return NavigationBar(
            selectedIndex: _index,
            onDestinationSelected: (value) => setState(() => _index = value),
            destinations: [
              const NavigationDestination(
                icon: Icon(Icons.home_outlined),
                selectedIcon: Icon(Icons.home),
                label: 'Beranda',
              ),
              NavigationDestination(
                icon: Badge(
                  isLabelVisible: incoming > 0,
                  label: Text('$incoming'),
                  child: const Icon(Icons.assignment_outlined),
                ),
                selectedIcon: const Icon(Icons.assignment),
                label: 'Pesanan',
              ),
              const NavigationDestination(
                icon: Icon(Icons.payments_outlined),
                selectedIcon: Icon(Icons.payments),
                label: 'Pendapatan',
              ),
              const NavigationDestination(
                icon: Icon(Icons.person_outline),
                selectedIcon: Icon(Icons.person),
                label: 'Profil',
              ),
            ],
          );
        },
      ),
    );
  }
}
