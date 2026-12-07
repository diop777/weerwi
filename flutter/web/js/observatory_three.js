/**
 * WeerWi — Observatoire Astronomique 3D (moteur WebGL Three.js r128).
 *
 * Rendu photoréaliste piloté par les éphémérides NASA JPL DE421 calculées côté serveur :
 *  - Terre : textures NASA (jour, lumières nocturnes, spéculaire océans) + shader jour/nuit
 *    avec terminateur doux, crépuscule, reflets océaniques et halo atmosphérique.
 *  - Calque scientifique : zones de visibilité du croissant (Odeh / Yallop) lissées + frontières des pays.
 *  - Lune texturée éclairée par la direction réelle du Soleil (phase exacte).
 *  - Mode Système : rotation sidérale réelle (GMST), orbite lunaire DE421 sur 28 jours, nuages.
 *
 * Optimisations mobiles : rendu à la demande (0 GPU à l'arrêt), textures chargées progressivement
 * (repli procédural instantané), pixel ratio et maillage adaptés aux appareils modestes.
 */
(function () {
  'use strict';

  var TEX_BASE = 'js/tex/';
  var geoJsonData = null;
  var geoJsonLoading = false;
  var geoWaiters = [];
  var instances = new Map();

  var LOW_END = (navigator.hardwareConcurrency || 4) <= 4 || /Android [4-8]\./.test(navigator.userAgent);

  // ─────────────────────────── Données géographiques ───────────────────────────
  function loadGeoJson(cb) {
    if (geoJsonData) { cb(geoJsonData); return; }
    geoWaiters.push(cb);
    if (geoJsonLoading) return;
    geoJsonLoading = true;
    fetch('js/world_countries.geojson')
      .then(function (r) { return r.json(); })
      .then(function (d) {
        geoJsonData = d;
        var w = geoWaiters.slice(); geoWaiters = [];
        w.forEach(function (fn) { try { fn(d); } catch (_) {} });
      })
      .catch(function () { geoJsonLoading = false; });
  }

  function pointInRing(lon, lat, ring) {
    var inside = false;
    for (var i = 0, j = ring.length - 1; i < ring.length; j = i++) {
      var xi = ring[i][0], yi = ring[i][1], xj = ring[j][0], yj = ring[j][1];
      if (((yi > lat) !== (yj > lat)) && (lon < (xj - xi) * (lat - yi) / ((yj - yi) || 1e-9) + xi)) inside = !inside;
    }
    return inside;
  }

  function findCountryAtLatLon(lat, lon, catalog) {
    if (geoJsonData && geoJsonData.features) {
      for (var i = 0; i < geoJsonData.features.length; i++) {
        var f = geoJsonData.features[i];
        var iso = (f.properties && f.properties.iso_a2) || '';
        if (!iso || iso === '-99' || !f.geometry) continue;
        var g = f.geometry;
        if (g.type === 'Polygon') {
          if (pointInRing(lon, lat, g.coordinates[0])) return iso;
        } else if (g.type === 'MultiPolygon') {
          for (var p = 0; p < g.coordinates.length; p++) {
            if (pointInRing(lon, lat, g.coordinates[p][0])) return iso;
          }
        }
      }
    }
    // Micro-États et îles (Cap-Vert, Comores, Maldives, Bahreïn, Singapour…) : capitale la plus proche
    if (Array.isArray(catalog)) {
      var best = null, bestD2 = 64.0;
      for (var k = 0; k < catalog.length; k++) {
        var c = catalog[k];
        var dLat = c.lat - lat, dLon = c.lon - lon;
        if (dLon > 180) dLon -= 360; if (dLon < -180) dLon += 360;
        var d2 = dLat * dLat + dLon * dLon;
        if (d2 < bestD2) { bestD2 = d2; best = c.code; }
      }
      return best;
    }
    return null;
  }

  // ─────────────────────────── Textures procédurales (repli instantané) ───────────────────────────
  function paintFallbackEarth(canvas, geo) {
    var w = canvas.width, h = canvas.height, ctx = canvas.getContext('2d');
    var ocean = ctx.createLinearGradient(0, 0, 0, h);
    ocean.addColorStop(0, '#0B2547'); ocean.addColorStop(0.5, '#0F3F78'); ocean.addColorStop(1, '#0B2547');
    ctx.fillStyle = ocean; ctx.fillRect(0, 0, w, h);
    if (!geo || !geo.features) return;
    var land = ctx.createLinearGradient(0, 0, 0, h);
    land.addColorStop(0.0, '#E5E9EE'); land.addColorStop(0.18, '#3E6B45'); land.addColorStop(0.36, '#B49A62');
    land.addColorStop(0.5, '#2F6B3F'); land.addColorStop(0.66, '#9C8655'); land.addColorStop(0.86, '#4B7351');
    land.addColorStop(1.0, '#F1F4F7');
    ctx.fillStyle = land;
    geo.features.forEach(function (f) { tracePolys(ctx, f.geometry, w, h); ctx.fill(); });
  }

  function tracePolys(ctx, g, w, h) {
    ctx.beginPath();
    if (!g) return;
    var polys = g.type === 'Polygon' ? [g.coordinates] : (g.type === 'MultiPolygon' ? g.coordinates : []);
    for (var p = 0; p < polys.length; p++) {
      for (var r = 0; r < polys[p].length; r++) {
        var ring = polys[p][r];
        for (var i = 0; i < ring.length; i++) {
          var x = ((ring[i][0] + 180) / 360) * w, y = ((90 - ring[i][1]) / 180) * h;
          if (i === 0) ctx.moveTo(x, y); else ctx.lineTo(x, y);
        }
        ctx.closePath();
      }
    }
  }

  /** Calque scientifique transparent : zones de visibilité lissées + frontières + pays sélectionné. */
  function paintOverlay(canvas, geo, st) {
    var w = canvas.width, h = canvas.height, ctx = canvas.getContext('2d');
    ctx.clearRect(0, 0, w, h);

    // 1. Zones de visibilité (grille 4°×5° → dégradés continus par interpolation bilinéaire + flou)
    var grid = st && st.grid;
    if (st && st.showVisibility !== false && grid) {
      var zones = st.criterion === 'yallop' ? grid.yallop : grid.odeh;
      if (zones && zones.length === grid.rows * grid.cols) {
        var small = document.createElement('canvas');
        small.width = grid.cols; small.height = grid.rows;
        var sctx = small.getContext('2d');
        var img = sctx.createImageData(grid.cols, grid.rows);
        for (var r = 0; r < grid.rows; r++) {
          var row = grid.rows - 1 - r; // nord en haut
          for (var c = 0; c < grid.cols; c++) {
            var z = zones.charCodeAt(r * grid.cols + c), o = (row * grid.cols + c) * 4;
            var col = z === 65 ? [16, 205, 135, 205] : z === 66 ? [250, 204, 21, 190] : z === 67 ? [249, 115, 22, 175] : [0, 0, 0, 0];
            img.data[o] = col[0]; img.data[o + 1] = col[1]; img.data[o + 2] = col[2]; img.data[o + 3] = col[3];
          }
        }
        sctx.putImageData(img, 0, 0);
        var latTop = grid.lat_start + (grid.rows - 0.5) * grid.lat_step;
        var latBot = grid.lat_start - 0.5 * grid.lat_step;
        var lonW = grid.lon_start - 0.5 * grid.lon_step;
        var lonE = grid.lon_start + (grid.cols - 0.5) * grid.lon_step;
        var x0 = ((lonW + 180) / 360) * w, x1 = ((lonE + 180) / 360) * w;
        var y0 = ((90 - latTop) / 180) * h, y1 = ((90 - latBot) / 180) * h;
        ctx.save();
        ctx.imageSmoothingEnabled = true;
        if ('imageSmoothingQuality' in ctx) ctx.imageSmoothingQuality = 'high';
        [-w, 0, w].forEach(function (dx) { ctx.drawImage(small, x0 + dx, y0, x1 - x0, y1 - y0); });
        ctx.restore();
      }
    }

    // 2. Graticule discret (équateur, tropiques, méridiens)
    ctx.strokeStyle = 'rgba(255,255,255,0.07)';
    ctx.lineWidth = 1;
    for (var lon = -180; lon <= 180; lon += 30) {
      var gx = ((lon + 180) / 360) * w; ctx.beginPath(); ctx.moveTo(gx, 0); ctx.lineTo(gx, h); ctx.stroke();
    }
    [-23.44, 0, 23.44].forEach(function (lat) {
      var gy = ((90 - lat) / 180) * h;
      ctx.strokeStyle = lat === 0 ? 'rgba(255,255,255,0.16)' : 'rgba(255,214,107,0.12)';
      ctx.beginPath(); ctx.moveTo(0, gy); ctx.lineTo(w, gy); ctx.stroke();
    });

    // 3. Frontières des pays + pays sélectionné
    if (geo && geo.features) {
      var sel = (st && st.selectedCountryCode) || '';
      ctx.lineJoin = 'round';
      geo.features.forEach(function (f) {
        var iso = (f.properties && f.properties.iso_a2) || '';
        tracePolys(ctx, f.geometry, w, h);
        if (iso === sel) {
          ctx.fillStyle = 'rgba(255,213,107,0.28)'; ctx.fill();
          ctx.strokeStyle = 'rgba(255,213,107,0.95)'; ctx.lineWidth = 2.0; ctx.stroke();
        } else {
          ctx.strokeStyle = 'rgba(235,245,255,0.36)'; ctx.lineWidth = 0.75; ctx.stroke();
        }
      });
    }
  }

  function glowTexture(inner, mid, outer) {
    var s = 256, c = document.createElement('canvas'); c.width = s; c.height = s;
    var ctx = c.getContext('2d'), g = ctx.createRadialGradient(s / 2, s / 2, 2, s / 2, s / 2, s / 2);
    g.addColorStop(0, inner); g.addColorStop(0.22, mid); g.addColorStop(1, outer);
    ctx.fillStyle = g; ctx.fillRect(0, 0, s, s);
    return new THREE.CanvasTexture(c);
  }

  // ─────────────────────────── Shaders ───────────────────────────
  var EARTH_VS = [
    'varying vec2 vUv; varying vec3 vN; varying vec3 vP;',
    'void main(){ vUv = uv; vec4 wp = modelMatrix * vec4(position,1.0); vP = wp.xyz;',
    ' vN = normalize(mat3(modelMatrix) * normal); gl_Position = projectionMatrix * viewMatrix * wp; }'
  ].join('\n');

  var EARTH_FS = [
    'uniform sampler2D dayMap; uniform sampler2D nightMap; uniform sampler2D specMap; uniform sampler2D overlayMap;',
    'uniform vec3 sunDir; uniform float hasNight; uniform float hasSpec; uniform float overlayOpacity;',
    'varying vec2 vUv; varying vec3 vN; varying vec3 vP;',
    'void main(){',
    ' vec3 n = normalize(vN); vec3 L = normalize(sunDir); vec3 V = normalize(cameraPosition - vP);',
    ' float d = dot(n, L);',
    ' float dayMix = smoothstep(-0.10, 0.16, d);',
    ' vec3 day = texture2D(dayMap, vUv).rgb;',
    ' vec3 lit = day * (0.18 + 1.05 * clamp(d, 0.0, 1.0));',
    ' vec3 lights = texture2D(nightMap, vUv).rgb * hasNight;',
    ' vec3 night = day * 0.16 + lights * vec3(1.0, 0.80, 0.52) * 1.6;',
    ' vec3 col = mix(night, lit, dayMix);',
    ' float s = hasSpec > 0.5 ? texture2D(specMap, vUv).r : 0.25;',
    ' vec3 H = normalize(L + V); col += vec3(1.0, 0.96, 0.88) * pow(max(dot(n, H), 0.0), 36.0) * s * 0.65 * dayMix;',
    ' col += vec3(0.95, 0.42, 0.12) * exp(-pow(d / 0.085, 2.0)) * 0.22;',
    ' vec4 ov = texture2D(overlayMap, vUv);',
    ' col = mix(col, ov.rgb, ov.a * overlayOpacity);',
    ' float fr = pow(1.0 - max(dot(n, V), 0.0), 3.0);',
    ' col += vec3(0.30, 0.60, 1.0) * fr * (0.18 + 0.55 * dayMix);',
    ' gl_FragColor = vec4(col, 1.0);',
    '}'
  ].join('\n');

  var ATMO_VS = [
    'varying vec3 vNv; varying vec3 vNw;',
    'void main(){ vNv = normalize(normalMatrix * normal); vNw = normalize(mat3(modelMatrix) * normal);',
    ' gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0); }'
  ].join('\n');

  var ATMO_FS = [
    'uniform vec3 sunDir; varying vec3 vNv; varying vec3 vNw;',
    'void main(){',
    ' float i = pow(max(0.0, 0.66 - dot(vNv, vec3(0.0, 0.0, 1.0))), 2.4);',
    ' float sunF = 0.30 + 0.70 * smoothstep(-0.35, 0.55, dot(normalize(vNw), normalize(sunDir)));',
    ' gl_FragColor = vec4(vec3(0.32, 0.64, 1.0) * i * 1.7 * sunF, i * sunF);',
    '}'
  ].join('\n');

  // ─────────────────────────── Instance de scène ───────────────────────────
  function createInstance(containerId, el) {
    if (typeof THREE === 'undefined') return null;
    var width = Math.max(240, el.clientWidth || 360), height = Math.max(220, el.clientHeight || 360);

    var renderer = new THREE.WebGLRenderer({ antialias: !LOW_END, alpha: false, preserveDrawingBuffer: true, powerPreference: 'high-performance' });
    renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, LOW_END ? 1.5 : 2));
    renderer.setSize(width, height);
    renderer.setClearColor(0x03050F, 1);
    var dom = renderer.domElement;
    dom.style.cssText = 'width:100%;height:100%;display:block;touch-action:none;outline:none;';
    el.innerHTML = '';
    el.appendChild(dom);

    var scene = new THREE.Scene();
    var camera = new THREE.PerspectiveCamera(38, width / height, 0.05, 600);
    var maxAniso = renderer.capabilities.getMaxAnisotropy ? Math.min(8, renderer.capabilities.getMaxAnisotropy()) : 1;

    // Champ d'étoiles (2 couches, couleurs stellaires réalistes)
    (function addStars() {
      var n = LOW_END ? 1400 : 2600, pos = new Float32Array(n * 3), col = new Float32Array(n * 3);
      var tints = [[0.78, 0.86, 1.0], [1.0, 1.0, 1.0], [1.0, 0.94, 0.82], [1.0, 0.82, 0.68]];
      for (var i = 0; i < n; i++) {
        var r = 160 + Math.random() * 160, th = Math.random() * Math.PI * 2, ph = Math.acos(2 * Math.random() - 1);
        pos[i * 3] = r * Math.sin(ph) * Math.cos(th); pos[i * 3 + 1] = r * Math.cos(ph); pos[i * 3 + 2] = r * Math.sin(ph) * Math.sin(th);
        var t = tints[(Math.random() * tints.length) | 0], b = 0.45 + Math.random() * 0.55;
        col[i * 3] = t[0] * b; col[i * 3 + 1] = t[1] * b; col[i * 3 + 2] = t[2] * b;
      }
      var g = new THREE.BufferGeometry();
      g.setAttribute('position', new THREE.BufferAttribute(pos, 3));
      g.setAttribute('color', new THREE.BufferAttribute(col, 3));
      scene.add(new THREE.Points(g, new THREE.PointsMaterial({ size: 0.9, vertexColors: true, sizeAttenuation: true, transparent: true, opacity: 0.95, depthWrite: false })));
    })();

    // Lumières (la Terre utilise son propre shader ; ces lumières éclairent la Lune et les nuages)
    var ambient = new THREE.AmbientLight(0x8899BB, 0.05); // lumière cendrée
    scene.add(ambient);
    var sunLight = new THREE.DirectionalLight(0xFFF6E5, 1.9);
    scene.add(sunLight);

    // Soleil
    var sunGroup = new THREE.Group();
    sunGroup.add(new THREE.Mesh(new THREE.SphereGeometry(0.55, 32, 24), new THREE.MeshBasicMaterial({ color: 0xFFF8E1 })));
    var corona = new THREE.Sprite(new THREE.SpriteMaterial({
      map: glowTexture('rgba(255,250,230,1)', 'rgba(255,205,110,0.55)', 'rgba(255,140,40,0)'),
      transparent: true, blending: THREE.AdditiveBlending, depthWrite: false
    }));
    corona.scale.set(5.2, 5.2, 1); sunGroup.add(corona);
    var halo = new THREE.Sprite(new THREE.SpriteMaterial({
      map: glowTexture('rgba(255,220,150,0.35)', 'rgba(255,170,80,0.10)', 'rgba(255,120,40,0)'),
      transparent: true, blending: THREE.AdditiveBlending, depthWrite: false
    }));
    halo.scale.set(13, 13, 1); sunGroup.add(halo);
    scene.add(sunGroup);

    // Terre
    var segW = LOW_END ? 72 : 128, segH = LOW_END ? 48 : 96;
    var earthGroup = new THREE.Group();
    scene.add(earthGroup);

    var baseCanvas = document.createElement('canvas'); baseCanvas.width = 1024; baseCanvas.height = 512;
    paintFallbackEarth(baseCanvas, null);
    var baseTex = new THREE.CanvasTexture(baseCanvas);

    var overlayCanvas = document.createElement('canvas');
    overlayCanvas.width = 1024; overlayCanvas.height = 512;
    var overlayTex = new THREE.CanvasTexture(overlayCanvas);
    overlayTex.anisotropy = maxAniso;

    var blankTex = new THREE.DataTexture(new Uint8Array([0, 0, 0, 255]), 1, 1, THREE.RGBAFormat);
    blankTex.needsUpdate = true;

    var earthUniforms = {
      dayMap: { value: baseTex }, nightMap: { value: blankTex }, specMap: { value: blankTex }, overlayMap: { value: overlayTex },
      sunDir: { value: new THREE.Vector3(1, 0.1, 0) }, hasNight: { value: 0 }, hasSpec: { value: 0 }, overlayOpacity: { value: 1 }
    };
    var earthMesh = new THREE.Mesh(
      new THREE.SphereGeometry(1, segW, segH),
      new THREE.ShaderMaterial({ uniforms: earthUniforms, vertexShader: EARTH_VS, fragmentShader: EARTH_FS })
    );
    earthGroup.add(earthMesh);

    var cloudsMat = new THREE.MeshLambertMaterial({ transparent: true, opacity: 0.0, depthWrite: false });
    var clouds = new THREE.Mesh(new THREE.SphereGeometry(1.012, segW / 2, segH / 2), cloudsMat);
    clouds.visible = false;
    earthGroup.add(clouds);

    var atmoUniforms = { sunDir: { value: new THREE.Vector3(1, 0, 0) } };
    var atmo = new THREE.Mesh(
      new THREE.SphereGeometry(1.085, 64, 48),
      new THREE.ShaderMaterial({ uniforms: atmoUniforms, vertexShader: ATMO_VS, fragmentShader: ATMO_FS, side: THREE.BackSide, blending: THREE.AdditiveBlending, transparent: true, depthWrite: false })
    );
    earthGroup.add(atmo);

    // Repère de la ville sélectionnée (point lumineux + faisceau vertical)
    var pin = new THREE.Group();
    var pinGlow = new THREE.Sprite(new THREE.SpriteMaterial({
      map: glowTexture('rgba(255,236,170,1)', 'rgba(255,213,107,0.75)', 'rgba(255,213,107,0)'),
      transparent: true, blending: THREE.AdditiveBlending, depthWrite: false
    }));
    pinGlow.scale.set(0.11, 0.11, 1);
    pin.add(pinGlow);
    var beam = new THREE.Mesh(
      new THREE.CylinderGeometry(0.0035, 0.0035, 0.16, 8),
      new THREE.MeshBasicMaterial({ color: 0x5CE1E6, transparent: true, opacity: 0.9 })
    );
    beam.rotation.x = Math.PI / 2; beam.position.z = 0.08;
    pin.add(beam);
    earthGroup.add(pin);

    // Lune
    var moonMat = new THREE.MeshStandardMaterial({ color: 0xC9C6C0, roughness: 1, metalness: 0 });
    var moon = new THREE.Mesh(new THREE.SphereGeometry(0.2725, 64, 48), moonMat);
    scene.add(moon);

    // Orbite lunaire réelle + direction du Soleil (mode Système)
    var orbit = new THREE.Line(new THREE.BufferGeometry(), new THREE.LineBasicMaterial({ color: 0x5CE1E6, transparent: true, opacity: 0.55 }));
    orbit.visible = false; scene.add(orbit);
    var sunRay = new THREE.Line(new THREE.BufferGeometry(), new THREE.LineDashedMaterial({ color: 0xFFD56B, dashSize: 0.22, gapSize: 0.16, transparent: true, opacity: 0.45 }));
    sunRay.visible = false; scene.add(sunRay);

    var inst = {
      container: el, renderer: renderer, viewMode: 'globe',
      yaw: -0.3, pitch: 0.22, distance: 3.55, tYaw: -0.3, tPitch: 0.22, tDistance: 3.55,
      state: null, overlayKey: '', rafId: null, disposed: false
    };

    function frame() { if (!inst.disposed && inst.rafId === null) inst.rafId = requestAnimationFrame(tick); }

    // Chargement progressif des textures NASA (la scène reste utilisable pendant le chargement)
    var loader = new THREE.TextureLoader();
    function loadTex(name, onOk) {
      loader.load(TEX_BASE + name, function (t) { t.anisotropy = maxAniso; onOk(t); frame(); }, undefined, function () {});
    }
    loadTex('earth_atmos_2048.jpg', function (t) { earthUniforms.dayMap.value = t; });
    loadTex('earth_lights_2048.png', function (t) { earthUniforms.nightMap.value = t; earthUniforms.hasNight.value = 1; });
    loadTex('earth_specular_2048.jpg', function (t) { earthUniforms.specMap.value = t; earthUniforms.hasSpec.value = 1; });
    loadTex('moon_1024.jpg', function (t) { moonMat.map = t; moonMat.bumpMap = t; moonMat.bumpScale = 0.012; moonMat.color.set(0xFFFFFF); moonMat.needsUpdate = true; });
    loadTex('earth_clouds_1024.png', function (t) { cloudsMat.map = t; cloudsMat.alphaMap = t; cloudsMat.needsUpdate = true; });

    function geoToVec(lat, lon, r) {
      var p = lat * Math.PI / 180, l = lon * Math.PI / 180;
      return new THREE.Vector3(r * Math.cos(p) * Math.cos(l), r * Math.sin(p), -r * Math.cos(p) * Math.sin(l));
    }

    function placePin(lat, lon) {
      var v = geoToVec(lat, lon, 1.003);
      pin.position.copy(v);
      pin.lookAt(v.clone().multiplyScalar(2));
    }
    placePin(14.69, -17.44);

    function apply() {
      var st = inst.state;
      if (!st) return;
      var key = [st.date, st.criterion, st.showVisibility !== false ? 1 : 0, st.selectedCountryCode || '', geoJsonData ? 1 : 0,
        st.grid ? (st.grid.odeh || '').length : 0].join('|');
      if (key !== inst.overlayKey) {
        inst.overlayKey = key;
        paintOverlay(overlayCanvas, geoJsonData, st);
        overlayTex.needsUpdate = true;
      }
      if (typeof st.selectedLat === 'number') placePin(st.selectedLat, st.selectedLon);

      var c = st.celestial3d || {};
      var sunW, moonPos;
      if (inst.viewMode === 'system') {
        // Repère inertiel : la Terre tourne de l'angle sidéral réel (GMST)
        earthGroup.rotation.set(0, ((c.earth_spin_deg || 0) - (c.subsolar_lon != null ? 0 : 0)) * Math.PI / 180, 0);
        var sd = c.sun_icrf_dir || [1, 0, 0];
        sunW = new THREE.Vector3(sd[0], sd[1], sd[2]).normalize();
        var sc = 2.9 / 60.0, m = c.moon_icrf_er || [55, 3, 18];
        moonPos = new THREE.Vector3(m[0], m[1], m[2]).multiplyScalar(sc);
        moon.scale.setScalar(1.15);
        if (Array.isArray(c.orbit_ring_er) && c.orbit_ring_er.length > 8) {
          orbit.geometry.dispose();
          orbit.geometry = new THREE.BufferGeometry().setFromPoints(c.orbit_ring_er.map(function (p) { return new THREE.Vector3(p[0] * sc, p[1] * sc, p[2] * sc); }));
        }
        orbit.visible = true;
        sunRay.geometry.dispose();
        sunRay.geometry = new THREE.BufferGeometry().setFromPoints([new THREE.Vector3(), sunW.clone().multiplyScalar(14)]);
        sunRay.computeLineDistances();
        sunRay.visible = true;
        clouds.visible = true; cloudsMat.opacity = 0.55;
        earthUniforms.overlayOpacity.value = 0.35;
        sunGroup.position.copy(sunW.clone().multiplyScalar(16));
        // Corrige la direction solaire pour le shader dans le repère local tournant de la Terre
        var inv = new THREE.Matrix4().makeRotationY(-earthGroup.rotation.y);
        var sunLocal = sunW.clone().applyMatrix4(inv);
        var subsolar = c.sun_geo_dir ? new THREE.Vector3(c.sun_geo_dir[0], c.sun_geo_dir[1], c.sun_geo_dir[2]) : sunLocal;
        // Réaligne la rotation pour que le point subsolaire géographique fasse face au Soleil (cohérence exacte DE421)
        var a1 = Math.atan2(-subsolar.z, subsolar.x), a2 = Math.atan2(-sunW.z, sunW.x);
        earthGroup.rotation.y = a2 - a1;
      } else {
        // Repère géographique fixe : sélection tactile précise des pays
        earthGroup.rotation.set(0, 0, 0);
        var sg = c.sun_geo_dir || [1, 0.1, 0];
        sunW = new THREE.Vector3(sg[0], sg[1], sg[2]).normalize();
        var mg = c.moon_geo_dir || [-0.6, 0.2, 0.7];
        moonPos = new THREE.Vector3(mg[0], mg[1], mg[2]).normalize().multiplyScalar(2.6);
        moon.scale.setScalar(0.85);
        orbit.visible = false; sunRay.visible = false;
        clouds.visible = false; cloudsMat.opacity = 0;
        earthUniforms.overlayOpacity.value = 1.0;
        sunGroup.position.copy(sunW.clone().multiplyScalar(18));
      }
      moon.position.copy(moonPos);
      sunLight.position.copy(sunW.clone().multiplyScalar(50));
      // Direction solaire dans le repère monde pour les shaders (normales calculées en espace monde)
      earthUniforms.sunDir.value.copy(sunW);
      atmoUniforms.sunDir.value.copy(sunW);
    }

    function tick() {
      inst.rafId = null;
      if (inst.disposed) return;
      var wNow = el.clientWidth, hNow = el.clientHeight;
      if (wNow > 40 && hNow > 40) {
        var sz = renderer.getSize(new THREE.Vector2());
        if (Math.abs(sz.x - wNow) > 1 || Math.abs(sz.y - hNow) > 1) {
          renderer.setSize(wNow, hNow); camera.aspect = wNow / hNow; camera.updateProjectionMatrix();
        }
      }
      var k = 0.16;
      inst.yaw += (inst.tYaw - inst.yaw) * k;
      inst.pitch += (inst.tPitch - inst.pitch) * k;
      inst.distance += (inst.tDistance - inst.distance) * k;
      camera.position.set(
        inst.distance * Math.cos(inst.pitch) * Math.cos(inst.yaw),
        inst.distance * Math.sin(inst.pitch),
        -inst.distance * Math.cos(inst.pitch) * Math.sin(inst.yaw)
      );
      camera.lookAt(0, 0, 0);
      // Taille du repère indépendante du zoom
      pinGlow.scale.setScalar(0.035 * inst.distance);
      renderer.render(scene, camera);
      if (Math.abs(inst.tYaw - inst.yaw) > 5e-4 || Math.abs(inst.tPitch - inst.pitch) > 5e-4 || Math.abs(inst.tDistance - inst.distance) > 1e-3) frame();
    }

    function zoomLimits() { return inst.viewMode === 'system' ? [2.6, 16] : [1.45, 6.5]; }
    function setZoom(d) { var lim = zoomLimits(); inst.tDistance = Math.max(lim[0], Math.min(lim[1], d)); frame(); }

    // Interactions : 1 doigt = rotation, 2 doigts = zoom, tap = sélection du pays, molette = zoom
    var pointers = new Map(), dragging = false, moved = false, downX = 0, downY = 0, lastX = 0, lastY = 0, pinch0 = 0;
    dom.addEventListener('pointerdown', function (e) {
      try { dom.setPointerCapture(e.pointerId); } catch (_) {}
      pointers.set(e.pointerId, { x: e.clientX, y: e.clientY });
      if (pointers.size === 1) { dragging = true; moved = false; downX = lastX = e.clientX; downY = lastY = e.clientY; }
      else if (pointers.size === 2) { var p = Array.from(pointers.values()); pinch0 = Math.hypot(p[0].x - p[1].x, p[0].y - p[1].y); }
    });
    dom.addEventListener('pointermove', function (e) {
      if (!pointers.has(e.pointerId)) return;
      pointers.set(e.pointerId, { x: e.clientX, y: e.clientY });
      if (pointers.size === 2) {
        moved = true;
        var p = Array.from(pointers.values()), dist = Math.hypot(p[0].x - p[1].x, p[0].y - p[1].y);
        if (pinch0 > 10) { setZoom(inst.tDistance * Math.pow(pinch0 / Math.max(10, dist), 0.8)); pinch0 = dist; }
        return;
      }
      if (!dragging) return;
      var dx = e.clientX - lastX, dy = e.clientY - lastY;
      if (Math.hypot(e.clientX - downX, e.clientY - downY) > 6) moved = true;
      lastX = e.clientX; lastY = e.clientY;
      var f = 0.0055 * Math.min(1.4, inst.distance / 3.0);
      inst.tYaw -= dx * f;
      inst.tPitch = Math.max(-1.35, Math.min(1.35, inst.tPitch + dy * f));
      frame();
    });
    function end(e) {
      pointers.delete(e.pointerId);
      if (pointers.size > 0) return;
      var tap = dragging && !moved;
      dragging = false;
      if (!tap || inst.viewMode !== 'globe') return;
      var rect = dom.getBoundingClientRect();
      var ray = new THREE.Raycaster();
      ray.setFromCamera(new THREE.Vector2(((e.clientX - rect.left) / rect.width) * 2 - 1, -((e.clientY - rect.top) / rect.height) * 2 + 1), camera);
      var hit = ray.intersectObject(earthMesh, false);
      if (!hit.length) return;
      var lp = earthMesh.worldToLocal(hit[0].point.clone()).normalize();
      var lat = Math.asin(Math.max(-1, Math.min(1, lp.y))) * 180 / Math.PI, lon = Math.atan2(-lp.z, lp.x) * 180 / Math.PI;
      var iso = findCountryAtLatLon(lat, lon, inst.state && inst.state.countries);
      if (iso && typeof window.weerwiOnObservatoryCountryTap === 'function') window.weerwiOnObservatoryCountryTap(iso, lat, lon);
    }
    dom.addEventListener('pointerup', end);
    dom.addEventListener('pointercancel', end);
    dom.addEventListener('wheel', function (e) { e.preventDefault(); setZoom(inst.tDistance * (1 + e.deltaY * 0.0012)); }, { passive: false });

    inst.applyState = function (st) {
      var prevMode = inst.viewMode;
      inst.state = st;
      if (st.viewMode && st.viewMode !== inst.viewMode) {
        inst.viewMode = st.viewMode;
        inst.tDistance = inst.viewMode === 'system' ? 7.4 : 3.55;
        if (inst.viewMode === 'system') inst.tPitch = 0.42;
      }
      if (st.focusSelection && inst.viewMode === 'globe' && typeof st.selectedLat === 'number') {
        inst.tYaw = st.selectedLon * Math.PI / 180;
        inst.tPitch = Math.max(-1.1, Math.min(1.1, st.selectedLat * Math.PI / 180));
        if (prevMode === inst.viewMode) inst.tDistance = Math.min(Math.max(inst.tDistance, 3.25), 3.55);
      }
      apply();
      frame();
    };
    inst.zoomBy = function (f) { setZoom(inst.tDistance * f); };
    inst.dispose = function () {
      inst.disposed = true;
      if (inst.rafId !== null) cancelAnimationFrame(inst.rafId);
      renderer.dispose();
    };

    loadGeoJson(function (geo) {
      paintFallbackEarth(baseCanvas, geo);
      baseTex.needsUpdate = true;
      inst.overlayKey = '';
      apply();
      frame();
    });
    frame();
    return inst;
  }

  window.WeerWiObservatory3D = {
    setTapHandler: function (fn) { window.weerwiOnObservatoryCountryTap = fn; },
    isSupported: function () {
      try {
        if (typeof THREE === 'undefined') return false;
        var c = document.createElement('canvas');
        return !!(window.WebGLRenderingContext && (c.getContext('webgl') || c.getContext('experimental-webgl')));
      } catch (_) { return false; }
    },
    mountOrUpdate: function (id, el, payload) {
      var inst = instances.get(id);
      if (!inst || inst.container !== el) {
        if (inst) inst.dispose();
        inst = createInstance(id, el);
        if (!inst) return false;
        instances.set(id, inst);
      }
      if (payload) {
        try { inst.applyState(typeof payload === 'string' ? JSON.parse(payload) : payload); } catch (_) {}
      }
      return true;
    },
    zoom: function (id, f) { var i = instances.get(id); if (i) i.zoomBy(f); },
    unmount: function (id) { var i = instances.get(id); if (i) { i.dispose(); instances.delete(id); } }
  };
})();
