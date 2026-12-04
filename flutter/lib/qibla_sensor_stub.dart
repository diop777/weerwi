/// Stub natif Android/iOS (sur mobile, flutter_compass lit directement le magnétomètre matériel).
class QiblaWebSensor {
  static bool isSecureContext() => true;
  static bool needsPermission() => false;
  static void start(void Function(double headingDeg) onHeading) {}
  static Future<bool> requestPermission() async => true;
  static void stop() {}
}
