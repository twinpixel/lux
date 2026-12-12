/// Three samples per 80ms chip, at 10ms, 40ms, and 70ms.
const chipMicros = 80000;

const _onCenter = 200;
const _offCenter = 100;
const _dark = 100;

typedef OpticalSample = ({int tMicros, int center, int dark});

/// Expands [chips] into samples. Timestamps are microseconds from [t0Micros].
///
/// [invertMiddle] flips the brightness of the middle sample of every chip.
List<OpticalSample> expandChips(
  List<int> chips, {
  bool invertMiddle = false,
  int t0Micros = 0,
}) {
  const offsets = <int>[10000, 40000, 70000];
  final samples = <OpticalSample>[];
  for (var i = 0; i < chips.length; i++) {
    final chipOn = chips[i] == 1;
    for (var s = 0; s < offsets.length; s++) {
      final on = invertMiddle && s == 1 ? !chipOn : chipOn;
      samples.add((
        tMicros: t0Micros + i * chipMicros + offsets[s],
        center: on ? _onCenter : _offCenter,
        dark: _dark,
      ));
    }
  }
  return samples;
}

/// Dark sample one chip after the last data sample, to close that chip.
OpticalSample flushSample(List<OpticalSample> samples) {
  return (
    tMicros: samples.last.tMicros + chipMicros,
    center: _offCenter,
    dark: _dark,
  );
}
