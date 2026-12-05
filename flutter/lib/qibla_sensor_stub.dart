/// Stub natif Android/iOS (sur mobile, flutter_compass + geolocator lisent directement les capteurs matériels).
class QiblaWebSensor {
  static bool isSecureContext() => true;
  static bool needsPermission() => false;
  static void start(void Function(double headingDeg) onHeading) {}
  static Future<bool> requestPermission() async => true;
  static Future<(double, double)?> locateBrowser() async => null;
  static void downloadUrl(String url, String filename) {}
  static void stop() {}
}
