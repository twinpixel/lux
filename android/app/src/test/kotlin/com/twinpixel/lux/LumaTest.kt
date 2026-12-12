package com.twinpixel.lux

import org.junit.Assert.assertEquals
import org.junit.Test

class LumaTest {
    @Test
    fun fullRectOfConstantBufferReturnsThatValue() {
        val width = 4
        val height = 4
        val y = ByteArray(width * height) { 200.toByte() }

        assertEquals(
            200,
            averageY(
                y,
                width,
                height,
                rowStride = width,
                left = 0,
                top = 0,
                right = width,
                bottom = height,
            ),
        )
    }

    @Test
    fun cornerPixelIsExcludedFromARectThatMissesIt() {
        val width = 4
        val height = 4
        val y = ByteArray(width * height)
        y[0] = 255.toByte()

        assertEquals(
            255,
            averageY(
                y,
                width,
                height,
                rowStride = width,
                left = 0,
                top = 0,
                right = 1,
                bottom = 1,
            ),
        )
        assertEquals(
            0,
            averageY(
                y,
                width,
                height,
                rowStride = width,
                left = 1,
                top = 1,
                right = 3,
                bottom = 3,
            ),
        )
    }

    @Test
    fun rowStrideLargerThanWidthDoesNotReadPadding() {
        val width = 4
        val height = 2
        val rowStride = 8
        val y = ByteArray(rowStride * height) { 255.toByte() }
        for (row in 0 until height) {
            for (col in 0 until width) {
                y[row * rowStride + col] = 10
            }
        }

        assertEquals(
            10,
            averageY(
                y,
                width,
                height,
                rowStride,
                left = 0,
                top = 0,
                right = width,
                bottom = height,
            ),
        )
    }
}
