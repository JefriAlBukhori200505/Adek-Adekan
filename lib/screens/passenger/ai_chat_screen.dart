import 'package:flutter/material.dart';

import '../../services/assistant_service.dart';
import '../../theme/app_theme.dart';

class _Bubble {
  const _Bubble(this.text, {required this.isUser});

  final String text;
  final bool isUser;
}

/// Asisten MOJEK. Saat ini berbasis aturan (lihat [RuleBasedAssistant]);
/// ganti [AssistantService] untuk menyambungkan AI sungguhan lewat server.
class AiChatScreen extends StatefulWidget {
  const AiChatScreen({
    super.key,
    this.assistant = const RuleBasedAssistant(),
  });

  final AssistantService assistant;

  @override
  State<AiChatScreen> createState() => _AiChatScreenState();
}

class _AiChatScreenState extends State<AiChatScreen> {
  static const List<String> _suggestions = [
    'Berapa tarifnya?',
    'Cara membatalkan pesanan',
    'Apa itu diskon mahasiswa?',
    'Keselamatan di perjalanan',
  ];

  final TextEditingController _controller = TextEditingController();
  final ScrollController _scroll = ScrollController();

  final List<_Bubble> _messages = [
    const _Bubble('Halo! Aku asisten MOJEK. Ada yang bisa kubantu?',
        isUser: false),
  ];

  bool _thinking = false;

  @override
  void dispose() {
    _controller.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _send(String raw) async {
    final text = raw.trim();
    if (text.isEmpty || _thinking) return;

    setState(() {
      _messages.add(_Bubble(text, isUser: true));
      _thinking = true;
      _controller.clear();
    });
    _scrollToEnd();

    final reply = await widget.assistant.reply(text);
    if (!mounted) return;

    setState(() {
      _messages.add(_Bubble(reply, isUser: false));
      _thinking = false;
    });
    _scrollToEnd();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Asisten MOJEK')),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView.builder(
                controller: _scroll,
                padding: const EdgeInsets.all(16),
                itemCount: _messages.length + (_thinking ? 1 : 0),
                itemBuilder: (context, index) {
                  if (index >= _messages.length) {
                    return const Align(
                      alignment: Alignment.centerLeft,
                      child: Padding(
                        padding: EdgeInsets.only(bottom: 12),
                        child: Text(
                          'Mengetik…',
                          style: TextStyle(color: AppTheme.secondaryTextColor),
                        ),
                      ),
                    );
                  }

                  final message = _messages[index];

                  return Align(
                    alignment: message.isUser
                        ? Alignment.centerRight
                        : Alignment.centerLeft,
                    child: Container(
                      constraints: BoxConstraints(
                        maxWidth: MediaQuery.sizeOf(context).width * 0.8,
                      ),
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: message.isUser
                            ? AppTheme.primaryColor
                            : AppTheme.surfaceColor,
                        borderRadius: BorderRadius.circular(16),
                        border: message.isUser
                            ? null
                            : Border.all(color: AppTheme.borderColor),
                      ),
                      child: Text(message.text, style: const TextStyle(height: 1.4)),
                    ),
                  );
                },
              ),
            ),
            SizedBox(
              height: 46,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  for (final suggestion in _suggestions)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ActionChip(
                        label: Text(suggestion),
                        onPressed: () => _send(suggestion),
                      ),
                    ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: const BoxDecoration(
                color: AppTheme.surfaceColor,
                border: Border(top: BorderSide(color: AppTheme.borderColor)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      textInputAction: TextInputAction.send,
                      onSubmitted: _send,
                      decoration: const InputDecoration(hintText: 'Tulis pesan...'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    tooltip: 'Kirim',
                    onPressed: () => _send(_controller.text),
                    icon: const Icon(Icons.send_rounded),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
