package com.twinpixel.lux

/**
 * Arithmetic mean of Y samples in the half-open rectangle [left, right) × [top, bottom).
 * The rectangle is clamped to the image. An empty rectangle yields 0.
 * Each Y byte is unsigned: `y[i].toInt() and 0xFF`.
 */
fun averageY(
    y: ByteArray,
    width: Int,
    height: Int,
    rowStride: Int,
    left: Int,
    top: Int,
    right: Int,
    bottom: Int,
): Int {
    if (width <= 0 || height <= 0 || rowStride <= 0 || y.isEmpty()) return 0
    val clampedLeft = left.coerceIn(0, width)
    val clampedTop = top.coerceIn(0, height)
    val clampedRight = right.coerceIn(0, width)
    val clampedBottom = bottom.coerceIn(0, height)
    if (clampedLeft >= clampedRight || clampedTop >= clampedBottom) return 0

    var sum = 0L
    var count = 0
    for (row in clampedTop until clampedBottom) {
        val rowStart = row * rowStride
        for (col in clampedLeft until clampedRight) {
            val index = rowStart + col
            if (index < 0 || index >= y.size) continue
            sum += (y[index].toInt() and 0xFF)
            count++
        }
    }
    if (count == 0) return 0
    return (sum / count).toInt()
}
