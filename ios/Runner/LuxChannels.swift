import AVFoundation
import Flutter

/// Torch and front-camera frame channels for the implicit Flutter engine.
final class LuxChannels {
  private let torch = TorchController()
  private var frames: FrameStreamer?
  private var torchChannel: FlutterMethodChannel?
  private var framesChannel: FlutterEventChannel?

  func register(messenger: FlutterBinaryMessenger) {
    guard torchChannel == nil, framesChannel == nil else { return }

    let torchChannel = FlutterMethodChannel(name: "lux/torch", binaryMessenger: messenger)
    torchChannel.setMethodCallHandler { [weak self] call, result in
      self?.handleTorch(call, result: result)
    }
    self.torchChannel = torchChannel

    let frames = FrameStreamer(torch: torch)
    let framesChannel = FlutterEventChannel(name: "lux/frames", binaryMessenger: messenger)
    framesChannel.setStreamHandler(frames)
    self.frames = frames
    self.framesChannel = framesChannel
  }

  private func handleTorch(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let work = {
      switch call.method {
      case "start":
        if let error = self.torch.start() {
          result(error)
        } else {
          result(nil)
        }
      case "set":
        guard let on = Self.boolArgument(call.arguments, key: "on") else {
          result(FlutterError(code: "bad_args", message: "Atteso on: Bool", details: nil))
          return
        }
        if let error = self.torch.set(on: on) {
          result(error)
        } else {
          result(nil)
        }
      case "stop":
        self.torch.stop()
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    if Thread.isMainThread {
      work()
    } else {
      DispatchQueue.main.async(execute: work)
    }
  }

  private static func boolArgument(_ arguments: Any?, key: String) -> Bool? {
    guard let arguments = arguments as? [String: Any] else { return nil }
    let value = arguments[key]
    if let on = value as? Bool {
      return on
    }
    if let number = value as? NSNumber {
      return number.boolValue
    }
    return nil
  }
}

/// One `lockForConfiguration` for a whole packet. `set` only changes torch mode.
final class TorchController {
  private var device: AVCaptureDevice?
  private var locked = false

  func start() -> FlutterError? {
    if locked, device != nil {
      return nil
    }
    guard let found = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) else {
      return FlutterError(code: "no_flash", message: "Nessuna torcia", details: nil)
    }
    guard found.hasTorch else {
      return FlutterError(code: "no_flash", message: "Nessuna torcia", details: nil)
    }
    do {
      try found.lockForConfiguration()
    } catch {
      return FlutterError(code: "torch", message: "Impossibile bloccare la torcia", details: nil)
    }
    device = found
    locked = true
    return nil
  }

  func set(on: Bool) -> FlutterError? {
    guard let device, locked else {
      return FlutterError(code: "not_started", message: "Torcia non avviata", details: nil)
    }
    do {
      if on {
        guard device.isTorchModeSupported(.on) else {
          return FlutterError(code: "no_flash", message: "Torcia non disponibile", details: nil)
        }
        try device.setTorchModeOn(level: AVCaptureDevice.maxAvailableTorchLevel)
      } else if device.isTorchModeSupported(.off) {
        device.torchMode = .off
      }
    } catch {
      return FlutterError(code: "torch", message: "Impossibile impostare la torcia", details: nil)
    }
    return nil
  }

  func stop() {
    if let device, locked {
      if device.isTorchModeSupported(.off) {
        device.torchMode = .off
      }
      device.unlockForConfiguration()
    }
    device = nil
    locked = false
  }

  /// Turns the back torch off before a listening session starts.
  /// Keeps an existing packet lock. Otherwise locks only when the torch is on.
  func ensureOff() {
    if let device, locked {
      if device.isTorchModeSupported(.off) {
        device.torchMode = .off
      }
      return
    }
    guard let found = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
      found.hasTorch,
      found.torchMode != .off
    else {
      return
    }
    do {
      try found.lockForConfiguration()
      if found.isTorchModeSupported(.off) {
        found.torchMode = .off
      }
      found.unlockForConfiguration()
    } catch {
      return
    }
  }
}

final class FrameStreamer: NSObject, FlutterStreamHandler, AVCaptureVideoDataOutputSampleBufferDelegate {
  private let torch: TorchController
  private let session = AVCaptureSession()
  private let videoOutput = AVCaptureVideoDataOutput()
  private let sessionQueue = DispatchQueue(label: "lux.frames.session")
  private let videoQueue = DispatchQueue(label: "lux.frames.video")
  private let gate = NSLock()
  private var sink: FlutterEventSink?
  private var active = false

