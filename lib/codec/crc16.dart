/// CRC-16/CCITT-FALSE: poly 0x1021, init 0xFFFF, no reflection, xorout 0x0000.
class Crc16 {
  /// CRC-16/CCITT-FALSE over raw bytes.
  static int computeBytes(List<int> bytes) {
    var crc = 0xFFFF;
    for (final byte in bytes) {
      crc ^= (byte & 0xFF) << 8;
      for (var bit = 0; bit < 8; bit++) {
        if ((crc & 0x8000) != 0) {
          crc = ((crc << 1) ^ 0x1021) & 0xFFFF;
        } else {
          crc = (crc << 1) & 0xFFFF;
        }
      }
    }
    return crc;
  }

  /// Pack 5-bit values (each 0-31) MSB first into bytes. Pad the final byte
  /// with zero bits on the right. Then [computeBytes].
  static int compute(List<int> fiveBitValues) {
    final bits = <int>[];
    for (final value in fiveBitValues) {
      for (var shift = 4; shift >= 0; shift--) {
        bits.add((value >> shift) & 1);
      }
    }
    while (bits.length % 8 != 0) {
      bits.add(0);
    }
    final bytes = <int>[];
    for (var i = 0; i < bits.length; i += 8) {
      var byte = 0;
      for (var bit = 0; bit < 8; bit++) {
        byte = (byte << 1) | bits[i + bit];
      }
      bytes.add(byte);
    }
    return computeBytes(bytes);
  }
}
