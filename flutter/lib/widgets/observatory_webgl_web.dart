// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:convert';
import 'dart:html' as html;
import 'dart:js_interop';
import 'dart:ui_web' as ui_web;

import 'package:flutter/material.dart';

@JS('WeerWiObservatory3D.isSupported')
external bool _jsObs3dIsSupported();

@JS('WeerWiObservatory3D.setTapHandler')
external void _jsObs3dSetTapHandler(JSFunction callback);

@JS('WeerWiObservatory3D.mountOrUpdate')
external bool _jsObs3dMountOrUpdate(JSString containerId, JSAny containerEl, JSString payloadJson);

@JS('WeerWiObservatory3D.zoom')
external void _jsObs3dZoom(JSString containerId, JSNumber factor);

@JS('WeerWiObservatory3D.unmount')
external void _jsObs3dUnmount(JSString containerId);

/// Pont WebGL Three.js sur Flutter Web via `dart:js_interop` moderne (0 erreur/warning analyzer).
class ObservatoryWebGlBridge {
  static final Set<String> _registeredFactories = <String>{};
  static final Map<String, html.DivElement> _containers = <String, html.DivElement>{};
  static final Map<String, String> _lastPayloads = <String, String>{};

  static bool get isSupported {
    try {
      return _jsObs3dIsSupported();
    } catch (_) {
      return false;
    }
  }

  static Widget? buildView({
    required String viewId,
    required Map<String, dynamic> scenePayload,
    required bool occluded,
    required void Function(String isoCode, double lat, double lon) onCountryTap,
  }) {
    if (!isSupported) return null;

    try {
      final JSFunction jsCb = ((JSString iso, JSNumber lat, JSNumber lon) {
        final code = iso.toDart;
        if (code.isNotEmpty) {
          onCountryTap(code.toUpperCase(), lat.toDartDouble, lon.toDartDouble);
        }
      }).toJS;
      _jsObs3dSetTapHandler(jsCb);
    } catch (_) {}

    if (!_registeredFactories.contains(viewId)) {
      final div = html.DivElement()
        ..id = 'weerwi-three-$viewId'
        ..style.width = '100%'
        ..style.height = '100%'
        ..style.overflow = 'hidden'
        ..style.borderRadius = '20px';
      _containers[viewId] = div;
      ui_web.platformViewRegistry.registerViewFactory(viewId, (int _) => div);
      _registeredFactories.add(viewId);
    }

    final container = _containers[viewId];
    if (container != null) {
      container.style.visibility = occluded ? 'hidden' : 'visible';
      container.style.pointerEvents = occluded ? 'none' : 'auto';
      final encoded = jsonEncode(scenePayload);
      if (_lastPayloads[viewId] != encoded) {
        _lastPayloads[viewId] = encoded;
        Future<void>.delayed(const Duration(milliseconds: 16), () {
          try {
            _jsObs3dMountOrUpdate(viewId.toJS, container as JSAny, encoded.toJS);
          } catch (_) {}
        });
      }
    }

    if (occluded) {
      return const SizedBox.shrink();
    }
    return HtmlElementView(viewType: viewId);
  }

  static void zoom(String viewId, double factor) {
    try {
      _jsObs3dZoom(viewId.toJS, factor.toJS);
    } catch (_) {}
  }

  static void unmount(String viewId) {
    _lastPayloads.remove(viewId);
    try {
      _jsObs3dUnmount(viewId.toJS);
    } catch (_) {}
  }
}
