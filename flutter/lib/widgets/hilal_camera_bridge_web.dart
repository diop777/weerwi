// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:html' as html;
import 'dart:js_interop';
import 'dart:ui_web' as ui_web;

import 'package:flutter/material.dart';

@JS('WeerWiHilalCamera.setGuardHandler')
external void _jsCamSetGuardHandler(JSFunction fn);

@JS('WeerWiHilalCamera.mount')
external bool _jsCamMount(JSString id, JSAny el);

@JS('WeerWiHilalCamera.setZoom')
external void _jsCamSetZoom(JSString id, JSNumber z);

@JS('WeerWiHilalCamera.setExposure')
external void _jsCamSetExposure(JSString id, JSNumber ev);

@JS('WeerWiHilalCamera.capture')
external JSString _jsCamCapture(JSString id);

@JS('WeerWiHilalCamera.unmount')
external void _jsCamUnmount(JSString id);

class HilalCameraBridge {
  static final Set<String> _registered = <String>{};
  static final Map<String, html.DivElement> _containers = <String, html.DivElement>{};

  static Widget? buildPreview({
    required String viewId,
    required void Function(bool blocked, double score, double? pitchDeg, String reason, bool hasRealCam) onGuardUpdate,
  }) {
    try {
      final JSFunction cb = ((JSBoolean blocked, JSNumber score, JSNumber pitch, JSString reason, JSBoolean hasCam) {
        final p = pitch.toDartDouble;
        onGuardUpdate(
          blocked.toDart,
          score.toDartDouble,
          p > 360 ? null : p,
          reason.toDart,
          hasCam.toDart,
        );
      }).toJS;
      _jsCamSetGuardHandler(cb);
    } catch (_) {}

    if (!_registered.contains(viewId)) {
      final div = html.DivElement()
        ..id = 'weerwi-hilal-cam-$viewId'
        ..style.width = '100%'
        ..style.height = '100%'
        ..style.overflow = 'hidden'
        ..style.borderRadius = '18px';
      _containers[viewId] = div;
      ui_web.platformViewRegistry.registerViewFactory(viewId, (int _) => div);
      _registered.add(viewId);
      Future<void>.delayed(const Duration(milliseconds: 60), () {
        try {
          _jsCamMount(viewId.toJS, div as JSAny);
        } catch (_) {}
      });
    }

    return HtmlElementView(viewType: viewId);
  }

  static void setZoom(String viewId, double zoom) {
    try {
      _jsCamSetZoom(viewId.toJS, zoom.toJS);
    } catch (_) {}
  }

  static void setExposure(String viewId, double ev) {
    try {
      _jsCamSetExposure(viewId.toJS, ev.toJS);
    } catch (_) {}
  }

  static String captureBase64(String viewId) {
    try {
      return _jsCamCapture(viewId.toJS).toDart;
    } catch (_) {
      return '';
    }
  }

  static void unmount(String viewId) {
    try {
      _jsCamUnmount(viewId.toJS);
    } catch (_) {}
  }
}
