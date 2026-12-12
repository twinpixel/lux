import 'package:flutter_test/flutter_test.dart';
import 'package:lux/codec/packet.dart';
import 'package:lux/link/frame_decoder.dart';

import 'chip_samples.dart';

void main() {
  group('FrameDecoder', () {
    test('threshold samples for encode A decode to A', () {
      final decoder = FrameDecoder();
      feed(decoder, Packet.encode('A'));
      expect(decoder.takeMessages(), ['A']);
    });

    test('majority vote keeps A when the middle sample is flipped', () {
      final decoder = FrameDecoder();
      feed(decoder, Packet.encode('A'), invertMiddle: true);
      expect(decoder.takeMessages(), ['A']);
    });

    test('encodeRepeated CIAO is delivered once', () {
      final decoder = FrameDecoder();
      feed(decoder, Packet.encodeRepeated('CIAO'));
      expect(decoder.takeMessages(), ['CIAO']);
    });

    test('two CIAO bursts separated by 20 zero chips both arrive', () {
      final decoder = FrameDecoder();
      feed(decoder, [
        ...Packet.encodeRepeated('CIAO'),
        ...List<int>.filled(20, 0),
        ...Packet.encodeRepeated('CIAO'),
      ]);
      expect(decoder.takeMessages(), ['CIAO', 'CIAO']);
    });
  });
}

void feed(FrameDecoder decoder, List<int> chips, {bool invertMiddle = false}) {
  final samples = expandChips(chips, invertMiddle: invertMiddle);
  for (final sample in samples) {
    decoder.add(sample.tMicros, sample.center, sample.dark);
  }
  final flush = flushSample(samples);
  decoder.add(flush.tMicros, flush.center, flush.dark);
}
