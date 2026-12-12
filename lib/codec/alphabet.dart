/// Latin letters and space used on the optical link.
class Alphabet {
  static const maxLength = 31;

  /// NFD, strip combining marks, uppercase, keep A-Z and space, collapse
  /// whitespace, trim, cut to 31.
  static String normalize(String input) {
    final kept = StringBuffer();
    for (final rune in input.runes) {
      for (final cp in _nfd(rune)) {
        if (_isCombiningMark(cp)) continue;
        for (final upper in String.fromCharCode(cp).toUpperCase().runes) {
          if ((upper >= 0x41 && upper <= 0x5A) || upper == 0x20) {
            kept.writeCharCode(upper);
          }
        }
      }
    }
    final collapsed = kept.toString().replaceAll(RegExp(' +'), ' ').trim();
    if (collapsed.length <= maxLength) return collapsed;
    return collapsed.substring(0, maxLength);
  }

  /// 0-25 for A-Z, 26 for space. null otherwise.
  static int? valueOf(String symbol) {
    if (symbol.length != 1) return null;
    final code = symbol.codeUnitAt(0);
    if (code >= 0x41 && code <= 0x5A) return code - 0x41;
    if (code == 0x20) return 26;
    return null;
  }

  /// inverse of valueOf for 0-26. null for other ints.
  static String? charOf(int value) {
    if (value >= 0 && value <= 25) return String.fromCharCode(0x41 + value);
    if (value == 26) return ' ';
    return null;
  }

  /// 6 chips: leading 1, then 5 bits of [value] MSB first. value must be 0-26.
  static List<int> encodeSymbol(int value) {
    return [
      1,
      (value >> 4) & 1,
      (value >> 3) & 1,
      (value >> 2) & 1,
      (value >> 1) & 1,
      value & 1,
    ];
  }

  /// chips length 6. null if chip0 != 1 or the 5-bit value is outside 0-26.
  static int? decodeSymbol(List<int> chips) {
    if (chips.length != 6 || chips[0] != 1) return null;
    var value = 0;
    for (var i = 1; i < 6; i++) {
      final bit = chips[i];
      if (bit != 0 && bit != 1) return null;
      value = (value << 1) | bit;
    }
    if (value > 26) return null;
    return value;
  }

  /// Canonical decomposition for Latin-1 precomposed letters.
  /// Other code points, including ASCII, pass through.
  static List<int> _nfd(int rune) {
    final base = _latin1Base[rune];
    if (base == null) return [rune];
    return [base];
  }

  static bool _isCombiningMark(int cp) {
    return (cp >= 0x0300 && cp <= 0x036F) ||
        (cp >= 0x1AB0 && cp <= 0x1AFF) ||
        (cp >= 0x1DC0 && cp <= 0x1DFF) ||
        (cp >= 0x20D0 && cp <= 0x20FF) ||
        (cp >= 0xFE20 && cp <= 0xFE2F);
  }

  /// Base letter of each Latin-1 character that has a canonical decomposition.
  static const Map<int, int> _latin1Base = {
    0x00C0: 0x41,
    0x00C1: 0x41,
    0x00C2: 0x41,
    0x00C3: 0x41,
    0x00C4: 0x41,
    0x00C5: 0x41,
    0x00C7: 0x43,
    0x00C8: 0x45,
    0x00C9: 0x45,
    0x00CA: 0x45,
    0x00CB: 0x45,
    0x00CC: 0x49,
    0x00CD: 0x49,
    0x00CE: 0x49,
    0x00CF: 0x49,
    0x00D1: 0x4E,
    0x00D2: 0x4F,
    0x00D3: 0x4F,
    0x00D4: 0x4F,
    0x00D5: 0x4F,
    0x00D6: 0x4F,
    0x00D9: 0x55,
    0x00DA: 0x55,
    0x00DB: 0x55,
    0x00DC: 0x55,
    0x00DD: 0x59,
    0x00E0: 0x61,
    0x00E1: 0x61,
    0x00E2: 0x61,
    0x00E3: 0x61,
    0x00E4: 0x61,
    0x00E5: 0x61,
    0x00E7: 0x63,
    0x00E8: 0x65,
    0x00E9: 0x65,
    0x00EA: 0x65,
    0x00EB: 0x65,
    0x00EC: 0x69,
    0x00ED: 0x69,
    0x00EE: 0x69,
    0x00EF: 0x69,
    0x00F1: 0x6E,
    0x00F2: 0x6F,
    0x00F3: 0x6F,
    0x00F4: 0x6F,
    0x00F5: 0x6F,
    0x00F6: 0x6F,
    0x00F9: 0x75,
    0x00FA: 0x75,
    0x00FB: 0x75,
    0x00FC: 0x75,
    0x00FD: 0x79,
    0x00FF: 0x79,
  };
}
