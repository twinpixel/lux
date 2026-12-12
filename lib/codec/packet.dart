import 'alphabet.dart';
import 'crc16.dart';

/// One optical packet: gap, preamble, length, letters, CRC, stop.
class Packet {
  static const chipDuration = Duration(milliseconds: 80);
  static const repeats = 4;
  static const gapChips = 12;

  static const _preamble = <int>[1, 0, 1, 0, 1, 0, 1, 0];

  /// One packet of chips (ints 0 or 1), or empty list if normalize(rawText)
  /// is empty.
  static List<int> encode(String rawText) {
    final text = Alphabet.normalize(rawText);
    if (text.isEmpty) return const [];

    final values = <int>[text.length];
    for (final unit in text.codeUnits) {
      values.add(Alphabet.valueOf(String.fromCharCode(unit))!);
    }

    final chips = <int>[...List.filled(gapChips, 0), ..._preamble];
    for (final value in values) {
      chips.addAll(Alphabet.encodeSymbol(value));
    }
    final crc = Crc16.compute(values);
    for (var shift = 15; shift >= 0; shift--) {
      chips.add((crc >> shift) & 1);
    }
    chips.add(1);
    return chips;
  }

  /// repeats copies of encode concatenated. Empty if encode is empty.
  static List<int> encodeRepeated(String rawText) {
    final once = encode(rawText);
    if (once.isEmpty) return const [];
    return [for (var copy = 0; copy < repeats; copy++) ...once];
  }

  /// Find valid packets in a chip stream and return their texts.
  static List<String> decode(List<int> chips) {
    final texts = <String>[];
    String? previousText;
    int? previousStop;
    var i = 0;
    while (i + 16 <= chips.length) {
      if (!_isSync(chips, i)) {
        i++;
        continue;
      }
      final packet = _parse(chips, i + 16);
      if (packet == null) {
        i++;
        continue;
      }
      final text = packet.$1;
      final preamble = i + 8;
      if (!_sameBurst(chips, previousText, previousStop, text, preamble)) {
        texts.add(text);
      }
      previousText = text;
      previousStop = packet.$2 - 1;
      i = packet.$2;
    }
    return texts;
  }

  /// Same text separated from the previous stop by a run of at most
  /// [gapChips] zeros. A longer run, or any non-zero chip, is a new message.
  static bool _sameBurst(
    List<int> chips,
    String? previousText,
    int? previousStop,
    String text,
    int preamble,
  ) {
    if (previousText == null || previousStop == null || previousText != text) {
      return false;
    }
    final start = previousStop + 1;
    if (start > preamble || preamble - start > gapChips) return false;
    for (var j = start; j < preamble; j++) {
      if (chips[j] != 0) return false;
    }
    return true;
  }

  static bool _isSync(List<int> chips, int i) {
    for (var z = 0; z < 8; z++) {
      if (chips[i + z] != 0) return false;
    }
    for (var p = 0; p < _preamble.length; p++) {
      if (chips[i + 8 + p] != _preamble[p]) return false;
    }
    return true;
  }

  /// Reads length, characters, 16 CRC chips, and the stop chip.
  /// Returns the text and the index just after the stop chip.
  static (String, int)? _parse(List<int> chips, int offset) {
    final length = _readFiveBits(chips, offset);
    if (length == null || length < 1 || length > Alphabet.maxLength) {
      return null;
    }
    var cursor = offset + 6;
    final text = StringBuffer();
    final values = <int>[length];
    for (var n = 0; n < length; n++) {
      if (cursor + 6 > chips.length) return null;
      final value = Alphabet.decodeSymbol(chips.sublist(cursor, cursor + 6));
      if (value == null) return null;
      text.write(Alphabet.charOf(value));
      values.add(value);
      cursor += 6;
    }
    if (cursor + 17 > chips.length) return null;
    var crc = 0;
    for (var bit = 0; bit < 16; bit++) {
      final chip = chips[cursor + bit];
      if (chip != 0 && chip != 1) return null;
      crc = (crc << 1) | chip;
    }
    if (crc != Crc16.compute(values)) return null;
    if (chips[cursor + 16] != 1) return null;
    return (text.toString(), cursor + 17);
  }

  static int? _readFiveBits(List<int> chips, int offset) {
    if (offset + 6 > chips.length || chips[offset] != 1) return null;
    var value = 0;
    for (var bit = 0; bit < 5; bit++) {
      final chip = chips[offset + 1 + bit];
      if (chip != 0 && chip != 1) return null;
      value = (value << 1) | chip;
    }
    return value;
  }
}
