import 'package:flutter/material.dart';

import '../common/notification_bell.dart';
import '../common/profile_tab.dart';
import 'ai_chat_screen.dart';
import 'history_tab.dart';
import 'passenger_home_tab.dart';

/// Kerangka penumpang: satu Scaffold dengan tiga tab (tanpa AppBar ganda).
class PassengerShell extends StatefulWidget {
  const PassengerShell({super.key});

  @override
  State<PassengerShell> createState() => _PassengerShellState();
}

class _PassengerShellState extends State<PassengerShell> {
  static const List<String> _titles = ['MOJEK', 'Riwayat', 'Profil'];

  int _index = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _titles[_index],
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            tooltip: 'Bantuan AI',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(builder: (_) => const AiChatScreen()),
            ),
            icon: const Icon(Icons.smart_toy_outlined),
          ),
          const NotificationBell(),
          const SizedBox(width: 4),
        ],
      ),
      body: SafeArea(
        child: IndexedStack(
          index: _index,
          children: [
            PassengerHomeTab(onOpenHistory: () => setState(() => _index = 1)),
            const HistoryTab(),
            const ProfileTab(),
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (value) => setState(() => _index = value),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Beranda',
          ),
          NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined),
            selectedIcon: Icon(Icons.receipt_long),
            label: 'Riwayat',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: 'Profil',
          ),
        ],
      ),
    );
  }
}
