import 'package:lux/codec/packet.dart';

/// Turns camera samples into optical chips and decoded texts.
///
/// A sample is on when `center * 10 > dark * 18` (center brighter than
/// 1.8 times dark). The first sample's timestamp is the origin. Chip `i`
/// covers `[origin + i * chipDuration, origin + (i + 1) * chipDuration)`.
/// A sample in a later chip closes every chip before it. A closed chip is
/// 1 when its on samples outvote its off samples, and 0 on a tie or when
/// the chip was skipped because time jumped.
///
/// The chip that contains the latest sample stays open and is not emitted.
/// Pass a later sample to flush it. A dark sample one chip duration after
/// the last data sample is enough. That flush sample stays in the new bin.
class FrameDecoder {
  FrameDecoder({Duration? chipDuration})
    : _chipMicros = (chipDuration ?? Packet.chipDuration).inMicroseconds;

  final int _chipMicros;
  int? _origin;
  int _openChip = 0;
  int _on = 0;
  int _off = 0;
  final List<int> _chips = <int>[];
  final List<String> _pending = <String>[];
  int _queued = 0;

  /// [tMicros] is the sample time in microseconds.
  void add(int tMicros, int center, int dark) {
    final on = center * 10 > dark * 18;
    if (_origin == null) {
      _origin = tMicros;
      _openChip = 0;
      _tally(on);
      return;
    }
    final delta = tMicros - _origin!;
    if (delta < 0) return;
    final chip = delta ~/ _chipMicros;
    if (chip < _openChip) return;
    if (chip == _openChip) {
      _tally(on);
      return;
    }
    _closeUntil(chip);
    _openChip = chip;
    _on = 0;
    _off = 0;
    _tally(on);
  }

  void _tally(bool on) {
    if (on) {
      _on++;
    } else {
      _off++;
    }
  }

  void _closeUntil(int newChip) {
    final closed = <int>[];
    for (var i = _openChip; i < newChip; i++) {
      final bit = i == _openChip && _on > _off ? 1 : 0;
      closed.add(bit);
    }
    _chips.addAll(closed);
    _on = 0;
    _off = 0;
    final decoded = Packet.decode(_chips);
    if (decoded.length > _queued) {
      _pending.addAll(decoded.sublist(_queued));
      _queued = decoded.length;
    }
  }

  /// Messages newly decoded since the previous takeMessages call.
  List<String> takeMessages() {
    final messages = List<String>.of(_pending);
    _pending.clear();
    return messages;
  }
}
