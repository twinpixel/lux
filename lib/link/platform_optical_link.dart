import 'dart:async';

import 'package:flutter/services.dart';

import 'frame_decoder.dart';
import 'optical_link.dart';
import 'transmitter.dart';

/// Phone camera and torch behind [OpticalLink].
///
/// [incoming] is a single-subscription stream. Listen before frames arrive.
///
/// [cameraAvailability] is a broadcast stream. Each listener first receives
/// the current value, which starts true. A frames-stream error emits false.
/// [start] sets the flag true and emits true before subscribing.
///
/// [send] closes the camera, runs the torch, then subscribes again if
/// [start] is still in effect. If a torch call throws, the camera is
/// subscribed again and the error is rethrown.
///
/// The decoder leaves the latest chip open, so a message is emitted only
/// after a later sample closes that chip.
class PlatformOpticalLink implements OpticalLink {
  /// [torchChannel] defaults to `lux/torch` and [framesChannel] to
  /// `lux/frames`. [delay] defaults to [Future.delayed]. [elapsed] defaults
  /// to a [Stopwatch] that starts at the beginning of each [send].
  PlatformOpticalLink({
    MethodChannel? torchChannel,
    EventChannel? framesChannel,
    this.delay,
    this.elapsed,
  }) : _torchChannel = torchChannel ?? const MethodChannel('lux/torch'),
       _framesChannel = framesChannel ?? const EventChannel('lux/frames');

  final MethodChannel _torchChannel;
  final EventChannel _framesChannel;
  final Future<void> Function(Duration delay)? delay;
  final Duration Function()? elapsed;

  final FrameDecoder _decoder = FrameDecoder();
  final StreamController<String> _incoming = StreamController<String>();
  final List<MultiStreamController<bool>> _availabilityListeners =
      <MultiStreamController<bool>>[];

  bool _cameraOn = true;
  bool _started = false;
  StreamSubscription<dynamic>? _framesSub;

  @override
  Stream<String> get incoming => _incoming.stream;

  @override
  Stream<bool> get cameraAvailability =>
      Stream<bool>.multi((MultiStreamController<bool> controller) {
        _availabilityListeners.add(controller);
        controller.add(_cameraOn);
        controller.onCancel = () {
          _availabilityListeners.remove(controller);
        };
      }, isBroadcast: true);

  @override
  Future<void> start() async {
    if (_started) return;
    _started = true;
    _setCamera(true);
    _listenFrames();
  }

  @override
  Future<void> stop() async {
    _started = false;
    await _cancelFrames();
    await _torchChannel.invokeMethod<void>('stop');
  }

  @override
  Future<void> send(String text) async {
    await _cancelFrames();
    final watch = elapsed == null ? (Stopwatch()..start()) : null;
    try {
      await Transmitter(
        torch: _ChannelTorch(_torchChannel),
        delay: delay ?? ((Duration duration) => Future<void>.delayed(duration)),
        elapsed: watch != null ? () => watch.elapsed : elapsed!,
      ).send(text);
    } finally {
      if (_started) _listenFrames();
    }
  }

  void _listenFrames() {
    _framesSub ??= _framesChannel.receiveBroadcastStream().listen(
      _onFrame,
      onError: (Object _, StackTrace _) {
        _setCamera(false);
      },
    );
  }

  Future<void> _cancelFrames() async {
    final subscription = _framesSub;
    _framesSub = null;
    await subscription?.cancel();
  }

  void _onFrame(Object? event) {
    if (event is! Map) return;
    final t = event['t'];
    final center = event['center'];
    final dark = event['dark'];
    if (t is! int || center is! int || dark is! int) return;
    _decoder.add(t, center, dark);
    for (final message in _decoder.takeMessages()) {
      _incoming.add(message);
    }
  }

  void _setCamera(bool available) {
    _cameraOn = available;
    for (final controller in List<MultiStreamController<bool>>.of(
      _availabilityListeners,
    )) {
      if (!controller.isClosed) controller.add(available);
    }
  }
}

class _ChannelTorch implements Torch {
  _ChannelTorch(this._channel);

  final MethodChannel _channel;

  @override
  Future<void> start() => _channel.invokeMethod<void>('start');

  @override
  Future<void> set(bool on) =>
      _channel.invokeMethod<void>('set', <String, bool>{'on': on});

  @override
  Future<void> stop() => _channel.invokeMethod<void>('stop');
}
