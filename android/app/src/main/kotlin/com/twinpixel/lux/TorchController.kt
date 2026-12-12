package com.twinpixel.lux

import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraManager

/**
 * Back-camera torch via [CameraManager.setTorchMode]. Holds no capture session,
 * so the torch can run while the camera session is closed.
 */
class TorchController(private val cameraManager: CameraManager) {
    var backCameraId: String? = null
        private set

    /** Picks the first back camera that reports a flash. Returns false when there is none. */
    fun resolveBackCamera(): Boolean {
        backCameraId = null
        for (id in cameraManager.cameraIdList) {
            val characteristics = cameraManager.getCameraCharacteristics(id)
            val facing = characteristics.get(CameraCharacteristics.LENS_FACING)
            val flash = characteristics.get(CameraCharacteristics.FLASH_INFO_AVAILABLE) == true
            if (facing == CameraCharacteristics.LENS_FACING_BACK && flash) {
                backCameraId = id
                return true
            }
        }
        return false
    }

    fun setTorch(on: Boolean) {
        val id = backCameraId ?: return
        cameraManager.setTorchMode(id, on)
    }
}
