package com.twinpixel.lux

import android.graphics.ImageFormat
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraCaptureSession
import android.hardware.camera2.CameraDevice
import android.hardware.camera2.CameraManager
import android.hardware.camera2.CaptureRequest
import android.media.Image
import android.media.ImageReader
import android.os.Handler
import android.os.HandlerThread
import android.os.SystemClock
import android.util.Log
import android.util.Size
import android.view.Surface
import io.flutter.plugin.common.EventChannel

/**
 * Front-camera Camera2 stream. Emits `{ t, center, dark }` and never opens a
 * capture session for the torch. The torch is forced off before the session opens.
 */
class FrontFrameCamera(
    private val cameraManager: CameraManager,
    private val torch: TorchController,
    private val events: EventChannel.EventSink,
    private val mainHandler: Handler,
) {
    private val gate = Any()
    private var running = false
    private var thread: HandlerThread? = null
    private var cameraHandler: Handler? = null
    private var imageReader: ImageReader? = null
    private var cameraDevice: CameraDevice? = null
    private var session: CameraCaptureSession? = null

    fun start() {
        synchronized(gate) {
            if (running) return
            running = true
        }
        turnTorchOff()
        val cameraId = try {
            findFrontCameraId()
        } catch (e: Exception) {
            Log.e(TAG, "front camera lookup failed", e)
            emitError("camera", e.message ?: "Camera non disponibile")
            return
        }
        if (cameraId == null) {
            emitError("camera", "Nessuna camera frontale")
            return
        }
        val handlerThread = HandlerThread("lux-frames").also { it.start() }
        val handler = Handler(handlerThread.looper)
        synchronized(gate) {
            if (!running) {
                handlerThread.quitSafely()
                return
            }
            thread = handlerThread
            cameraHandler = handler
        }
        try {
            val size = chooseSize(cameraId)
            val reader = ImageReader.newInstance(
                size.width,
                size.height,
                ImageFormat.YUV_420_888,
                MAX_IMAGES,
            )
            reader.setOnImageAvailableListener({ onImageAvailable(it) }, handler)
            synchronized(gate) {
                if (!running) {
                    reader.close()
                    releaseThread()
                    return
                }
                imageReader = reader
            }
            cameraManager.openCamera(cameraId, deviceCallback, handler)
        } catch (e: SecurityException) {
            Log.e(TAG, "camera permission missing at open", e)
            emitError("permission", "Camera non disponibile")
        } catch (e: Exception) {
            Log.e(TAG, "camera open failed", e)
            emitError("camera", e.message ?: "Apertura camera fallita")
        }
    }

    fun close() {
        val toCloseSession: CameraCaptureSession?
        val toCloseDevice: CameraDevice?
        val toCloseReader: ImageReader?
        val toQuit: HandlerThread?
        synchronized(gate) {
            running = false
            toCloseSession = session
            toCloseDevice = cameraDevice
            toCloseReader = imageReader
            toQuit = thread
            session = null
            cameraDevice = null
            imageReader = null
            thread = null
            cameraHandler = null
        }
        try {
            toCloseSession?.close()
        } catch (e: Exception) {
            Log.w(TAG, "session close failed", e)
        }
        try {
            toCloseDevice?.close()
        } catch (e: Exception) {
            Log.w(TAG, "camera close failed", e)
        }
        try {
            toCloseReader?.close()
        } catch (e: Exception) {
            Log.w(TAG, "image reader close failed", e)
        }
        toQuit?.quitSafely()
    }

    private val deviceCallback = object : CameraDevice.StateCallback() {
        override fun onOpened(camera: CameraDevice) {
            val stillRunning = synchronized(gate) {
                if (!running) {
                    camera.close()
                    false
                } else {
                    cameraDevice = camera
                    true
                }
            }
            if (!stillRunning) return
            try {
                createSession(camera)
            } catch (e: Exception) {
                Log.e(TAG, "session create failed", e)
                emitError("camera", e.message ?: "Sessione camera fallita")
            }
        }

        override fun onDisconnected(camera: CameraDevice) {
            val wasRunning = isRunning()
            camera.close()
            synchronized(gate) {
                if (cameraDevice == camera) cameraDevice = null
            }
            if (wasRunning) emitError("camera", "Camera disconnessa")
        }

        override fun onError(camera: CameraDevice, error: Int) {
            val wasRunning = isRunning()
            Log.e(TAG, "camera device error $error")
            camera.close()
            synchronized(gate) {
                if (cameraDevice == camera) cameraDevice = null
            }
            if (wasRunning) emitError("camera", "Errore camera $error")
        }
    }

    @Suppress("DEPRECATION")
    private fun createSession(camera: CameraDevice) {
        val reader = synchronized(gate) { imageReader } ?: return
        // Torch stays off for the whole time the front camera session is open.
        turnTorchOff()
        val manual = supportsManualSensor(camera.id)
        camera.createCaptureSession(
            listOf(reader.surface),
            object : CameraCaptureSession.StateCallback() {
                override fun onConfigured(captureSession: CameraCaptureSession) {
                    val stillRunning = synchronized(gate) {
                        if (!running) {
                            false
                        } else {
                            session = captureSession
                            true
                        }
                    }
                    if (!stillRunning) {
                        captureSession.close()
                        return
                    }
                    startRepeating(captureSession, camera, reader.surface, manual)
                }

                override fun onConfigureFailed(captureSession: CameraCaptureSession) {
                    Log.e(TAG, "capture session configuration failed")
                    emitError("camera", "Configurazione camera fallita")
                }
            },
            cameraHandler,
        )
    }

    private fun startRepeating(
        captureSession: CameraCaptureSession,
        camera: CameraDevice,
        surface: Surface,
        manual: Boolean,
    ) {
        if (manual) {
            try {
                captureSession.setRepeatingRequest(
                    lockedRequest(camera, surface),
                    null,
                    cameraHandler,
                )
                return
            } catch (e: Exception) {
                // Some devices reject manual sensor control. Keep delivering frames
                // with whatever the camera opened with.
                Log.w(TAG, "manual sensor request rejected; using camera defaults", e)
            }
        }
        try {
            val builder = camera.createCaptureRequest(CameraDevice.TEMPLATE_PREVIEW)
            builder.addTarget(surface)
            captureSession.setRepeatingRequest(builder.build(), null, cameraHandler)
        } catch (e: Exception) {
            Log.e(TAG, "repeating request failed", e)
            emitError("camera", e.message ?: "Richiesta camera fallita")
        }
    }

    /**
     * First-device starting point, to be tuned after a real 30 cm test:
     * AE off, 4 ms exposure, ISO 200, AWB off, AF off.
     */
    private fun lockedRequest(camera: CameraDevice, surface: Surface): CaptureRequest {
        val builder = camera.createCaptureRequest(CameraDevice.TEMPLATE_PREVIEW)
        builder.addTarget(surface)
        builder.set(CaptureRequest.CONTROL_AE_MODE, CaptureRequest.CONTROL_AE_MODE_OFF)
        builder.set(CaptureRequest.SENSOR_EXPOSURE_TIME, EXPOSURE_TIME_NS)
        builder.set(CaptureRequest.SENSOR_SENSITIVITY, ISO)
        builder.set(CaptureRequest.CONTROL_AWB_MODE, CaptureRequest.CONTROL_AWB_MODE_OFF)
        builder.set(CaptureRequest.CONTROL_AF_MODE, CaptureRequest.CONTROL_AF_MODE_OFF)
        return builder.build()
    }

    private fun onImageAvailable(reader: ImageReader) {
        val image = try {
            reader.acquireLatestImage()
        } catch (_: IllegalStateException) {
            null
        } ?: return
        try {
            if (!isRunning()) return
            val (bytes, rowStride) = yPlane(image)
            val width = image.width
            val height = image.height
            val regionWidth = width / 10
            val regionHeight = height / 10
            val centerLeft = (width - regionWidth) / 2
            val centerTop = (height - regionHeight) / 2
            val center = averageY(
                bytes,
                width,
                height,
                rowStride,
                centerLeft,
                centerTop,
                centerLeft + regionWidth,
                centerTop + regionHeight,
            )
            val dark = averageY(
                bytes,
                width,
                height,
                rowStride,
                0,
                0,
                width * 8 / 100,
                height * 8 / 100,
            )
            val t = SystemClock.elapsedRealtimeNanos() / 1_000L
            val event = mapOf(
                "t" to t,
                "center" to center,
                "dark" to dark,
            )
            mainHandler.post {
                if (!isRunning()) return@post
                try {
                    events.success(event)
                } catch (e: Exception) {
                    Log.w(TAG, "event sink rejected a frame", e)
                }
            }
        } finally {
            image.close()
        }
    }

    private fun yPlane(image: Image): Pair<ByteArray, Int> {
        val plane = image.planes[0]
        val buffer = plane.buffer
        val raw = ByteArray(buffer.remaining())
        buffer.get(raw)
        val pixelStride = plane.pixelStride
        if (pixelStride == 1) return raw to plane.rowStride
        val width = image.width
        val height = image.height
        val packed = ByteArray(width * height)
        val rowStride = plane.rowStride
        for (row in 0 until height) {
            for (col in 0 until width) {
                val index = row * rowStride + col * pixelStride
                if (index in raw.indices) packed[row * width + col] = raw[index]
            }
        }
        return packed to width
    }

    private fun findFrontCameraId(): String? {
        for (id in cameraManager.cameraIdList) {
            val facing = cameraManager.getCameraCharacteristics(id)
                .get(CameraCharacteristics.LENS_FACING)
            if (facing == CameraCharacteristics.LENS_FACING_FRONT) return id
        }
        return null
    }

    private fun supportsManualSensor(cameraId: String): Boolean {
        val capabilities = cameraManager.getCameraCharacteristics(cameraId)
            .get(CameraCharacteristics.REQUEST_AVAILABLE_CAPABILITIES)
        return capabilities?.contains(
            CameraCharacteristics.REQUEST_AVAILABLE_CAPABILITIES_MANUAL_SENSOR,
        ) == true
    }

    private fun chooseSize(cameraId: String): Size {
        val map = cameraManager.getCameraCharacteristics(cameraId)
            .get(CameraCharacteristics.SCALER_STREAM_CONFIGURATION_MAP)
        val sizes = map?.getOutputSizes(ImageFormat.YUV_420_888) ?: emptyArray()
        if (sizes.isEmpty()) return Size(640, 480)
        val largeEnough = sizes.filter { it.width >= 320 && it.height >= 240 }
        val pool = largeEnough.ifEmpty { sizes.toList() }
        return pool.minBy { it.width.toLong() * it.height.toLong() }
    }

    private fun turnTorchOff() {
        try {
            if (torch.backCameraId == null) torch.resolveBackCamera()
            torch.setTorch(false)
        } catch (e: Exception) {
            Log.w(TAG, "could not turn torch off", e)
        }
    }

    private fun isRunning(): Boolean = synchronized(gate) { running }

    private fun releaseThread() {
        val toQuit = synchronized(gate) {
            val current = thread
            thread = null
            cameraHandler = null
            current
        }
        toQuit?.quitSafely()
    }

    private fun emitError(code: String, message: String) {
        synchronized(gate) { running = false }
        close()
        mainHandler.post {
            try {
                events.error(code, message, null)
            } catch (e: Exception) {
                Log.w(TAG, "event sink rejected an error", e)
            }
        }
    }

    companion object {
        private const val TAG = "Lux"
        private const val MAX_IMAGES = 2

        // First-device starting point, to be tuned after a real 30 cm test.
        private const val EXPOSURE_TIME_NS = 4_000_000L
        private const val ISO = 200
    }
}
