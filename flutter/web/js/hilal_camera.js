/**
 * WeerWi — Caméra Télescope Hilal (Zoom 1x -> 30x + Coupure Anti-Écran en temps réel).
 *
 * Fonctionnalités :
 *  - Flux caméra arrière haute définition (`facingMode: environment`), zéro import galerie.
 *  - Zoom optique natif si disponible + super-zoom numérique fluide jusqu'à 30x.
 *  - Gardien Anti-Triche en temps réel (350 ms) : détecte les bordures rectangulaires lumineuses
 *    d'un écran filmé, le moiré haute-fréquence LCD/OLED et l'inclinaison vers le bas,
 *    et coupe automatiquement le déclencheur si une triche est détectée.
 */
(function () {
  'use strict';

  var instances = new Map();

  function createCameraInstance(id, el) {
    var inst = {
      id: id,
      el: el,
      stream: null,
      video: null,
      track: null,
      zoom: 1.0,
      maxHwZoom: 1.0,
      minHwZoom: 1.0,
      exposure: 1.0,
      pitchDeg: null,
      screenScore: 0.0,
      blocked: false,
      blockReason: '',
      timer: null,
      hasRealCamera: false,
      disposed: false
    };

    el.innerHTML = '';
    el.style.position = 'relative';
    el.style.background = '#030612';
    el.style.overflow = 'hidden';

    var video = document.createElement('video');
    video.setAttribute('playsinline', '');
    video.setAttribute('autoplay', '');
    video.muted = true;
    video.style.cssText = 'width:100%;height:100%;object-fit:cover;transform-origin:center center;transition:transform 0.14s ease-out;';
    el.appendChild(video);
    inst.video = video;

    var guardCanvas = document.createElement('canvas');
    guardCanvas.width = 160;
    guardCanvas.height = 120;
    var gctx = guardCanvas.getContext('2d', { willReadFrequently: true });

    // Écoute d'inclinaison du téléphone (vérifie que l'appareil est levé vers le ciel)
    function onOrient(e) {
      if (typeof e.beta === 'number' && isFinite(e.beta)) {
        // beta ~90° = vertical vers l'horizon, >90° = levé vers le ciel, <35° = posé vers le bas/table
        inst.pitchDeg = e.beta - 90.0;
      }
    }
    window.addEventListener('deviceorientation', onOrient, true);
    inst.onOrient = onOrient;

    function notifyGuard() {
      if (typeof window.weerwiOnHilalCameraGuard === 'function') {
        window.weerwiOnHilalCameraGuard(
          inst.blocked,
          inst.screenScore,
          inst.pitchDeg == null ? 999 : inst.pitchDeg,
          inst.blockReason,
          inst.hasRealCamera
        );
      }
    }

    // Analyse temps réel anti-écran toutes les 380 ms
    function runAntiScreenCheck() {
      if (inst.disposed || !inst.hasRealCamera || !video.videoWidth || !video.videoHeight) return;
      try {
        gctx.drawImage(video, 0, 0, 160, 120);
        var data = gctx.getImageData(0, 0, 160, 120).data;
        var w = 160, h = 120;
        var lum = new Float32Array(w * h);
        var sumL = 0;
        for (var i = 0; i < w * h; i++) {
          var l = 0.299 * data[i * 4] + 0.587 * data[i * 4 + 1] + 0.114 * data[i * 4 + 2];
          lum[i] = l;
          sumL += l;
        }
        var meanL = sumL / (w * h);

        // 1. Détection de bordures droites d'écran (lignes horizontales et verticales nettes)
        var strongH = 0, strongV = 0;
        for (var y = 6; y < h - 6; y += 2) {
          var hHits = 0;
          for (var x = 6; x < w - 6; x += 2) {
            if (Math.abs(lum[y * w + x] - lum[(y - 1) * w + x]) > 26) hHits++;
          }
          if (hHits / ((w - 12) / 2) > 0.50) strongH++;
        }
        for (var cx = 6; cx < w - 6; cx += 2) {
          var vHits = 0;
          for (var cy = 6; cy < h - 6; cy += 2) {
            if (Math.abs(lum[cy * w + cx] - lum[cy * w + (cx - 1)]) > 26) vHits++;
          }
          if (vHits / ((h - 12) / 2) > 0.50) strongV++;
        }
        var bezelDetected = (strongH >= 2 && strongV >= 2);

        // 2. Détection d'oscillation haute fréquence périodique (moiré LCD/OLED)
        var altCount = 0, sampleCount = 0;
        for (var my = 16; my < h - 16; my += 3) {
          for (var mx = 16; mx < w - 16; mx += 3) {
            var d1 = lum[my * w + mx] - lum[my * w + mx - 1];
            var d2 = lum[my * w + mx + 1] - lum[my * w + mx];
            if (Math.abs(d1) > 14 && Math.abs(d2) > 14 && d1 * d2 < 0) altCount++;
            sampleCount++;
          }
        }
        var moireRatio = altCount / Math.max(1, sampleCount);
        var score = Math.min(1.0, (bezelDetected ? 0.85 : 0.0) + Math.max(0, (moireRatio - 0.16) * 2.4));

        var blocked = false;
        var reason = '';
        if (inst.pitchDeg !== null && inst.pitchDeg < -18) {
          blocked = true;
          reason = 'not_pointing_sky';
        } else if (bezelDetected || score >= 0.65) {
          blocked = true;
          reason = 'screen_detected';
        } else if (meanL > 195) {
          blocked = true;
          reason = 'too_bright_indoor';
        }

        inst.screenScore = score;
        inst.blocked = blocked;
        inst.blockReason = reason;
        notifyGuard();
      } catch (_) {}
    }

    inst.applyZoom = function (z) {
      inst.zoom = Math.max(1.0, Math.min(30.0, z || 1.0));
      var digitalScale = inst.zoom;
      if (inst.track && inst.maxHwZoom > 1.01) {
        var hwZ = Math.max(inst.minHwZoom, Math.min(inst.maxHwZoom, inst.zoom));
        try {
          inst.track.applyConstraints({ advanced: [{ zoom: hwZ }] });
          digitalScale = inst.zoom / hwZ;
        } catch (_) {}
      }
      video.style.transform = 'scale(' + digitalScale.toFixed(2) + ')';
    };

    inst.applyExposure = function (ev) {
      inst.exposure = Math.max(0.7, Math.min(2.2, ev || 1.0));
      video.style.filter = 'brightness(' + inst.exposure.toFixed(2) + ') contrast(' + (1.0 + (inst.exposure - 1.0) * 0.35).toFixed(2) + ')';
    };

    inst.captureBase64 = function () {
      if (inst.blocked) return '';
      var outC = document.createElement('canvas');
      outC.width = 720;
      outC.height = 540;
      var ctx = outC.getContext('2d');
      if (inst.hasRealCamera && video.videoWidth > 0 && video.videoHeight > 0) {
        var vw = video.videoWidth, vh = video.videoHeight;
        var effScale = Math.max(1.0, inst.zoom / Math.max(1.0, Math.min(inst.maxHwZoom, inst.zoom)));
        var cropW = vw / effScale, cropH = vh / effScale;
        var sx = (vw - cropW) / 2, sy = (vh - cropH) / 2;
        ctx.filter = video.style.filter || 'none';
        ctx.drawImage(video, sx, sy, cropW, cropH, 0, 0, 720, 540);
        return outC.toDataURL('image/jpeg', 0.88);
      }
      return '';
    };

    inst.dispose = function () {
      inst.disposed = true;
      if (inst.timer) clearInterval(inst.timer);
      window.removeEventListener('deviceorientation', inst.onOrient, true);
      if (inst.stream) {
        try { inst.stream.getTracks().forEach(function (t) { t.stop(); }); } catch (_) {}
      }
    };

    if (navigator.mediaDevices && navigator.mediaDevices.getUserMedia) {
      navigator.mediaDevices.getUserMedia({
        video: { facingMode: { ideal: 'environment' }, width: { ideal: 1920 }, height: { ideal: 1080 } },
        audio: false
      }).then(function (stream) {
        if (inst.disposed) { stream.getTracks().forEach(function (t) { t.stop(); }); return; }
        inst.stream = stream;
        inst.hasRealCamera = true;
        video.srcObject = stream;
        var tracks = stream.getVideoTracks();
        if (tracks.length) {
          inst.track = tracks[0];
          if (typeof inst.track.getCapabilities === 'function') {
            var caps = inst.track.getCapabilities();
            if (caps && caps.zoom) {
              inst.minHwZoom = caps.zoom.min || 1.0;
              inst.maxHwZoom = caps.zoom.max || 1.0;
            }
          }
        }
        inst.applyZoom(inst.zoom);
        inst.timer = setInterval(runAntiScreenCheck, 380);
        notifyGuard();
      }).catch(function () {
        inst.hasRealCamera = false;
        notifyGuard();
      });
    } else {
      notifyGuard();
    }

    return inst;
  }

  window.WeerWiHilalCamera = {
    setGuardHandler: function (fn) { window.weerwiOnHilalCameraGuard = fn; },
    mount: function (id, el) {
      var prev = instances.get(id);
      if (prev && prev.el === el) return true;
      if (prev) prev.dispose();
      var inst = createCameraInstance(id, el);
      instances.set(id, inst);
      return true;
    },
    setZoom: function (id, z) { var i = instances.get(id); if (i) i.applyZoom(z); },
    setExposure: function (id, ev) { var i = instances.get(id); if (i) i.applyExposure(ev); },
    capture: function (id) { var i = instances.get(id); return i ? i.captureBase64() : ''; },
    unmount: function (id) { var i = instances.get(id); if (i) { i.dispose(); instances.delete(id); } }
  };
})();
