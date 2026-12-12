import 'dart:async';

import 'package:flutter/services.dart';
import 'package:lux/chat/chat_controller.dart';
import 'package:lux/codec/alphabet.dart';
import 'package:lux/link/optical_link.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

class ChatPage extends StatefulWidget {
  const ChatPage({super.key, required this.link});

  final OpticalLink link;

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  late final ChatController _controller;
  late final TextEditingController _composer;

  @override
  void initState() {
    super.initState();
    _controller = ChatController(widget.link);
    _composer = TextEditingController();
    _controller.addListener(_onController);
    unawaited(_controller.start());
    unawaited(WakelockPlus.enable());
  }

  void _onController() {
    if (!mounted) return;
    setState(() {});
  }

  @override
  void dispose() {
    _controller.removeListener(_onController);
    unawaited(WakelockPlus.disable());
    _controller.dispose();
    _composer.dispose();
    super.dispose();
  }

  String get _statusText => switch (_controller.status) {
    ChatStatus.listening => 'In ascolto',
    ChatStatus.sending => 'Invio\u2026',
    ChatStatus.cameraUnavailable => 'Camera non disponibile',
  };

  void _send() {
    final text = _composer.text;
    _composer.clear();
    _controller.send(text);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Lux')),
      body: Column(
        children: [
          Text(_statusText),
          Expanded(
            child: ListView(
              children: [
                for (final message in _controller.messages)
                  Align(
                    alignment: message.outgoing
                        ? Alignment.centerRight
                        : Alignment.centerLeft,
                    child: Text(message.text),
                  ),
              ],
            ),
          ),
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const ValueKey('composer'),
                  controller: _composer,
                  inputFormatters: const [_AlphabetFormatter()],
                ),
              ),
              IconButton(
                onPressed: _controller.canSend ? _send : null,
                icon: const Icon(Icons.send),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AlphabetFormatter extends TextInputFormatter {
  const _AlphabetFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final normalized = Alphabet.normalize(newValue.text);
    return TextEditingValue(
      text: normalized,
      selection: TextSelection.collapsed(offset: normalized.length),
    );
  }
}
