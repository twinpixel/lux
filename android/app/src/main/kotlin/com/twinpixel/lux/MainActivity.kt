package com.twinpixel.lux

import android.Manifest
import android.content.pm.PackageManager
import android.hardware.camera2.CameraManager
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val mainHandler = Handler(Looper.getMainLooper())
    private var torch: TorchController? = null
    private var frames: FrontFrameCamera? = null
    private var frameSink: EventChannel.EventSink? = null
    private var awaitingCameraPermission = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val manager = getSystemService(CAMERA_SERVICE) as CameraManager
        val torchController = TorchController(manager)
        torch = torchController
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        MethodChannel(messenger, "lux/torch").setMethodCallHandler { call, result ->
            onTorch(call, result, torchController)
        }

        EventChannel(messenger, "lux/frames").setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                    frameSink = events
                    if (checkSelfPermission(Manifest.permission.CAMERA) ==
                        PackageManager.PERMISSION_GRANTED
                    ) {
                        startFrames(manager, torchController, events)
                    } else {
                        awaitingCameraPermission = true
                        requestCameraPermission()
                    }
                }

                override fun onCancel(arguments: Any?) {
                    awaitingCameraPermission = false
                    frameSink = null
                    stopFrames()
                }
            },
        )
    }

    @Suppress("DEPRECATION")
    private fun requestCameraPermission() {
        requestPermissions(arrayOf(Manifest.permission.CAMERA), REQUEST_CAMERA)
    }

    @Suppress("DEPRECATION")
    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != REQUEST_CAMERA || !awaitingCameraPermission) return
        awaitingCameraPermission = false
        val sink = frameSink ?: return
        val granted = grantResults.isNotEmpty() &&
            grantResults[0] == PackageManager.PERMISSION_GRANTED
        if (!granted) {
            sink.error("permission", "Camera non disponibile", null)
            return
        }
        val manager = getSystemService(CAMERA_SERVICE) as CameraManager
        val torchController = torch ?: return
        startFrames(manager, torchController, sink)
    }

    override fun onDestroy() {
        awaitingCameraPermission = false
        frameSink = null
        stopFrames()
        try {
            torch?.setTorch(false)
        } catch (_: Exception) {
        }
        super.onDestroy()
    }

    private fun startFrames(
        manager: CameraManager,
        torchController: TorchController,
        events: EventChannel.EventSink,
    ) {
        stopFrames()
        val camera = FrontFrameCamera(manager, torchController, events, mainHandler)
        frames = camera
        camera.start()
    }

    private fun stopFrames() {
        frames?.close()
        frames = null
    }

    private fun onTorch(
        call: MethodCall,
        result: MethodChannel.Result,
        torchController: TorchController,
    ) {
        when (call.method) {
            "start" -> {
                try {
                    if (!torchController.resolveBackCamera()) {
                        result.error("no_flash", "Nessun flash sulla camera posteriore", null)
                    } else {
                        result.success(null)
                    }
                } catch (e: Exception) {
                    result.error("no_flash", e.message, null)
                }
            }
            "set" -> {
                val on = call.argument<Boolean>("on")
                if (on == null) {
                    result.error("bad_args", "Atteso {on: bool}", null)
                    return
                }
                try {
                    if (torchController.backCameraId == null && !torchController.resolveBackCamera()) {
                        result.error("no_flash", "Nessun flash sulla camera posteriore", null)
                        return
                    }
                    torchController.setTorch(on)
                    result.success(null)
                } catch (e: Exception) {
                    result.error("torch", e.message, null)
                }
            }
            "stop" -> {
                try {
                    if (torchController.backCameraId == null) {
                        torchController.resolveBackCamera()
                    }
                    torchController.setTorch(false)
                    result.success(null)
                } catch (e: Exception) {
                    result.error("torch", e.message, null)
                }
            }
            else -> result.notImplemented()
        }
    }

    companion object {
        private const val REQUEST_CAMERA = 0x4C58
    }
}
