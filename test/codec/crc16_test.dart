import 'package:flutter_test/flutter_test.dart';
import 'package:lux/codec/crc16.dart';

void main() {
  group('Crc16.computeBytes', () {
    test('CRC-16/CCITT-FALSE of ASCII 123456789 is 0x29B1', () {
      final bytes = '123456789'.codeUnits;
      expect(Crc16.computeBytes(bytes), 0x29B1);
    });
  });

  group('Crc16.compute', () {
    test('packs [1, 0] as 0x08 0x00 and CRC is 0x94A6', () {
      expect(Crc16.compute([1, 0]), 0x94A6);
    });

    test(
      'packs CIAO length and letters as 0x20 0x90 0x07 0x00 and CRC is 0x5220',
      () {
        expect(Crc16.compute([4, 2, 8, 0, 14]), 0x5220);
      },
    );
  });
}
