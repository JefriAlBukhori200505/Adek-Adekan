import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../services/auth_service.dart';
import '../../services/chat_service.dart';
import '../../services/ride_order_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/dialogs.dart';

/// Chat penumpang–driver untuk satu pesanan.
class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.orderId});

  final String orderId;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _send() {
    final me = AuthService.instance.currentProfile;
    final order = RideOrderService.instance.findById(widget.orderId);
    if (me == null || order == null) return;

    final error = ChatService.instance.send(
      order: order,
      sender: me,
      text: _controller.text,
    );

    if (error != null) {
      showSnack(context, error, error: true);
      return;
    }

    _controller.clear();
  }

  @override
  Widget build(BuildContext context) {
    final me = AuthService.instance.currentProfile;

    return ListenableBuilder(
      listenable: Listenable.merge([
        ChatService.instance,
        RideOrderService.instance,
      ]),
      builder: (context, _) {
        final order = RideOrderService.instance.findById(widget.orderId);

        if (order == null || me == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Chat')),
            body: const Center(child: Text('Pesanan tidak ditemukan.')),
          );
        }

        final otherName = me.id == order.passengerId
            ? (order.driverName ?? 'Driver')
            : order.passengerName;
        final messages = ChatService.instance.messagesFor(order.id);
        final canSend = order.status.isActive;

        return Scaffold(
          appBar: AppBar(title: Text(otherName)),
          body: SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: messages.isEmpty
                      ? const Center(
                          child: Text(
                            'Belum ada pesan. Sapa dulu!',
                            style:
                                TextStyle(color: AppTheme.secondaryTextColor),
                          ),
                        )
                      : ListView.builder(
                          reverse: true,
                          padding: const EdgeInsets.all(16),
                          itemCount: messages.length,
                          itemBuilder: (context, index) {
                            final message = messages[messages.length - 1 - index];
                            final mine = message.senderId == me.id;

                            return Align(
                              alignment: mine
                                  ? Alignment.centerRight
                                  : Alignment.centerLeft,
                              child: Container(
                                constraints: BoxConstraints(
                                  maxWidth:
                                      MediaQuery.sizeOf(context).width * 0.78,
                                ),
                                margin: const EdgeInsets.only(bottom: 10),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: mine
                                      ? AppTheme.primaryColor
                                      : AppTheme.surfaceColor,
                                  borderRadius: BorderRadius.circular(16),
                                  border: mine
                                      ? null
                                      : Border.all(color: AppTheme.borderColor),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(message.text),
                                    const SizedBox(height: 3),
                                    Text(
                                      formatTime(message.sentAt),
                                      style: TextStyle(
                                        fontSize: 10,
                                        color: AppTheme.textColor
                                            .withValues(alpha: 0.6),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),
                if (!canSend)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    color: AppTheme.surfaceColor,
                    child: const Text(
                      'Chat ditutup karena perjalanan sudah berakhir.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        color: AppTheme.secondaryTextColor,
                      ),
                    ),
                  )
                else
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: const BoxDecoration(
                      color: AppTheme.surfaceColor,
                      border:
                          Border(top: BorderSide(color: AppTheme.borderColor)),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _controller,
                            textInputAction: TextInputAction.send,
                            maxLength: ChatService.maxLength,
                            onSubmitted: (_) => _send(),
                            decoration: const InputDecoration(
                              hintText: 'Tulis pesan...',
                              counterText: '',
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton.filled(
                          tooltip: 'Kirim',
                          onPressed: _send,
                          icon: const Icon(Icons.send_rounded),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
