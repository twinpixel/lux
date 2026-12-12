import 'package:flutter_test/flutter_test.dart';
import 'package:lux/codec/packet.dart';
import 'package:lux/link/transmitter.dart';

void main() {
  group('Transmitter', () {
    test('send of empty text does not start the torch', () async {
      final harness = _Harness();
      await harness.transmitter.send('');
      expect(harness.torch.calls.where((call) => call.$1 == 'start'), isEmpty);
      expect(harness.torch.calls, isEmpty);
    });

    test('send A starts, sets each repeated chip, then stops', () async {
      final harness = _Harness();
      await harness.transmitter.send('A');
      final chips = Packet.encodeRepeated('A');
      expect(harness.torch.calls.map((call) => call.$1).toList(), [
        'start',
        ...List<String>.filled(chips.length, 'set'),
        'stop',
      ]);
      expect(
        harness.torch.calls
            .where((call) => call.$1 == 'set')
            .map((call) => call.$2)
            .toList(),
        chips.map((chip) => chip == 1).toList(),
      );
      expect(
        harness.torch.calls.where((call) => call.$1 == 'start'),
        hasLength(1),
      );
      expect(
        harness.torch.calls.where((call) => call.$1 == 'stop'),
        hasLength(1),
      );
    });

    test('each set happens at chip index times chipDuration', () async {
      final harness = _Harness();
      await harness.transmitter.send('A');
      final chips = Packet.encodeRepeated('A');
      expect(harness.torch.setTimes, [
        for (var i = 0; i < chips.length; i++) Packet.chipDuration * i,
      ]);
    });
  });
}

class _Harness {
  _Harness() {
    torch = _FakeTorch(() => elapsed);
    transmitter = Transmitter(
      torch: torch,
      delay: (wait) async {
        elapsed += wait;
      },
      elapsed: () => elapsed,
    );
  }

  Duration elapsed = Duration.zero;
  late final _FakeTorch torch;
  late final Transmitter transmitter;
}

class _FakeTorch implements Torch {
  _FakeTorch(this.elapsed);

  final Duration Function() elapsed;
  final calls = <(String, bool?)>[];
  final setTimes = <Duration>[];

  @override
  Future<void> start() async {
    calls.add(('start', null));
  }

  @override
  Future<void> set(bool on) async {
    setTimes.add(elapsed());
    calls.add(('set', on));
  }

  @override
  Future<void> stop() async {
    calls.add(('stop', null));
  }
}
