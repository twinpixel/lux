import Testing

@testable import Runner

struct RunnerTests {

  @Test func uniformImageAveragesTwoHundred() {
    let bytes = bgraImage(width: 2, height: 2, bytesPerRow: 8, pixel: (200, 200, 200, 255))
    let luma = averageBgra(
      bytes: bytes,
      width: 2,
      height: 2,
      bytesPerRow: 8,
      left: 0,
      top: 0,
      right: 2,
      bottom: 2
    )
    #expect(luma == 200)
  }

  @Test func singleBrightPixelAndRectThatExcludesIt() {
    var bytes = bgraImage(width: 2, height: 2, bytesPerRow: 8, pixel: (0, 0, 0, 0))
    bytes[0] = 255
    bytes[1] = 255
    bytes[2] = 255
    bytes[3] = 255

    let hit = averageBgra(
      bytes: bytes,
      width: 2,
      height: 2,
      bytesPerRow: 8,
      left: 0,
      top: 0,
      right: 1,
      bottom: 1
    )
    let miss = averageBgra(
      bytes: bytes,
      width: 2,
      height: 2,
      bytesPerRow: 8,
      left: 1,
      top: 0,
      right: 2,
      bottom: 2
    )
    #expect(hit == 255)
    #expect(miss == 0)
  }

  @Test func rowPaddingIsExcludedFromTheAverage() {
    let bytesPerRow = 12
    var bytes = [UInt8]()
    for _ in 0..<2 {
      bytes.append(contentsOf: [40, 40, 40, 255, 40, 40, 40, 255])
      bytes.append(contentsOf: [255, 255, 255, 255])
    }
    #expect(bytes.count == bytesPerRow * 2)

    let luma = averageBgra(
      bytes: bytes,
      width: 2,
      height: 2,
      bytesPerRow: bytesPerRow,
      left: 0,
      top: 0,
      right: 2,
      bottom: 2
    )
    #expect(luma == 40)
  }

}

private func bgraImage(
  width: Int,
  height: Int,
  bytesPerRow: Int,
  pixel: (UInt8, UInt8, UInt8, UInt8)
) -> [UInt8] {
  var bytes = [UInt8](repeating: 0, count: bytesPerRow * height)
  for y in 0..<height {
    for x in 0..<width {
      let index = y * bytesPerRow + x * 4
      bytes[index] = pixel.0
      bytes[index + 1] = pixel.1
      bytes[index + 2] = pixel.2
      bytes[index + 3] = pixel.3
    }
  }
  return bytes
}
