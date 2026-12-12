import 'package:flutter_test/flutter_test.dart';
import 'package:lux/codec/alphabet.dart';

void main() {
  group('Alphabet.normalize', () {
    test('strips accents, uppercases, and keeps letters and spaces', () {
      expect(Alphabet.normalize('È già lì'), 'E GIA LI');
    });

    test('drops characters outside A-Z and space', () {
      expect(Alphabet.normalize('!!!'), '');
    });

    test('empty input stays empty', () {
      expect(Alphabet.normalize(''), '');
    });

    test('collapses repeated spaces', () {
      expect(Alphabet.normalize('A   B'), 'A B');
    });

    test('trims leading and trailing spaces', () {
      expect(Alphabet.normalize('  AB  '), 'AB');
    });

    test('truncates to 31 characters', () {
      expect(Alphabet.normalize('A' * 40), 'A' * 31);
      expect(Alphabet.maxLength, 31);
    });
  });

  group('Alphabet.valueOf and charOf', () {
    test('maps A-Z to 0-25 and space to 26', () {
      expect(Alphabet.valueOf('A'), 0);
      expect(Alphabet.valueOf('B'), 1);
      expect(Alphabet.valueOf('Z'), 25);
      expect(Alphabet.valueOf(' '), 26);
      for (var i = 0; i < 26; i++) {
        final symbol = String.fromCharCode(0x41 + i);
        expect(Alphabet.valueOf(symbol), i);
        expect(Alphabet.charOf(i), symbol);
      }
      expect(Alphabet.charOf(26), ' ');
    });

    test('rejects symbols outside A-Z and space', () {
      expect(Alphabet.valueOf('a'), isNull);
      expect(Alphabet.valueOf('1'), isNull);
      expect(Alphabet.valueOf(''), isNull);
      expect(Alphabet.valueOf('AB'), isNull);
      expect(Alphabet.valueOf('!'), isNull);
    });

    test('charOf is null outside 0-26', () {
      expect(Alphabet.charOf(-1), isNull);
      expect(Alphabet.charOf(27), isNull);
      expect(Alphabet.charOf(31), isNull);
    });
  });

  group('Alphabet symbol chips', () {
    test('encodes A, B, Z, and space as a start bit plus 5 bits', () {
      expect(Alphabet.encodeSymbol(0), [1, 0, 0, 0, 0, 0]);
      expect(Alphabet.encodeSymbol(1), [1, 0, 0, 0, 0, 1]);
      expect(Alphabet.encodeSymbol(25), [1, 1, 1, 0, 0, 1]);
      expect(Alphabet.encodeSymbol(26), [1, 1, 1, 0, 1, 0]);
    });

    test('decodes A, B, Z, and space', () {
      expect(Alphabet.decodeSymbol([1, 0, 0, 0, 0, 0]), 0);
      expect(Alphabet.decodeSymbol([1, 0, 0, 0, 0, 1]), 1);
      expect(Alphabet.decodeSymbol([1, 1, 1, 0, 0, 1]), 25);
      expect(Alphabet.decodeSymbol([1, 1, 1, 0, 1, 0]), 26);
    });

    test('rejects a symbol whose start bit is 0', () {
      expect(Alphabet.decodeSymbol([0, 0, 0, 0, 0, 0]), isNull);
      expect(Alphabet.decodeSymbol([0, 1, 1, 1, 0, 1]), isNull);
    });

    test('rejects value 27', () {
      expect(Alphabet.decodeSymbol([1, 1, 1, 0, 1, 1]), isNull);
    });
  });
}
