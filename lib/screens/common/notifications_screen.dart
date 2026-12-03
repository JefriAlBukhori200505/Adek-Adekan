import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../services/auth_service.dart';
import '../../services/notification_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/empty_state.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  /// Notifikasi yang belum dibaca saat layar dibuka (untuk disorot).
  late final Set<String> _unreadIds;

  String? get _userId => AuthService.instance.currentUserId;

  @override
  void initState() {
    super.initState();

    final userId = _userId;
    final service = NotificationService.instance;

    _unreadIds = userId == null
        ? <String>{}
        : service
            .forUser(userId)
            .where((item) => !item.isRead)
            .map((item) => item.id)
            .toSet();

    if (userId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        service.markAllRead(userId);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final userId = _userId;

    return Scaffold(
      appBar: AppBar(title: const Text('Notifikasi')),
      body: userId == null
          ? const SizedBox.shrink()
          : ListenableBuilder(
              listenable: NotificationService.instance,
              builder: (context, _) {
                final items = NotificationService.instance.forUser(userId);

                if (items.isEmpty) {
                  return const EmptyState(
                    icon: Icons.notifications_none_rounded,
                    title: 'Belum ada notifikasi',
                    message:
                        'Pembaruan pesanan dan pesan dari driver atau '
                        'penumpang akan muncul di sini.',
                  );
                }

                return ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final item = items[index];
                    final highlighted = _unreadIds.contains(item.id);

                    return Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: highlighted
                            ? AppTheme.tintSurfaceColor
                            : AppTheme.surfaceColor,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: highlighted
                              ? AppTheme.tintColor
                              : AppTheme.borderColor,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  item.title,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              Text(
                                formatDateTime(item.createdAt),
                                style: const TextStyle(
                                  fontSize: 10,
                                  color: AppTheme.secondaryTextColor,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            item.body,
                            style: const TextStyle(
                              fontSize: 13,
                              height: 1.4,
                              color: AppTheme.secondaryTextColor,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
    );
  }
}
