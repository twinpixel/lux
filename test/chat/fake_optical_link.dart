import 'dart:async';

import 'package:lux/link/optical_link.dart';

/// Test double whose [send] stays pending until the test completes it.
class FakeOpticalLink implements OpticalLink {
  FakeOpticalLink({this.cameraAvailable = true});

  bool cameraAvailable;
  final _incoming = StreamController<String>.broadcast(sync: true);
  final List<StreamController<bool>> _cameraListeners = [];
  final List<String> sendCalls = [];
  final List<Completer<void>> pendingSends = [];
  var stopCount = 0;

  void emitIncoming(String text) => _incoming.add(text);

  void setCameraAvailable(bool value) {
    cameraAvailable = value;
    for (final listener in List<StreamController<bool>>.of(_cameraListeners)) {
      if (!listener.isClosed) listener.add(value);
    }
  }

  @override
  Stream<String> get incoming => _incoming.stream;

  /// First event is the current availability, then later changes.
  @override
  Stream<bool> get cameraAvailability => _CameraAvailability(this);

  @override
  Future<void> start() async {}

  @override
  Future<void> stop() async {
    stopCount++;
  }

  @override
  Future<void> send(String text) {
    sendCalls.add(text);
    final completer = Completer<void>();
    pendingSends.add(completer);
    return completer.future;
  }
}

/// Emits the current camera flag synchronously on listen, then later updates.
class _CameraAvailability extends Stream<bool> {
  _CameraAvailability(this._link);

  final FakeOpticalLink _link;

  @override
  StreamSubscription<bool> listen(
    void Function(bool event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    late StreamController<bool> controller;
    controller = StreamController<bool>(
      sync: true,
      onCancel: () {
        _link._cameraListeners.remove(controller);
      },
    );
    final subscription = controller.stream.listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError ?? false,
    );
    _link._cameraListeners.add(controller);
    controller.add(_link.cameraAvailable);
    return subscription;
  }
}
