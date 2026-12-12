import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:lux/codec/alphabet.dart';
import 'package:lux/link/optical_link.dart';

import 'message.dart';

enum ChatStatus { listening, sending, cameraUnavailable }

class ChatController extends ChangeNotifier {
  ChatController(this.link);

  final OpticalLink link;

  final List<ChatMessage> _messages = [];
  List<ChatMessage> get messages => List.unmodifiable(_messages);

  ChatStatus _status = ChatStatus.listening;
  ChatStatus get status => _status;

  bool get canSend => _status == ChatStatus.listening;

  bool _cameraAvailable = true;
  var _sendInProgress = false;
  var _disposed = false;

  StreamSubscription<String>? _incomingSub;
  StreamSubscription<bool>? _cameraSub;

  Future<void> start() async {
    await link.start();
    if (_disposed) return;
    _incomingSub = link.incoming.listen(_onIncoming);
    _cameraSub = link.cameraAvailability.listen(_onCamera);
  }

  void _onIncoming(String text) {
    if (_disposed) return;
    _messages.add(ChatMessage(text: text, outgoing: false));
    notifyListeners();
  }

  void _onCamera(bool available) {
    if (_disposed) return;
    _cameraAvailable = available;
    if (_sendInProgress) return;
    final next = available
        ? ChatStatus.listening
        : ChatStatus.cameraUnavailable;
    _status = next;
    notifyListeners();
  }

  Future<void> send(String raw) async {
    final text = Alphabet.normalize(raw);
    if (text.isEmpty) return;
    if (status != ChatStatus.listening) return;

    _messages.add(ChatMessage(text: text, outgoing: true));
    _sendInProgress = true;
    _status = ChatStatus.sending;
    notifyListeners();
    try {
      await link.send(text);
    } finally {
      _sendInProgress = false;
      if (!_disposed) {
        _status = _cameraAvailable
            ? ChatStatus.listening
            : ChatStatus.cameraUnavailable;
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    final incoming = _incomingSub;
    final camera = _cameraSub;
    if (incoming != null) unawaited(incoming.cancel());
    if (camera != null) unawaited(camera.cancel());
    unawaited(link.stop());
    super.dispose();
  }
}
