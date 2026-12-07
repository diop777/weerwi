import 'package:flutter/material.dart';

/// Sur Android & iOS natifs (et en tests unitaires), renvoie null pour laisser le moteur 3D natif
/// Flutter/Impeller (`ObservatoryNative3DPainter`) assurer le rendu 60 FPS directement sur GPU mobile.
class ObservatoryWebGlBridge {
  static bool get isSupported => false;

  static Widget? buildView({
    required String viewId,
    required Map<String, dynamic> scenePayload,
    required bool occluded,
    required void Function(String isoCode, double lat, double lon) onCountryTap,
  }) =>
      null;

  static void zoom(String viewId, double factor) {}
  static void unmount(String viewId) {}
}
