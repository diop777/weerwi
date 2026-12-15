import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../admob_service.dart';
import '../cosmic.dart';
import '../data.dart';
import '../i18n.dart';
import 'hilal_camera_bridge.dart';
import 'smart_alerts_and_pro.dart';

/// Caméra Télescope Hilal Ultra-Moderne (Zoom 1× à 30×, Réticule Astronomique,
/// Coupure Anti-Écran en temps réel, Analyse IA & Diffusion Nationale par Pays).
class WeerWiHilalCameraModal extends StatefulWidget {
  final City city;
  final DateTime date;
  final String lang;
  final String reporterName;
  final bool isPro;
  final double? moonAzDeg;
  final double? moonAltDeg;
  final VoidCallback onClose;
  final void Function(Map<String, dynamic> photoRecord)? onBroadcastSuccess;

  const WeerWiHilalCameraModal({
    super.key,
    required this.city,
    required this.date,
    required this.lang,
    required this.reporterName,
    required this.isPro,
    this.moonAzDeg,
    this.moonAltDeg,
    required this.onClose,
    this.onBroadcastSuccess,
  });

  @override
  State<WeerWiHilalCameraModal> createState() => _WeerWiHilalCameraModalState();
}

class _WeerWiHilalCameraModalState extends State<WeerWiHilalCameraModal> {
  static int _camSeq = 0;
  late final String _viewId;

  double _zoom = 10.0;
  double _exposure = 1.15;
  bool _antiFraudBlocked = false;
  double _clientScreenScore = 0.0;
  double? _pitchDeg;
  String _blockReason = '';
  bool _hasRealCamera = false;
  bool _analyzing = false;
  Map<String, dynamic>? _analysisResult;

  String _tr(String fr, String en) => translateUi(widget.lang, fr, en);

  @override
  void initState() {
    super.initState();
    _camSeq++;
    _viewId = 'weerwi-hilal-telescope-$_camSeq';
  }

  @override
  void dispose() {
    HilalCameraBridge.unmount(_viewId);
    super.dispose();
  }

  void _setZoom(double z) {
    final nz = z.clamp(1.0, 30.0);
    setState(() => _zoom = nz);
    HilalCameraBridge.setZoom(_viewId, nz);
  }

  void _setExposure(double ev) {
    final nev = ev.clamp(0.8, 2.0);
    setState(() => _exposure = nev);
    HilalCameraBridge.setExposure(_viewId, nev);
  }

