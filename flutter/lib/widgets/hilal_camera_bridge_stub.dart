import 'package:flutter/material.dart';

class HilalCameraBridge {
  static Widget? buildPreview({
    required String viewId,
    required void Function(bool blocked, double score, double? pitchDeg, String reason, bool hasRealCam) onGuardUpdate,
  }) =>
      null;

  static void setZoom(String viewId, double zoom) {}
  static void setExposure(String viewId, double ev) {}
  static String captureBase64(String viewId) => '';
  static void unmount(String viewId) {}
}
