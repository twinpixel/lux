import 'package:lux/codec/packet.dart';

/// Hardware torch driven one chip at a time.
abstract class Torch {
  Future<void> start();
  Future<void> set(bool on);
  Future<void> stop();
}

/// Flashes [Torch] from [Packet.encodeRepeated].
///
/// Chip i is due at `i * Packet.chipDuration` on the elapsed clock. The
/// wait is that target minus the current elapsed time, so a late chip is
/// not followed by another full chip delay.
class Transmitter {
  Transmitter({
    required this.torch,
    required this.delay,
    required this.elapsed,
  });

  final Torch torch;
  final Future<void> Function(Duration) delay;
  final Duration Function() elapsed;

  Future<void> send(String text) async {
    final chips = Packet.encodeRepeated(text);
    if (chips.isEmpty) return;
    await torch.start();
    for (var i = 0; i < chips.length; i++) {
      final wait = Packet.chipDuration * i - elapsed();
      if (wait > Duration.zero) await delay(wait);
      await torch.set(chips[i] == 1);
    }
    await torch.stop();
  }
}