  init(torch: TorchController) {
    self.torch = torch
    super.init()
    videoOutput.alwaysDiscardsLateVideoFrames = true
    videoOutput.videoSettings = [
      kCVPixelBufferPixelFormatTypeKey as String: NSNumber(value: kCVPixelFormatType_32BGRA)
    ]
  }

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    gate.lock()
    active = true
    sink = events
    gate.unlock()

    switch AVCaptureDevice.authorizationStatus(for: .video) {
    case .authorized:
      startPipeline()
    case .notDetermined:
      AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
        DispatchQueue.main.async {
          guard let self else { return }
          self.gate.lock()
          let stillActive = self.active
          let sink = self.sink
          self.gate.unlock()
          guard stillActive else { return }
          if granted {
            self.startPipeline()
          } else {
            sink?(self.permissionError())
          }
        }
      }
    case .denied, .restricted:
      events(permissionError())
    @unknown default:
      events(permissionError())
    }
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    gate.lock()
    active = false
    sink = nil
    gate.unlock()
    sessionQueue.async { [weak self] in
      self?.tearDown()
    }
    return nil
  }

  func captureOutput(
    _ output: AVCaptureOutput,
    didOutput sampleBuffer: CMSampleBuffer,
    from connection: AVCaptureConnection
  ) {
    guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
    guard CVPixelBufferGetPixelFormatType(pixelBuffer) == kCVPixelFormatType_32BGRA else { return }

    let t = monotonicMicroseconds()
    let width = CVPixelBufferGetWidth(pixelBuffer)
    let height = CVPixelBufferGetHeight(pixelBuffer)
    let bytesPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer)
    guard width > 0, height > 0, bytesPerRow > 0, bytesPerRow <= Int.max / height else { return }

    CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly)
    defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly) }
    guard let base = CVPixelBufferGetBaseAddress(pixelBuffer) else { return }

    let bytes = UnsafeBufferPointer(
      start: base.assumingMemoryBound(to: UInt8.self),
      count: bytesPerRow * height
    )
    let centerBox = centerSampleRect(width: width, height: height)
    let darkBox = darkSampleRect(width: width, height: height)
    let center = averageBgra(
      bytes: bytes,
      width: width,
      height: height,
      bytesPerRow: bytesPerRow,
      left: centerBox.0,
      top: centerBox.1,
      right: centerBox.2,
      bottom: centerBox.3
    )
    let dark = averageBgra(
      bytes: bytes,
      width: width,
      height: height,
      bytesPerRow: bytesPerRow,
      left: darkBox.0,
      top: darkBox.1,
      right: darkBox.2,
      bottom: darkBox.3
    )
    emit(["t": t, "center": center, "dark": dark])
  }

  private func startPipeline() {
    let start = { [weak self] in
      guard let self else { return }
      self.sessionQueue.async { [weak self] in
        self?.configureAndStart()
      }
    }
    if Thread.isMainThread {
      start()
    } else {
      DispatchQueue.main.async(execute: start)
    }
  }

  private func configureAndStart() {
    gate.lock()
    let shouldRun = active
    gate.unlock()
    guard shouldRun else { return }

    if session.isRunning {
      session.stopRunning()
    }

    session.beginConfiguration()
    for input in session.inputs {
      session.removeInput(input)
    }
    for output in session.outputs {
      session.removeOutput(output)
    }
    if session.canSetSessionPreset(.vga640x480) {
      session.sessionPreset = .vga640x480
    }

    guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front) else {
      session.commitConfiguration()
      emit(cameraError("Camera frontale non disponibile"))
      return
    }

    applyLockedControls(device)

    do {
      let input = try AVCaptureDeviceInput(device: device)
      guard session.canAddInput(input) else {
        session.commitConfiguration()
        emit(cameraError("Impossibile aprire la camera frontale"))
        return
      }
      session.addInput(input)
    } catch {
      session.commitConfiguration()
      emit(cameraError("Impossibile aprire la camera frontale"))
      return
    }

    videoOutput.alwaysDiscardsLateVideoFrames = true
    videoOutput.videoSettings = [
      kCVPixelBufferPixelFormatTypeKey as String: NSNumber(value: kCVPixelFormatType_32BGRA)
    ]
    videoOutput.setSampleBufferDelegate(self, queue: videoQueue)
    guard session.canAddOutput(videoOutput) else {
      session.commitConfiguration()
      emit(cameraError("Impossibile leggere i frame"))
      return
    }
    session.addOutput(videoOutput)
    session.commitConfiguration()

    gate.lock()
    let stillActive = active
    gate.unlock()
    guard stillActive else {
      tearDown()
      return
    }

    ensureTorchOffBeforeStart()
    gate.lock()
    let stillActiveAfterTorch = active
    gate.unlock()
    guard stillActiveAfterTorch else {
      tearDown()
      return
    }
    session.startRunning()
  }

  private func ensureTorchOffBeforeStart() {
    if Thread.isMainThread {
      torch.ensureOff()
    } else {
      DispatchQueue.main.sync {
        self.torch.ensureOff()
      }
    }
  }

  private func tearDown() {
    if session.isRunning {
      session.stopRunning()
    }
    session.beginConfiguration()
    for output in session.outputs {
      session.removeOutput(output)
    }
    for input in session.inputs {
      session.removeInput(input)
    }
    session.commitConfiguration()
    videoOutput.setSampleBufferDelegate(nil, queue: nil)
  }

  /// First-device starting point (~30 cm): 1/240 s at ISO 200.
  /// Replace these after the first phone that holds a stable light threshold.
  private func applyLockedControls(_ device: AVCaptureDevice) {
    do {
      try device.lockForConfiguration()
    } catch {
      return
    }
    defer { device.unlockForConfiguration() }

    let targetDuration = CMTime(value: 1, timescale: 240)
    let targetISO: Float = 200
    var exposureSet = false

    if device.isExposureModeSupported(.custom) {
      let format = device.activeFormat
      let duration = CMTimeMinimum(
        format.maxExposureDuration,
        CMTimeMaximum(format.minExposureDuration, targetDuration)
      )
      let iso = min(format.maxISO, max(format.minISO, targetISO))
      let durationInRange =
        CMTimeCompare(duration, format.minExposureDuration) >= 0
        && CMTimeCompare(duration, format.maxExposureDuration) <= 0
      if durationInRange, iso >= format.minISO, iso <= format.maxISO {
        device.setExposureModeCustom(duration: duration, iso: iso, completionHandler: nil)
        exposureSet = true
      }
    }
    if !exposureSet, device.isExposureModeSupported(.locked) {
      device.exposureMode = .locked
    }
    if device.isWhiteBalanceModeSupported(.locked) {
      device.whiteBalanceMode = .locked
    }
    if device.isFocusModeSupported(.locked) {
      device.focusMode = .locked
    }
  }

  private func emit(_ event: Any) {
    DispatchQueue.main.async { [weak self] in
      guard let self else { return }
      self.gate.lock()
      let sink = self.active ? self.sink : nil
      self.gate.unlock()
      sink?(event)
    }
  }

  private func permissionError() -> FlutterError {
    FlutterError(code: "permission", message: "Camera non disponibile", details: nil)
  }

  private func cameraError(_ message: String) -> FlutterError {
    FlutterError(code: "camera", message: message, details: nil)
  }

  /// Central 10% of width and height: `(left, top, right, bottom)`.
  private func centerSampleRect(width: Int, height: Int) -> (Int, Int, Int, Int) {
    let sampleWidth = width * 10 / 100
    let sampleHeight = height * 10 / 100
    let left = (width - sampleWidth) / 2
    let top = (height - sampleHeight) / 2
    return (left, top, left + sampleWidth, top + sampleHeight)
  }

  /// Top-left 8% by 8%: `(left, top, right, bottom)`.
  private func darkSampleRect(width: Int, height: Int) -> (Int, Int, Int, Int) {
    (0, 0, width * 8 / 100, height * 8 / 100)
  }

  private func monotonicMicroseconds() -> Int {
    struct Timebase {
      static let info: mach_timebase_info_data_t = {
        var info = mach_timebase_info_data_t()
        mach_timebase_info(&info)
        return info
      }()
    }
    let ticks = mach_absolute_time()
    let denom = UInt64(Timebase.info.denom)
    let nanos = denom == 0 ? ticks : ticks * UInt64(Timebase.info.numer) / denom
    return Int(nanos / 1_000)
  }
}
