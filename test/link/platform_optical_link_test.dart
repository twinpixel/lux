import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lux/codec/packet.dart';
import 'package:lux/link/platform_optical_link.dart';

import 'chip_samples.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<String> log;
  late List<MethodCall> torchCalls;
  late MockStreamHandlerEventSink framesSink;
  late Duration elapsed;
  late PlatformOpticalLink link;

  setUp(() {
    log = <String>[];
    torchCalls = <MethodCall>[];
    elapsed = Duration.zero;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(const MethodChannel('lux/torch'), (
      call,
    ) async {
      log.add('torch.${call.method}');
      torchCalls.add(call);
      return null;
    });
    messenger.setMockStreamHandler(
      const EventChannel('lux/frames'),
      MockStreamHandler.inline(
        onListen: (Object? arguments, MockStreamHandlerEventSink events) {
          log.add('frames.listen');
          framesSink = events;
        },
        onCancel: (Object? arguments) {
          log.add('frames.cancel');
        },
      ),
    );
    link = PlatformOpticalLink(
      delay: (Duration wait) async {
        elapsed += wait;
      },
      elapsed: () => elapsed,
    );
  });

  test('start listens and incoming emits A', () async {
    final messages = <String>[];
    link.incoming.listen(messages.add);
    await link.start();
    expect(log, ['frames.listen']);
    await pushFrames(framesSink, Packet.encode('A'));
    expect(messages, ['A']);
  });

  test('send cancels frames, drives the torch, then listens again', () async {
    link.incoming.listen((String _) {});
    await link.start();
    log.clear();
    torchCalls.clear();
    await link.send('A');
    final chips = Packet.encodeRepeated('A');
    expect(log, <String>[
      'frames.cancel',
      'torch.start',
      ...List<String>.filled(chips.length, 'torch.set'),
      'torch.stop',
      'frames.listen',
    ]);
    expect(
      torchCalls
          .where((MethodCall call) => call.method == 'set')
          .map((MethodCall call) => (call.arguments as Map)['on'])
          .toList(),
      chips.map((int chip) => chip == 1).toList(),
    );
  });

  test(
    'a frames error sets the next cameraAvailability event to false',
    () async {
      final availability = <bool>[];
      link.cameraAvailability.listen(availability.add);
      await link.start();
      await Future<void>.delayed(Duration.zero);
      expect(availability, isNotEmpty);
      expect(availability.last, isTrue);
      final before = availability.length;
      framesSink.error(code: 'permission');
      await Future<void>.delayed(Duration.zero);
      expect(availability.sublist(before), <bool>[false]);
    },
  );
}

Future<void> pushFrames(
  MockStreamHandlerEventSink sink,
  List<int> chips,
) async {
  final samples = expandChips(chips);
  for (final sample in <OpticalSample>[...samples, flushSample(samples)]) {
    sink.success(<String, int>{
      't': sample.tMicros,
      'center': sample.center,
      'dark': sample.dark,
    });
  }
  await Future<void>.delayed(Duration.zero);
}
