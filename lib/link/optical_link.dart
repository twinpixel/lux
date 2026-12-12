/// Flash and camera between two phones. Implementations live beside this file.
abstract class OpticalLink {
  /// Texts whose CRC has already been checked. Duplicates of one burst
  /// arrive once.
  Stream<String> get incoming;

  /// Current camera permission. The first event is the current value.
  Stream<bool> get cameraAvailability;

  /// Opens the front camera and starts [incoming].
  Future<void> start();

  /// Closes the camera and the torch.
  Future<void> stop();

  /// Transmits [text] four times. The camera is closed for the duration.
  Future<void> send(String text);
}
