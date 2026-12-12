import 'package:flutter_test/flutter_test.dart';
import 'package:lux/codec/packet.dart';

void main() {
  group('Packet.encode', () {
    test('exposes chip timing, repeats, and gap', () {
      expect(Packet.chipDuration, const Duration(milliseconds: 80));
      expect(Packet.repeats, 4);
      expect(Packet.gapChips, 12);
    });

    test('encode CIAO is the 67-chip packet', () {
      expect(Packet.encode('CIAO'), [
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, // gap
        1, 0, 1, 0, 1, 0, 1, 0, // preamble
        1, 0, 0, 1, 0, 0, // length 4
        1, 0, 0, 0, 1, 0, // C
        1, 0, 1, 0, 0, 0, // I
        1, 0, 0, 0, 0, 0, // A
        1, 0, 1, 1, 1, 0, // O
        0, 1, 0, 1, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 0, 0, // CRC 0x5220
        1, // stop
      ]);
    });

    test('encode A is 49 chips and 31 As is 229 chips', () {
      expect(Packet.encode('A').length, 49);
      expect(Packet.encode('A' * 31).length, 229);
    });

    test('encode of empty text is empty', () {
      expect(Packet.encode(''), isEmpty);
      expect(Packet.encode('!!!'), isEmpty);
    });

    test('encodeRepeated is four concatenations', () {
      final once = Packet.encode('CIAO');
      expect(Packet.encodeRepeated('CIAO'), [
        ...once,
        ...once,
        ...once,
        ...once,
      ]);
      expect(Packet.encodeRepeated(''), isEmpty);
    });
  });

  group('Packet.decode', () {
    test('roundtrips CIAO, AAA, 31 As, a phrase with spaces, and accents', () {
      expect(Packet.decode(Packet.encode('CIAO')), ['CIAO']);
      expect(Packet.decode(Packet.encode('AAA')), ['AAA']);
      expect(Packet.decode(Packet.encode('A' * 31)), ['A' * 31]);
      expect(Packet.decode(Packet.encode('CIAO MAMMA')), ['CIAO MAMMA']);
      expect(Packet.decode(Packet.encode('È già lì')), ['E GIA LI']);
      expect(Packet.decode(Packet.encode('')), isEmpty);
    });

    test('emits a different text even when the gap is 12 zeros', () {
      final chips = [...Packet.encode('CIAO'), ...Packet.encode('OK')];
      expect(Packet.decode(chips), ['CIAO', 'OK']);
    });

    test('decodes CIAO after a garbage prefix', () {
      final chips = [1, 1, 1, 0, ...Packet.encode('CIAO')];
      expect(Packet.decode(chips), ['CIAO']);
    });

    test('flipping one chip in the letter area of CIAO is rejected', () {
      final chips = [...Packet.encode('CIAO')];
      chips[30] = 1 - chips[30];
      expect(Packet.decode(chips), isEmpty);
    });

    test('a stop chip that is not 1 is rejected', () {
      final chips = [...Packet.encode('CIAO')];
      chips[chips.length - 1] = 0;
      expect(Packet.decode(chips), isEmpty);
    });

    test('encodeRepeated CIAO decodes to a single message', () {
      expect(Packet.decode(Packet.encodeRepeated('CIAO')), ['CIAO']);
    });

    test('a gap longer than 12 zeros emits the same text again', () {
      final chips = [
        ...Packet.encodeRepeated('CIAO'),
        ...List.filled(20, 0),
        ...Packet.encodeRepeated('CIAO'),
      ];
      expect(Packet.decode(chips), ['CIAO', 'CIAO']);
    });

    test('non-zero garbage between packets emits the same text again', () {
      final chips = [...Packet.encode('CIAO'), 1, ...Packet.encode('CIAO')];
      expect(Packet.decode(chips), ['CIAO', 'CIAO']);
    });
  });
}
