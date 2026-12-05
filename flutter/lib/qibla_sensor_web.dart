import 'dart:js_interop';

@JS('weerwiCompass.isSecureContext')
external bool _jsIsSecureContext();

@JS('weerwiCompass.needsPermission')
external bool _jsNeedsPermission();

@JS('weerwiCompass.start')
external void _jsStart(JSFunction callback);

@JS('weerwiCompass.requestPermission')
external JSPromise<JSBoolean>? _jsRequestPermission();

@JS('weerwiCompass.locateBrowser')
external JSPromise<JSString>? _jsLocateBrowser();

@JS('weerwiCompass.downloadUrl')
external void _jsDownloadUrl(JSString url, JSString filename);

@JS('weerwiCompass.stop')
external void _jsStop();

/// Pont matériel Web vers deviceorientationabsolute / deviceorientation / AbsoluteOrientationSensor, Geolocation & PDF Download.
class QiblaWebSensor {
  static bool isSecureContext() {
    try {
      return _jsIsSecureContext();
    } catch (_) {
      return true;
    }
  }

  static bool needsPermission() {
    try {
      return _jsNeedsPermission();
    } catch (_) {
      return false;
    }
  }

  static void start(void Function(double headingDeg) onHeading) {
    try {
      final JSFunction jsCb = ((JSNumber deg) {
        final v = deg.toDartDouble;
        if (!v.isNaN && !v.isInfinite) {
          onHeading(v);
        }
      }).toJS;
      _jsStart(jsCb);
    } catch (_) {}
  }

  static Future<bool> requestPermission() async {
    try {
      final p = _jsRequestPermission();
      if (p == null) return true;
      final res = await p.toDart;
      return res.toDart;
    } catch (_) {
      return false;
    }
  }

  static Future<(double, double)?> locateBrowser() async {
    try {
      final p = _jsLocateBrowser();
      if (p == null) return null;
      final raw = (await p.toDart).toDart;
      if (raw.isEmpty || !raw.contains(',')) return null;
      final parts = raw.split(',');
      final lat = double.tryParse(parts[0]);
      final lon = double.tryParse(parts[1]);
      if (lat == null || lon == null) return null;
      return (lat, lon);
    } catch (_) {
      return null;
    }
  }

  static void downloadUrl(String url, String filename) {
    try {
      _jsDownloadUrl(url.toJS, filename.toJS);
    } catch (_) {}
  }

  static void stop() {
    try {
      _jsStop();
    } catch (_) {}
  }
}
