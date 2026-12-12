/// Mean luma of a half-open BGRA rectangle, clamped to the image.
///
/// The rectangle is `[left, right)` by `[top, bottom)`. Each sample is one
/// pixel, luma `(R + G + B) / 3`, in BGRA order (0 = B, 1 = G, 2 = R, 3 = A).
/// Bytes past `width` in a row (`bytesPerRow` padding) are not samples.
/// Returns 0 when the rectangle contains no pixels.
func averageBgra(
  bytes: [UInt8],
  width: Int,
  height: Int,
  bytesPerRow: Int,
  left: Int,
  top: Int,
  right: Int,
  bottom: Int
) -> Int {
  bytes.withUnsafeBufferPointer { buffer in
    averageBgra(
      bytes: buffer,
      width: width,
      height: height,
      bytesPerRow: bytesPerRow,
      left: left,
      top: top,
      right: right,
      bottom: bottom
    )
  }
}

func averageBgra(
  bytes: UnsafeBufferPointer<UInt8>,
  width: Int,
  height: Int,
  bytesPerRow: Int,
  left: Int,
  top: Int,
  right: Int,
  bottom: Int
) -> Int {
  guard width > 0, height > 0, bytesPerRow > 0 else { return 0 }

  let x0 = min(max(left, 0), width)
  let x1 = min(max(right, 0), width)
  let y0 = min(max(top, 0), height)
  let y1 = min(max(bottom, 0), height)
  guard x1 > x0, y1 > y0 else { return 0 }

  var sum = 0
  var count = 0
  for y in y0..<y1 {
    let rowStart = y * bytesPerRow
    for x in x0..<x1 {
      let index = rowStart + x * 4
      guard index >= 0, index + 2 < bytes.count else { continue }
      let blue = Int(bytes[index])
      let green = Int(bytes[index + 1])
      let red = Int(bytes[index + 2])
      sum += (red + green + blue) / 3
      count += 1
    }
  }
  guard count > 0 else { return 0 }
  return sum / count
}