  Future<void> _captureAndAnalyze() async {
    if (_antiFraudBlocked || _analyzing) return;
    setState(() {
      _analyzing = true;
      _analysisResult = null;
    });

    final b64 = HilalCameraBridge.captureBase64(_viewId);
    if (b64.isEmpty) {
      if (!mounted) return;
      setState(() {
        _analyzing = false;
        _analysisResult = {
          'accepted': false,
          'status': 'camera_unavailable',
          'message': _tr(
            'Capteur photo arrière requis : autorisez l’accès à la caméra de votre téléphone en pointant directement vers le vrai ciel extérieur (aucun import depuis la galerie n’est autorisé).',
            'Rear camera sensor required: allow camera access on your phone and point directly at the real outdoor sky (gallery imports are disabled for anti-fraud).',
          ),
        };
      });
      return;
    }

    try {
      final res = await Api.hilalCameraCapture(
        imageBase64: b64,
        reporter: widget.reporterName,
        city: widget.city,
        date: widget.date,
        zoomLevel: _zoom,
        pitchDeg: _pitchDeg,
        clientScreenScore: _clientScreenScore,
        isPro: widget.isPro,
        lang: widget.lang,
      );
      if (!mounted) return;
      setState(() {
        _analyzing = false;
        _analysisResult = res;
      });
      if (res['accepted'] == true && res['record'] is Map<String, dynamic>) {
        widget.onBroadcastSuccess?.call(res['record'] as Map<String, dynamic>);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _analyzing = false;
        _analysisResult = {
          'accepted': false,
          'message': _tr(
            'Erreur réseau lors de l’analyse astronomique de la capture.',
            'Network error while analyzing the sky capture.',
          ),
        };
      });
    }
  }

  String _blockLabel() {
    switch (_blockReason) {
      case 'not_pointing_sky':
        return _tr(
          '🚫 CAMÉRA COUPÉE : Levez le téléphone vers le vrai ciel (pas vers le bas / un bureau).',
          '🚫 CAMERA CUT OFF: Raise your phone toward the real sky.',
        );
      case 'too_bright_indoor':
        return _tr(
          '🚫 CAMÉRA COUPÉE : Lumière intérieure ou écran trop lumineux détecté.',
          '🚫 CAMERA CUT OFF: Bright indoor light or screen detected.',
        );
      default:
        return _tr(
          '🚫 TRICHE / ÉCRAN DÉTECTÉ : Caméra coupée ! Filmez uniquement le vrai ciel extérieur.',
          '🚫 SCREEN FRAUD DETECTED: Camera cut off! Point only at the real outdoor sky.',
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final preview = HilalCameraBridge.buildPreview(
      viewId: _viewId,
      onGuardUpdate: (blocked, score, pitch, reason, hasCam) {
        if (!mounted) return;
        setState(() {
          _antiFraudBlocked = blocked;
          _clientScreenScore = score;
          _pitchDeg = pitch;
          _blockReason = reason;
          _hasRealCamera = hasCam;
        });
      },
    );

    final azTxt = widget.moonAzDeg != null ? '${widget.moonAzDeg!.toStringAsFixed(0)}°' : '265°';
    final altTxt = widget.moonAltDeg != null ? '${widget.moonAltDeg!.toStringAsFixed(1)}°' : '+6.0°';

    return Container(
      margin: const EdgeInsets.fromLTRB(10, 18, 10, 14),
      decoration: BoxDecoration(
        color: const Color(0xFF040714),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: _antiFraudBlocked ? kRed : kGold.withOpacity(0.55),
          width: 1.4,
        ),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.82), blurRadius: 30)],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Barre supérieure Télescope Hilal
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 11, 8, 8),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(colors: [kGoldDeep, kGold]),
                    boxShadow: [BoxShadow(color: kGold.withOpacity(0.35), blurRadius: 10)],
                  ),
                  child: const Icon(Icons.camera_enhance_rounded, color: kInk, size: 18),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _tr('CAMÉRA TÉLESCOPE HILAL', 'HILAL TELESCOPE CAMERA'),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.4,
                        ),
                      ),
                      Text(
                        '${widget.city.flag} ${widget.city.name} • ${_tr('Cible Lune :', 'Moon Target:')} Az $azTxt · Alt $altTxt',
                        style: const TextStyle(color: kCyan, fontSize: 10.3, fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: widget.onClose,
                  icon: const Icon(Icons.close_rounded, color: Colors.white70),
                ),
              ],
            ),
          ),

          // Viseur Télescope en Direct + Réticule + Bouclier Anti-Écran
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 11),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: SizedBox(
                height: 280,
                width: double.infinity,
                child: Stack(
                  children: [
                    // Flux caméra arrière en direct (ou fond télescope nocturne si pas de webcam sur PC)
                    Positioned.fill(
                      child: Container(
                        color: const Color(0xFF030612),
                        child: preview ?? const SizedBox.shrink(),
                      ),
                    ),

                    if (!_hasRealCamera)
                      Positioned.fill(
                        child: IgnorePointer(
                          child: Container(
                            decoration: const BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [Color(0xFF050A1F), Color(0xFF0E1D45), Color(0xFF422238)],
                              ),
                            ),
                            alignment: Alignment.center,
                            padding: const EdgeInsets.all(20),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.videocam_rounded, color: kGold.withOpacity(0.85), size: 34),
                                const SizedBox(height: 8),
                                Text(
                                  _tr(
                                    'Viseur Télescope en direct (${_zoom.toStringAsFixed(0)}×)',
                                    'Live Telescope Viewfinder (${_zoom.toStringAsFixed(0)}×)',
                                  ),
                                  style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w900),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  _tr(
                                    'Sur smartphone, la caméra arrière s’active automatiquement avec protection anti-écran (aucun import galerie).',
                                    'On smartphones, the rear camera activates automatically with anti-screen fraud protection (no gallery uploads).',
                                  ),
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(color: Colors.white60, fontSize: 10.8, height: 1.35),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),

                    // Réticule astronomique circulaire + repères de zoom
                    Positioned.fill(
                      child: IgnorePointer(
                        child: CustomPaint(
                          painter: _TelescopeReticlePainter(
                            zoom: _zoom,
                            blocked: _antiFraudBlocked,
                          ),
                        ),
                      ),
                    ),

                    // Bandeau Bouclier Anti-Triche en haut du viseur
                    Positioned(
                      left: 10,
                      right: 10,
                      top: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: (_antiFraudBlocked ? kRed : const Color(0xFF061529)).withOpacity(0.88),
                          borderRadius: BorderRadius.circular(11),
                          border: Border.all(
                            color: _antiFraudBlocked ? Colors.redAccent : kGreen.withOpacity(0.7),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              _antiFraudBlocked ? Icons.gpp_bad_rounded : Icons.verified_user_rounded,
                              color: _antiFraudBlocked ? Colors.white : kGreen,
                              size: 15,
                            ),
                            const SizedBox(width: 7),
                            Expanded(
                              child: Text(
                                _antiFraudBlocked
                                    ? _blockLabel()
                                    : _tr(
                                        '🛡️ Anti-Triche actif • Ciel réel uniquement (capture directe)',
                                        '🛡️ Anti-Fraud active • Real outdoor sky only (live sensor)',
                                      ),
                                style: TextStyle(
                                  color: _antiFraudBlocked ? Colors.white : kGreen,
                                  fontSize: 10.2,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    // Badge Zoom courant en bas à droite du viseur
                    Positioned(
                      right: 10,
                      bottom: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.black.withOpacity(0.72),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: kGold.withOpacity(0.6)),
                        ),
                        child: Text(
                          '🔭 ${_zoom.toStringAsFixed(1)}×',
                          style: const TextStyle(color: kGold, fontSize: 11.5, fontWeight: FontWeight.w900),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Paliers de Super-Zoom (1x, 3x, 10x, 20x, 30x) + Curseur de précision
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (final z in [1.0, 3.0, 10.0, 20.0, 30.0])
                      InkWell(
                        borderRadius: BorderRadius.circular(11),
                        onTap: () => _setZoom(z),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                          decoration: BoxDecoration(
                            gradient: (_zoom - z).abs() < 0.6
                                ? const LinearGradient(colors: [kGoldDeep, kGold])
                                : null,
                            color: (_zoom - z).abs() < 0.6 ? null : Colors.white.withOpacity(0.06),
                            borderRadius: BorderRadius.circular(11),
                            border: Border.all(
                              color: (_zoom - z).abs() < 0.6 ? kGold : Colors.white12,
                            ),
                          ),
                          child: Text(
                            '${z.toInt()}×',
                            style: TextStyle(
                              color: (_zoom - z).abs() < 0.6 ? kInk : Colors.white70,
                              fontSize: 11,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    const Text('1×', style: TextStyle(color: Colors.white54, fontSize: 10, fontWeight: FontWeight.w700)),
                    Expanded(
                      child: SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          trackHeight: 3.2,
                          activeTrackColor: kGold,
                          inactiveTrackColor: Colors.white12,
                          thumbColor: kGold,
                          thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                        ),
                        child: Slider(
                          value: _zoom,
                          min: 1.0,
                          max: 30.0,
                          onChanged: _setZoom,
                        ),
                      ),
                    ),
                    const Text('30×', style: TextStyle(color: kGold, fontSize: 10.5, fontWeight: FontWeight.w900)),
                    const SizedBox(width: 8),
                    InkWell(
                      borderRadius: BorderRadius.circular(9),
                      onTap: () => _setExposure(_exposure > 1.35 ? 1.0 : 1.55),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: _exposure > 1.35 ? kCyan.withOpacity(0.22) : Colors.white.withOpacity(0.06),
                          borderRadius: BorderRadius.circular(9),
                          border: Border.all(color: _exposure > 1.35 ? kCyan : Colors.white12),
                        ),
                        child: Text(
                          _tr('☀️ Nuit+', '☀️ Night+'),
                          style: TextStyle(
                            color: _exposure > 1.35 ? kCyan : Colors.white70,
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Résultat de l'analyse IA + NASA DE421 (si capture effectuée)
          if (_analysisResult != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 2, 12, 8),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: (_analysisResult!['accepted'] == true ? kGreen : kRed).withOpacity(0.14),
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(
                    color: (_analysisResult!['accepted'] == true ? kGreen : kRed).withOpacity(0.6),
                  ),
                ),
                child: Text(
                  (_analysisResult!['message'] as String?) ?? '',
                  style: TextStyle(
                    color: _analysisResult!['accepted'] == true ? kGreen : const Color(0xFFFCA5A5),
                    fontSize: 11.2,
                    fontWeight: FontWeight.w800,
                    height: 1.35,
                  ),
                ),
              ),
            ),

          // Bouton Déclencheur Télescope (coupé automatiquement si triche/écran détecté)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
            child: SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: _antiFraudBlocked ? Colors.grey.shade800 : kGold,
                  foregroundColor: _antiFraudBlocked ? Colors.white54 : kInk,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
                onPressed: (_antiFraudBlocked || _analyzing) ? null : _captureAndAnalyze,
                icon: _analyzing
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2, color: kInk),
                      )
                    : Icon(_antiFraudBlocked ? Icons.no_photography_rounded : Icons.camera_alt_rounded, size: 19),
                label: Text(
                  _antiFraudBlocked
                      ? _tr('Caméra coupée (Écran détecté)', 'Camera Cut Off (Screen Detected)')
                      : (_analyzing
                          ? _tr('Analyse IA du ciel & NASA DE421…', 'Analyzing Sky with AI & NASA DE421…')
                          : _tr('Capturer le ciel & Diffuser au pays', 'Capture Sky & Broadcast to Country')),
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TelescopeReticlePainter extends CustomPainter {
  final double zoom;
  final bool blocked;

  const _TelescopeReticlePainter({required this.zoom, required this.blocked});

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width * 0.5, size.height * 0.5);
    final r = math.min(size.width, size.height) * 0.30;
    final col = blocked ? Colors.redAccent : kGold;
    final p = Paint()
      ..color = col.withOpacity(0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas.drawCircle(c, r, p);
    canvas.drawCircle(c, r * 0.42, p..color = col.withOpacity(0.32));
    // Croix de visée centrale
    canvas.drawLine(Offset(c.dx - r - 10, c.dy), Offset(c.dx - 12, c.dy), p);
    canvas.drawLine(Offset(c.dx + 12, c.dy), Offset(c.dx + r + 10, c.dy), p);
    canvas.drawLine(Offset(c.dx, c.dy - r - 10), Offset(c.dx, c.dy - 12), p);
    canvas.drawLine(Offset(c.dx, c.dy + 12), Offset(c.dx, c.dy + r + 10), p);
  }

  @override
  bool shouldRepaint(covariant _TelescopeReticlePainter old) => old.zoom != zoom || old.blocked != blocked;
}

/// Visionneuse Officielle de Photo Hilal Diffusée dans tout le Pays (ouverte au clic sur la notification photo).
class WeerWiHilalPhotoViewerModal extends StatelessWidget {
  final Map<String, dynamic> photoRecord;
  final String lang;
  final VoidCallback onClose;

  const WeerWiHilalPhotoViewerModal({
    super.key,
    required this.photoRecord,
    required this.lang,
    required this.onClose,
  });

  String _tr(String fr, String en) => translateUi(lang, fr, en);

  @override
  Widget build(BuildContext context) {
    final photoUrl = (photoRecord['photo_url'] as String?) ?? '';
    final fullUrl = photoUrl.startsWith('http') ? photoUrl : Api.buildUri(photoUrl).toString();
    final city = (photoRecord['city'] as String?) ?? '';
    final cc = (photoRecord['country_code'] as String?) ?? '';
    final reporter = (photoRecord['reporter'] as String?) ?? _tr('Observateur', 'Observer');
    final zoom = (photoRecord['zoom_level'] as num?)?.toDouble() ?? 10.0;
    final conf = (photoRecord['ai_confidence'] as num?)?.toInt() ?? 85;
    final exceeded = photoRecord['exceeded_model'] == true;
    final reason = (photoRecord['reason'] as String?) ?? '';
    final dateIso = (photoRecord['date_iso'] as String?) ?? '';

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 24, 12, 16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF121A42), Color(0xFF060A1E)],
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: kGold.withOpacity(0.55), width: 1.3),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.8), blurRadius: 28)],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
            child: Row(
              children: [
                const Text('📸', style: TextStyle(fontSize: 20)),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _tr('CAPTURE HILAL VÉRIFIÉE ($cc)', 'VERIFIED HILAL CAPTURE ($cc)'),
                        style: const TextStyle(color: kGold, fontSize: 12.5, fontWeight: FontWeight.w900),
                      ),
                      Text(
                        '$city • $dateIso • ${_tr('Par', 'By')} $reporter',
                        style: const TextStyle(color: Colors.white70, fontSize: 10.8, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: _tr('Partager sur WhatsApp', 'Share on WhatsApp'),
                  onPressed: () => WeerWiViralShare.shareHilalPhoto(photoRecord, lang: lang),
                  icon: const Icon(Icons.share_rounded, color: kGold, size: 20),
                ),
                IconButton(
                  onPressed: onClose,
                  icon: const Icon(Icons.close_rounded, color: Colors.white70),
                ),
              ],
            ),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      color: Colors.black,
                      height: 240,
                      width: double.infinity,
                      child: Image.network(
                        fullUrl,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Center(
                          child: Text(
                            _tr('Aperçu photo Hilal ($city)', 'Hilal photo preview ($city)'),
                            style: const TextStyle(color: Colors.white60, fontSize: 12),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      Pill('🔭 Zoom ${zoom.toStringAsFixed(0)}×', kGold),
                      Pill('🤖 IA $conf%', kCyan),
                      Pill(_tr('🛡️ Anti-Triche OK', '🛡️ Anti-Fraud OK'), kGreen),
                      if (exceeded)
                        Pill(_tr('⭐ Observation terrain', '⭐ Field Sighting'), kOrange),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.05),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Colors.white12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _tr('POURQUOI CETTE PHOTO A ÉTÉ DIFFUSÉE DANS LE PAYS', 'WHY THIS PHOTO WAS BROADCAST NATIONWIDE'),
                          style: const TextStyle(color: kGold, fontSize: 9.8, fontWeight: FontWeight.w900),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          reason.isNotEmpty
                              ? reason
                              : _tr(
                                  'Un observateur situé à $city a capturé le croissant lunaire en direct. La photo a passé le contrôle anti-écran et la validation NASA DE421 avant d’être partagée avec tous les utilisateurs du pays.',
                                  'An observer in $city captured the lunar crescent live. The photo passed anti-screen verification and NASA DE421 cross-checks before being broadcast nationwide.',
                                ),
                          style: const TextStyle(color: Colors.white, fontSize: 11.8, height: 1.4),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  WeerWiInlineAdCard(lang: lang, placementTag: 'hilal_photo_viewer'),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
