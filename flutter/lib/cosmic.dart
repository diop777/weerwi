import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

// ─────────────────────────── Palette cosmique ───────────────────────────
const kGold = Color(0xFFFFD872);
const kGoldDeep = Color(0xFFFFB347);
const kCyan = Color(0xFF7DF9FF);
const kViolet = Color(0xFFA98BFF);
const kGreen = Color(0xFF6CFFB0);
const kOrange = Color(0xFFFFA45C);
const kRed = Color(0xFFFF6B81);
const kSpace = Color(0xFF02030A);
const kInk = Color(0xFF16112B);

/// Couleur associée à un niveau de visibilité renvoyé par l'API.
Color levelColor(String? level) {
  switch (level) {
    case 'good':
      return kGreen;
    case 'maybe':
      return kGold;
    case 'optical':
      return kOrange;
    default:
      return kRed;
  }
}

Color verdictColor(String? code) {
  switch (code) {
    case 'naked_eye':
      return kGreen;
    case 'naked_eye_possible':
      return kGold;
    case 'optical_only':
      return kOrange;
    default:
      return kRed;
  }
}

// ─────────────────────────── Widgets communs ───────────────────────────
class Glass extends StatelessWidget {
  final Widget child;
  final Color accent;
  final EdgeInsets padding;
  const Glass({super.key, required this.child, this.accent = Colors.white, this.padding = const EdgeInsets.all(20)});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [const Color(0xFF181D48).withOpacity(0.74), const Color(0xFF080A22).withOpacity(0.64)],
        ),
        border: Border.all(color: accent.withOpacity(0.25)),
        boxShadow: [BoxShadow(color: accent.withOpacity(0.08), blurRadius: 30, spreadRadius: 1)],
      ),
      child: child,
    );
  }
}

class SectionTitle extends StatelessWidget {
  final IconData? icon;
  final String text;
  final Color color;
  const SectionTitle(this.text, {super.key, this.icon, this.color = kGold});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        if (icon != null) ...[Icon(icon, color: color, size: 16), const SizedBox(width: 8)],
        Flexible(
          child: Text(text,
              style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 2)),
        ),
      ],
    );
  }
}

class Pill extends StatelessWidget {
  final String text;
  final Color color;
  final IconData? icon;
  const Pill(this.text, this.color, {super.key, this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withOpacity(0.14),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withOpacity(0.6)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 13, color: color), const SizedBox(width: 5)],
          Flexible(
            child: Text(text,
                style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.4)),
          ),
        ],
      ),
    );
  }
}

class LoadingBlock extends StatelessWidget {
  final String text;
  const LoadingBlock(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40),
      child: Column(
        children: [
          const SizedBox(width: 34, height: 34, child: CircularProgressIndicator(color: kGold, strokeWidth: 2.5)),
          const SizedBox(height: 14),
          Text(text, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white60, letterSpacing: 1)),
        ],
      ),
    );
  }
}

class ErrorBlock extends StatelessWidget {
  final String text;
  final VoidCallback? onRetry;
  final String retryLabel;
  const ErrorBlock(this.text, {super.key, this.onRetry, this.retryLabel = 'Retry / Réessayer'});

  @override
  Widget build(BuildContext context) {
    return Glass(
      accent: kRed,
      child: Row(
        children: [
          const Icon(Icons.wifi_tethering_error_rounded, color: kRed),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: const TextStyle(color: Colors.white))),
          if (onRetry != null)
            TextButton(onPressed: onRetry, child: Text(retryLabel, style: const TextStyle(color: kGold))),
        ],
      ),
    );
  }
}

// ═══════════════════════════ CIEL ANIMÉ ═══════════════════════════
class _Star {
  final double x, y, r, phase, speed, depth;
  final bool band;
  final Color color;
  const _Star(this.x, this.y, this.r, this.phase, this.speed, this.depth, this.band, this.color);
}

class CosmicBackground extends StatefulWidget {
  const CosmicBackground({super.key});

  @override
  State<CosmicBackground> createState() => _CosmicBackgroundState();
}

class _CosmicBackgroundState extends State<CosmicBackground> with SingleTickerProviderStateMixin {
  late final AnimationController _ticker;
  final Stopwatch _clock = Stopwatch()..start();
  late final List<_Star> _stars;

  @override
  void initState() {
    super.initState();
    _ticker = AnimationController(vsync: this, duration: const Duration(seconds: 1))..repeat();
    final rnd = math.Random(7);
    const palette = [Colors.white, Color(0xFFCFE3FF), Color(0xFFFFF1C9), Color(0xFFBFD4FF), Color(0xFFFFD6E8)];
    _stars = [
      for (int i = 0; i < 260; i++)
        () {
          final depth = rnd.nextDouble();
          return _Star(rnd.nextDouble(), rnd.nextDouble(), 0.4 + depth * depth * 1.9, rnd.nextDouble() * math.pi * 2,
              0.5 + rnd.nextDouble() * 2.5, depth, false, palette[rnd.nextInt(palette.length)]);
        }(),
      for (int i = 0; i < 180; i++)
        () {
          final g = (rnd.nextDouble() + rnd.nextDouble() + rnd.nextDouble()) / 3 - 0.5;
          return _Star(rnd.nextDouble(), g, 0.3 + rnd.nextDouble() * 0.8, rnd.nextDouble() * math.pi * 2,
              0.8 + rnd.nextDouble() * 2, rnd.nextDouble() * 0.6, true, palette[rnd.nextInt(palette.length)]);
        }(),
    ];
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _ticker,
        builder: (context, _) =>
            CustomPaint(size: Size.infinite, painter: SkyPainter(_clock.elapsedMilliseconds / 1000.0, _stars)),
      ),
    );
  }
}

class SkyPainter extends CustomPainter {
  final double t;
  final List<_Star> stars;
  SkyPainter(this.t, this.stars);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF01020A), Color(0xFF060A26), Color(0xFF120D38), Color(0xFF2B1542)],
          stops: [0, 0.45, 0.8, 1],
        ).createShader(rect),
    );

    void nebula(double cx, double cy, double rad, Color c, double op) {
      final center = Offset(cx, cy);
      canvas.drawCircle(
          center,
          rad,
          Paint()
            ..shader = RadialGradient(colors: [c.withOpacity(op), c.withOpacity(0)])
                .createShader(Rect.fromCircle(center: center, radius: rad)));
    }

    final m = math.max(w, h);
    nebula(w * 0.12 + math.sin(t * 0.05) * 30, h * 0.22, m * 0.42, const Color(0xFF6B3FD9), 0.22);
    nebula(w * 0.88, h * 0.12 + math.cos(t * 0.04) * 30, m * 0.32, const Color(0xFF1FA2C4), 0.16);
    nebula(w * 0.72 + math.cos(t * 0.03) * 25, h * 0.62, m * 0.45, const Color(0xFFB0367A), 0.11);
    nebula(w * 0.25, h * 0.88, m * 0.38, const Color(0xFF2D5BFF), 0.10);

    const angle = -0.42;
    canvas.save();
    canvas.translate(w / 2, h * 0.42);
    canvas.rotate(angle);
    canvas.drawOval(
        Rect.fromCenter(center: Offset.zero, width: m * 1.9, height: h * 0.16),
        Paint()
          ..color = const Color(0xFFDCD6FF).withOpacity(0.06)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 50));
    canvas.drawOval(
        Rect.fromCenter(center: Offset.zero, width: m * 1.5, height: h * 0.06),
        Paint()
          ..color = Colors.white.withOpacity(0.05)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 30));
    canvas.restore();

    final tanA = math.tan(angle);
    for (final s in stars) {
      double px, py;
      if (s.band) {
        px = (s.x * 1.4 - 0.2) * w;
        py = h * 0.42 + (px - w / 2) * tanA + s.y * h * 0.22;
      } else {
        px = ((s.x + t * 0.0012 * (0.2 + s.depth)) % 1.0) * w;
        py = s.y * h;
      }
      final tw = 0.55 + 0.45 * math.sin(t * s.speed + s.phase);
      final op = math.min(1.0, math.max(0.0, (0.25 + 0.75 * tw) * (0.35 + 0.65 * s.depth)));
      final pos = Offset(px, py);
      canvas.drawCircle(pos, s.r, Paint()..color = s.color.withOpacity(op));
      if (s.r > 1.55) {
        canvas.drawCircle(
            pos,
            s.r * 3.2,
            Paint()
              ..color = s.color.withOpacity(op * 0.28)
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4));
        final l = Paint()
          ..color = s.color.withOpacity(op * 0.55)
          ..strokeWidth = 0.6;
        final len = s.r * 4.5 * tw;
        canvas.drawLine(Offset(px - len, py), Offset(px + len, py), l);
        canvas.drawLine(Offset(px, py - len), Offset(px, py + len), l);
      }
    }
    _shootingStar(canvas, w, h, 5.5, 0);
    _shootingStar(canvas, w, h, 9.0, 1000);
  }

  void _shootingStar(Canvas canvas, double w, double h, double cycle, int seedOffset) {
    const dur = 1.3;
    final k = (t / cycle).floor();
    final local = t - k * cycle;
    if (local > dur) return;
    final rnd = math.Random(k + seedOffset);
    final start = Offset(w * (0.3 + rnd.nextDouble() * 0.7), h * rnd.nextDouble() * 0.45);
    final ang = math.pi * (0.72 + rnd.nextDouble() * 0.12);
    final dir = Offset(math.cos(ang), math.sin(ang));
    final prog = local / dur;
    final head = start + dir * (prog * w * 0.4);
    final fade = math.sin(prog * math.pi);
    final tail = head - dir * (150 * fade + 10);
    canvas.drawLine(
        tail,
        head,
        Paint()
          ..shader =
              ui.Gradient.linear(tail, head, [Colors.white.withOpacity(0), Colors.white.withOpacity(0.9 * fade)])
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round);
    canvas.drawCircle(
        head,
        2.4,
        Paint()
          ..color = Colors.white.withOpacity(fade)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3));
  }

  @override
  bool shouldRepaint(covariant SkyPainter old) => true;
}

// ═══════════════════════════ LUNE ═══════════════════════════
class MoonPainter extends CustomPainter {
  final double illumination; // 0..100
  final bool waxing;
  final double glow;
  final bool mini;
  MoonPainter({required this.illumination, this.waxing = true, this.glow = 1, this.mini = false});

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2 * (mini ? 0.92 : 0.74);
    final k = (illumination / 100).clamp(0.0, 1.0).toDouble();

    if (!mini) {
      final lit = 0.35 + 0.65 * k;
      final radii = [r * 1.95, r * 1.45, r * 1.15];
      final ops = [0.10, 0.17, 0.25];
      final cols = [kGold, kGold, Colors.white];
      for (int i = 0; i < 3; i++) {
        canvas.drawCircle(
            c,
            radii[i],
            Paint()
              ..shader = RadialGradient(colors: [cols[i].withOpacity(ops[i] * glow * lit), cols[i].withOpacity(0)])
                  .createShader(Rect.fromCircle(center: c, radius: radii[i])));
      }
    }

    final disc = Rect.fromCircle(center: c, radius: r);
    canvas.drawCircle(
        c,
        r,
        Paint()
          ..shader = const RadialGradient(center: Alignment(-0.3, -0.3), colors: [Color(0xFF2B3156), Color(0xFF0C0F25)])
              .createShader(disc));

    if (k > 0.005) {
      canvas.save();
      if (!waxing) {
        // Lune décroissante : partie éclairée à gauche (miroir)
        canvas.translate(c.dx * 2, 0);
        canvas.scale(-1, 1);
      }
      final path = Path()..moveTo(c.dx, c.dy - r);
      path.arcToPoint(Offset(c.dx, c.dy + r), radius: Radius.circular(r), clockwise: true);
      final ex = math.max(0.3, r * (1 - 2 * k).abs());
      path.arcToPoint(Offset(c.dx, c.dy - r), radius: Radius.elliptical(ex, r), clockwise: k > 0.5);
      path.close();
      canvas.drawPath(
          path,
          Paint()
            ..shader = const RadialGradient(
              center: Alignment(0.35, -0.25),
              radius: 0.95,
              colors: [Color(0xFFFFFCEE), Color(0xFFF4E6B8), Color(0xFFC9B784)],
              stops: [0, 0.6, 1],
            ).createShader(disc));
      if (!mini) {
        canvas.clipPath(path);
        const craters = [
          [0.25, -0.30, 0.16], [-0.20, 0.15, 0.12], [0.35, 0.35, 0.10], [-0.05, -0.48, 0.08],
          [0.08, 0.08, 0.07], [-0.42, -0.10, 0.09], [0.52, -0.05, 0.06], [0.15, 0.55, 0.07],
        ];
        for (final cr in craters) {
          final cc = c + Offset(cr[0] * r, cr[1] * r);
          canvas.drawCircle(cc, cr[2] * r, Paint()..color = const Color(0xFFAE9C6E).withOpacity(0.35));
          canvas.drawCircle(
              cc,
              cr[2] * r,
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 1
                ..color = Colors.white.withOpacity(0.18));
        }
      }
      canvas.restore();
    }
    canvas.drawCircle(
        c,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = mini ? 0.6 : 1
          ..color = kGold.withOpacity(0.25));
  }

  @override
  bool shouldRepaint(covariant MoonPainter old) =>
      old.illumination != illumination || old.waxing != waxing || old.glow != glow;
}

// ═══════════════════════════ ORBITES ═══════════════════════════
class OrbitPainter extends CustomPainter {
  final double progress;
  OrbitPainter(this.progress);

  void _orbit(Canvas canvas, Size size, double rot, double a, double b, Color color, double phase) {
    final c = size.center(Offset.zero);
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(rot);
    canvas.drawOval(
        Rect.fromCenter(center: Offset.zero, width: a * 2, height: b * 2),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = color.withOpacity(0.2));
    final th = (progress + phase) * 2 * math.pi;
    final p = Offset(a * math.cos(th), b * math.sin(th));
    canvas.drawCircle(
        p,
        8,
        Paint()
          ..color = color.withOpacity(0.35)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
    canvas.drawCircle(p, 2.6, Paint()..color = Colors.white);
    canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    _orbit(canvas, size, -0.28, size.width * 0.47, size.height * 0.15, kCyan, 0);
    _orbit(canvas, size, 0.35, size.width * 0.40, size.height * 0.11, kViolet, 0.5);
  }

  @override
  bool shouldRepaint(covariant OrbitPainter old) => old.progress != progress;
}

// ═══════════════════════════ JAUGES ═══════════════════════════
class GaugePainter extends CustomPainter {
  final double fraction;
  final Color color;
  GaugePainter(this.fraction, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2 - 8;
    const start = math.pi * 0.75;
    const sweep = math.pi * 1.5;
    final rect = Rect.fromCircle(center: c, radius: r);
    canvas.drawArc(
        rect,
        start,
        sweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 7
          ..strokeCap = StrokeCap.round
          ..color = Colors.white.withOpacity(0.07));
    for (int i = 0; i <= 10; i++) {
      final a = start + sweep * i / 10;
      final dir = Offset(math.cos(a), math.sin(a));
      canvas.drawLine(
          c + dir * (r - 11),
          c + dir * (r - 15),
          Paint()
            ..color = Colors.white.withOpacity(0.18)
            ..strokeWidth = 1);
    }
    final f = fraction.clamp(0.0, 1.0).toDouble();
    if (f <= 0) return;
    canvas.drawArc(
        rect,
        start,
        sweep * f,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 11
          ..strokeCap = StrokeCap.round
          ..color = color.withOpacity(0.35)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
    canvas.drawArc(
        rect,
        start,
        sweep * f,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 7
          ..strokeCap = StrokeCap.round
          ..shader = SweepGradient(
            startAngle: 0,
            endAngle: sweep,
            colors: [color.withOpacity(0.45), color],
            transform: const GradientRotation(start),
          ).createShader(rect));
  }

  @override
  bool shouldRepaint(covariant GaugePainter old) => old.fraction != fraction || old.color != color;
}

class Gauge extends StatelessWidget {
  final String label, value, unit;
  final double fraction;
  final Color color;
  final IconData icon;
  const Gauge(this.label, this.value, this.unit, this.fraction, this.color, this.icon, {super.key});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 150,
      child: Glass(
        accent: color,
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
        child: Column(
          children: [
            SizedBox(
              width: 108,
              height: 108,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: fraction.clamp(0.0, 1.0).toDouble()),
                    duration: const Duration(milliseconds: 1400),
                    curve: Curves.easeOutCubic,
                    builder: (context, v, _) =>
                        CustomPaint(size: const Size(108, 108), painter: GaugePainter(v, color)),
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(icon, color: color, size: 15),
                      Text(value,
                          style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800)),
                      Text(unit, style: const TextStyle(color: Colors.white38, fontSize: 10)),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Text(label,
                textAlign: TextAlign.center,
                style: TextStyle(
                    color: color.withOpacity(0.9), fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 1.4)),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════ HORIZON (dunes + mosquée) ═══════════════════════════
class HorizonPainter extends CustomPainter {
  const HorizonPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final rect = Offset.zero & size;
    canvas.drawRect(
        rect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.transparent,
              const Color(0xFFFF7A3D).withOpacity(0.08),
              const Color(0xFFFFB347).withOpacity(0.20)
            ],
          ).createShader(rect));
    final back = Path()..moveTo(0, h * 0.62);
    for (double x = 0; x <= w; x += w / 60) {
      back.lineTo(x, h * 0.62 + math.sin(x / w * math.pi * 3) * 12 + math.sin(x / w * math.pi * 8) * 5);
    }
    back
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(back, Paint()..color = const Color(0xFF0D0B24));

    final m = Paint()..color = const Color(0xFF05040F);
    final bx = w * 0.78;
    final base = h * 0.78;
    canvas.drawRect(Rect.fromLTWH(bx - 58, base - 38, 116, 60), m);
    canvas.drawArc(Rect.fromCircle(center: Offset(bx, base - 38), radius: 34), math.pi, math.pi, true, m);
    canvas.drawArc(Rect.fromCircle(center: Offset(bx - 44, base - 38), radius: 13), math.pi, math.pi, true, m);
    canvas.drawArc(Rect.fromCircle(center: Offset(bx + 44, base - 38), radius: 13), math.pi, math.pi, true, m);
    canvas.drawRect(Rect.fromLTWH(bx - 1.5, base - 88, 3, 18), m);
    for (final mx in [bx - 82, bx + 82]) {
      canvas.drawRect(Rect.fromLTWH(mx - 6, base - 100, 12, 122), m);
      canvas.drawRect(Rect.fromLTWH(mx - 9, base - 72, 18, 5), m);
      final cone = Path()
        ..moveTo(mx - 7, base - 100)
        ..lineTo(mx, base - 124)
        ..lineTo(mx + 7, base - 100)
        ..close();
      canvas.drawPath(cone, m);
    }
    final crescent = Path.combine(
      PathOperation.difference,
      Path()..addOval(Rect.fromCircle(center: Offset(bx, base - 95), radius: 6)),
      Path()..addOval(Rect.fromCircle(center: Offset(bx + 3, base - 97), radius: 5.2)),
    );
    canvas.drawPath(
        crescent,
        Paint()
          ..color = kGold
          ..maskFilter = const MaskFilter.blur(BlurStyle.solid, 2));
    final front = Path()..moveTo(0, h * 0.82);
    for (double x = 0; x <= w; x += w / 60) {
      front.lineTo(x, h * 0.82 + math.sin(x / w * math.pi * 2 + 1) * 10 + math.sin(x / w * math.pi * 6) * 4);
    }
    front
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(front, Paint()..color = const Color(0xFF030309));
  }

  @override
  bool shouldRepaint(covariant HorizonPainter old) => false;
}


// ═══════════════════════════ BOUSSOLE ASTRONOMIQUE DE VISÉE (MAGNÉTIQUE EN DIRECT) ═══════════════════════════
class CompassPainter extends CustomPainter {
  final double moonAz; // 0..360 (0=N, 90=E, 180=S, 270=O/W)
  final double sunAz;
  final double moonAlt;
  final String westLabel;
  final double? deviceHeadingDeg; // Cap magnétique temps réel du téléphone (null sur desktop/web sans capteur)
  final double? qiblaDeg; // Direction exacte de la Qibla (0..360°)
  CompassPainter({
    required this.moonAz,
    required this.sunAz,
    required this.moonAlt,
    this.westLabel = 'O',
    this.deviceHeadingDeg,
    this.qiblaDeg,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2 - 12;
    final heading = deviceHeadingDeg ?? 0.0;
    final hasLiveHeading = deviceHeadingDeg != null;

    // Vérifie si le téléphone pointe dans un cône de ±10° autour de l'azimut de la Lune
    final delta = ((moonAz - heading + 540) % 360) - 180;
    final aligned = hasLiveHeading && delta.abs() <= 10.0 && moonAlt > 0;

    // Cercle de fond
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = RadialGradient(
          colors: [const Color(0xFF1A2152).withOpacity(0.9), const Color(0xFF0A0D24).withOpacity(0.95)],
        ).createShader(Rect.fromCircle(center: c, radius: r)),
    );
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = aligned ? 2.4 : 1.6
        ..color = (aligned ? kGreen : kGold).withOpacity(aligned ? 0.9 : 0.45),
    );
    canvas.drawCircle(
      c,
      r * 0.65,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..color = Colors.white.withOpacity(0.12),
    );

    // Repère fixe de visée en haut du téléphone (lorsque la boussole magnétique est active)
    if (hasLiveHeading) {
      final aimPath = Path()
        ..moveTo(c.dx, c.dy - r - 5)
        ..lineTo(c.dx - 5, c.dy - r + 4)
        ..lineTo(c.dx + 5, c.dy - r + 4)
        ..close();
      canvas.drawPath(aimPath, Paint()..color = aligned ? kGreen : kCyan);
    }

    // Rotation du cadran selon le cap magnétique du téléphone
    canvas.save();
    if (hasLiveHeading) {
      canvas.translate(c.dx, c.dy);
      canvas.rotate(-heading * math.pi / 180.0);
      canvas.translate(-c.dx, -c.dy);
    }

    // Graduations tous les 15 degrés
    for (int deg = 0; deg < 360; deg += 15) {
      final a = (deg - 90) * math.pi / 180.0;
      final dir = Offset(math.cos(a), math.sin(a));
      final isMajor = deg % 90 == 0;
      final isMid = deg % 45 == 0;
      final len = isMajor ? 10.0 : (isMid ? 7.0 : 4.0);
      canvas.drawLine(
        c + dir * (r - len),
        c + dir * r,
        Paint()
          ..color = isMajor ? kGold : Colors.white.withOpacity(0.28)
          ..strokeWidth = isMajor ? 1.8 : 1.0,
      );
    }

    // Points cardinaux N, E, S, O / W
    final cardinals = [
      ('N', -math.pi / 2, kCyan),
      ('E', 0.0, Colors.white70),
      ('S', math.pi / 2, Colors.white70),
      (westLabel, math.pi, kGold),
    ];
    for (final item in cardinals) {
      final pos = c + Offset(math.cos(item.$2), math.sin(item.$2)) * (r - 22);
      final tp = TextPainter(
        text: TextSpan(
          text: item.$1,
          style: TextStyle(color: item.$3, fontSize: 12, fontWeight: FontWeight.w900),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, pos - Offset(tp.width / 2, tp.height / 2));
    }

    // Direction du Soleil au coucher
    final sunRad = (sunAz - 90) * math.pi / 180.0;
    final sunPos = c + Offset(math.cos(sunRad), math.sin(sunRad)) * (r * 0.76);
    canvas.drawLine(
      c,
      sunPos,
      Paint()
        ..color = kOrange.withOpacity(0.45)
        ..strokeWidth = 1.6,
    );
    canvas.drawCircle(
      sunPos,
      5,
      Paint()
        ..color = kOrange
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );

    // Direction de la Lune (flèche lumineuse)
    final moonRad = (moonAz - 90) * math.pi / 180.0;
    final moonDir = Offset(math.cos(moonRad), math.sin(moonRad));
    final moonTip = c + moonDir * (r * 0.82);
    final arrowCol = aligned ? kGreen : (moonAlt > 0 ? kGold : kRed);

    canvas.drawLine(
      c,
      moonTip,
      Paint()
        ..color = arrowCol
        ..strokeWidth = 3.0
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(
      moonTip,
      7,
      Paint()
        ..color = arrowCol.withOpacity(0.55)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    canvas.drawCircle(moonTip, 4, Paint()..color = Colors.white);

    // Direction de la Qibla (flèche émeraude vers La Mecque)
    if (qiblaDeg != null) {
      final qRad = (qiblaDeg! - 90) * math.pi / 180.0;
      final qPos = c + Offset(math.cos(qRad), math.sin(qRad)) * (r * 0.70);
      canvas.drawLine(
        c,
        qPos,
        Paint()
          ..color = kGreen.withOpacity(0.75)
          ..strokeWidth = 1.8
          ..strokeCap = StrokeCap.round,
      );
      canvas.drawCircle(qPos, 4.5, Paint()..color = kGreen);
      final qTp = TextPainter(
        text: const TextSpan(
          text: 'Q',
          style: TextStyle(color: Color(0xFF07091C), fontSize: 7.5, fontWeight: FontWeight.w900),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      qTp.paint(canvas, qPos - Offset(qTp.width / 2, qTp.height / 2));
    }

    canvas.drawCircle(c, 4, Paint()..color = kGold);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CompassPainter old) =>
      old.moonAz != moonAz ||
      old.sunAz != sunAz ||
      old.moonAlt != moonAlt ||
      old.deviceHeadingDeg != deviceHeadingDeg ||
      old.qiblaDeg != qiblaDeg;
}

// ═══════════════════════════ SIMULATEUR VISUEL DE L'HORIZON OUEST (VUE DU CIEL) ═══════════════════════════
class HorizonSkyPainter extends CustomPainter {
  final double moonAz;
  final double sunAz;
  final double moonAlt;
  final double illumination;
  final bool waxing;
  final String westLabel;

  HorizonSkyPainter({
    required this.moonAz,
    required this.sunAz,
    required this.moonAlt,
    required this.illumination,
    required this.waxing,
    this.westLabel = 'O',
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final horizonY = h * 0.80;

    // Dégradé crépusculaire réaliste (bleu nuit au zénith -> violet -> lueur dorée/orangée à l'horizon)
    final skyRect = Rect.fromLTWH(0, 0, w, horizonY);
    canvas.drawRect(
      skyRect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFF070B22),
            Color(0xFF151742),
            Color(0xFF3A1E4E),
            Color(0xFF9C4234),
            Color(0xFFFFA54F),
          ],
          stops: [0.0, 0.35, 0.68, 0.88, 1.0],
        ).createShader(skyRect),
    );

    // Halo du Soleil juste couché au centre de l'horizon
    final sunX = w * 0.5;
    canvas.drawCircle(
      Offset(sunX, horizonY),
      w * 0.24,
      Paint()
        ..shader = RadialGradient(
          colors: [const Color(0xFFFFD875).withOpacity(0.55), Colors.transparent],
        ).createShader(Rect.fromCircle(center: Offset(sunX, horizonY), radius: w * 0.24)),
    );

    // Lignes de hauteur angulaire (5°, 10°, 15°, 20°)
    const maxAltSpan = 24.0;
    final gridPaint = Paint()
      ..color = Colors.white.withOpacity(0.12)
      ..strokeWidth = 0.7;
    for (final deg in [5, 10, 15, 20]) {
      final gy = horizonY - (deg / maxAltSpan) * (horizonY - 14);
      canvas.drawLine(Offset(0, gy), Offset(w, gy), gridPaint);
      final tp = TextPainter(
        text: TextSpan(text: '$deg°', style: TextStyle(color: Colors.white.withOpacity(0.42), fontSize: 9)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(6, gy - 11));
    }

    // Étoiles discrètes en haut du ciel
    final starRnd = math.Random(42);
    for (int i = 0; i < 24; i++) {
      final sx = starRnd.nextDouble() * w;
      final sy = starRnd.nextDouble() * horizonY * 0.55;
      canvas.drawCircle(Offset(sx, sy), 0.7 + starRnd.nextDouble() * 0.8, Paint()..color = Colors.white.withOpacity(0.55));
    }

    // Position réelle du croissant par rapport au Soleil (daz signé : gauche = sud-ouest / droite = nord-ouest)
    final signedDaz = ((moonAz - sunAz + 540) % 360) - 180; // négatif = gauche (sud), positif = droite (nord)
    final clampedDaz = signedDaz.clamp(-32.0, 32.0);
    final moonX = sunX + (clampedDaz / 36.0) * (w * 0.44);
    final clampedAlt = moonAlt.clamp(-4.0, 22.0);
    final moonY = horizonY - (clampedAlt / maxAltSpan) * (horizonY - 14);

    // Ligne pointillée Soleil -> Lune si Lune au-dessus de l'horizon
    if (moonAlt > 0) {
      final guidePaint = Paint()
        ..color = kGold.withOpacity(0.45)
        ..strokeWidth = 1.1;
      const steps = 10;
      for (int i = 0; i < steps; i += 2) {
        final t0 = i / steps;
        final t1 = (i + 1) / steps;
        canvas.drawLine(
          Offset(sunX + (moonX - sunX) * t0, horizonY + (moonY - horizonY) * t0),
          Offset(sunX + (moonX - sunX) * t1, horizonY + (moonY - horizonY) * t1),
          guidePaint,
        );
      }
      // Croissant lumineux orienté vers le Soleil
      canvas.drawCircle(
        Offset(moonX, moonY),
        16,
        Paint()
          ..shader = RadialGradient(colors: [kGold.withOpacity(0.55), Colors.transparent])
              .createShader(Rect.fromCircle(center: Offset(moonX, moonY), radius: 16)),
      );
      canvas.save();
      canvas.translate(moonX, moonY);
      final rMoon = 9.0;
      final outer = Path()..addOval(Rect.fromCircle(center: Offset.zero, radius: rMoon));
      final offsetRatio = illumination < 8 ? 0.28 : (illumination < 25 ? 0.50 : 0.75);
      final cut = Path()
        ..addOval(Rect.fromCircle(center: Offset(waxing ? -rMoon * offsetRatio : rMoon * offsetRatio, -rMoon * 0.12), radius: rMoon * 0.92));
      final crescentPath = Path.combine(PathOperation.difference, outer, cut);
      canvas.drawPath(crescentPath, Paint()..color = const Color(0xFFFFF3C2));
      canvas.restore();
    }

    // Silhouette d'horizon sombre en bas
    final ground = Path()..moveTo(0, horizonY);
    for (double x = 0; x <= w; x += w / 24) {
      ground.lineTo(x, horizonY + math.sin(x / w * math.pi * 3) * 3.5);
    }
    ground
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(ground, Paint()..color = const Color(0xFF060818));

    // Marqueur Soleil couchant sur l'horizon
    canvas.drawCircle(Offset(sunX, horizonY + 2), 4.5, Paint()..color = kOrange);
    final labels = [
      ('S-$westLabel', w * 0.14, Colors.white54),
      ('☀ $westLabel (${sunAz.toStringAsFixed(0)}°)', sunX, kOrange),
      ('N-$westLabel', w * 0.86, Colors.white54),
    ];
    for (final l in labels) {
      final tp = TextPainter(
        text: TextSpan(text: l.$1, style: TextStyle(color: l.$3, fontSize: 9.5, fontWeight: FontWeight.w800)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(l.$2 - tp.width / 2, horizonY + 8));
    }
  }

  @override
  bool shouldRepaint(covariant HorizonSkyPainter old) =>
      old.moonAz != moonAz || old.sunAz != sunAz || old.moonAlt != moonAlt || old.illumination != illumination;
}

// ═══════════════════════════ CARTE MONDIALE DE VISIBILITÉ DU CROISSANT (COURBES D'ODEH) ═══════════════════════════
class WorldVisibilityMapPainter extends CustomPainter {
  final List<Map<String, dynamic>> mapPoints;
  final List<Map<String, dynamic>> top5;
  final double userLat;
  final double userLon;

  WorldVisibilityMapPainter({
    required this.mapPoints,
    required this.top5,
    required this.userLat,
    required this.userLon,
  });

  Offset _proj(double lat, double lon, Size size) {
    final x = ((lon + 180.0) / 360.0) * size.width;
    final clampedLat = lat.clamp(-60.0, 75.0);
    final y = ((75.0 - clampedLat) / 135.0) * size.height;
    return Offset(x, y);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final rect = Offset.zero & size;

    // Océan cosmique profond
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(14)),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF070C24), Color(0xFF0E163A), Color(0xFF070C24)],
        ).createShader(rect),
    );

    // Graticule (Équateur + méridiens)
    final gridP = Paint()
      ..color = Colors.white.withOpacity(0.07)
      ..strokeWidth = 0.6;
    for (final lat in [-30.0, 0.0, 30.0, 60.0]) {
      final y = _proj(lat, 0, size).dy;
      canvas.drawLine(Offset(0, y), Offset(w, y), gridP);
    }
    for (final lon in [-120.0, -60.0, 0.0, 60.0, 120.0]) {
      final x = _proj(0, lon, size).dx;
      canvas.drawLine(Offset(x, 0), Offset(x, h), gridP);
    }

    // Silhouettes simplifiées des 5 continents (polygones propres)
    final landPaint = Paint()..color = const Color(0xFF1A2552).withOpacity(0.75);
    final landBorder = Paint()
      ..color = Colors.white.withOpacity(0.14)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.7;

    const continents = [
      // Amérique du Nord
      [(-165.0, 65.0), (-125.0, 68.0), (-60.0, 52.0), (-75.0, 26.0), (-98.0, 16.0), (-118.0, 32.0), (-145.0, 60.0)],
      // Amérique du Sud
      [(-80.0, 10.0), (-50.0, 2.0), (-35.0, -8.0), (-55.0, -35.0), (-70.0, -54.0), (-76.0, -18.0)],
      // Europe
      [(-10.0, 36.0), (0.0, 51.0), (25.0, 68.0), (48.0, 64.0), (40.0, 42.0), (15.0, 38.0)],
      // Afrique
      [(-17.0, 15.0), (-6.0, 35.0), (32.0, 31.0), (51.0, 12.0), (40.0, -12.0), (20.0, -35.0), (12.0, -15.0), (8.0, 5.0), (-12.0, 6.0)],
      // Asie
      [(35.0, 42.0), (70.0, 70.0), (145.0, 66.0), (140.0, 36.0), (120.0, 22.0), (103.0, 2.0), (78.0, 8.0), (60.0, 24.0), (36.0, 14.0)],
      // Océanie / Australie
      [(114.0, -22.0), (142.0, -12.0), (153.0, -28.0), (145.0, -39.0), (115.0, -34.0)],
    ];

    for (final poly in continents) {
      final path = Path();
      for (int i = 0; i < poly.length; i++) {
        final pt = _proj(poly[i].$2, poly[i].$1, size);
        if (i == 0) {
          path.moveTo(pt.dx, pt.dy);
        } else {
          path.lineTo(pt.dx, pt.dy);
        }
      }
      path.close();
      canvas.drawPath(path, landPaint);
      canvas.drawPath(path, landBorder);
    }

    // Points réels de visibilité d'Odeh pour les 195 pays
    for (final p in mapPoints) {
      final lat = (p['lat'] as num?)?.toDouble();
      final lon = (p['lon'] as num?)?.toDouble();
      if (lat == null || lon == null) continue;
      final pt = _proj(lat, lon, size);
      final zone = (p['zone'] as String?) ?? 'D';
      Color col;
      double rad;
      double glowOp;
      if (zone == 'A') {
        col = kGreen;
        rad = 3.0;
        glowOp = 0.35;
      } else if (zone == 'B') {
        col = kGold;
        rad = 2.6;
        glowOp = 0.28;
      } else if (zone == 'C') {
        col = kOrange;
        rad = 2.2;
        glowOp = 0.22;
      } else {
        col = Colors.white24;
        rad = 1.5;
        glowOp = 0.0;
      }
      if (glowOp > 0) {
        canvas.drawCircle(
          pt,
          rad * 4.0,
          Paint()
            ..color = col.withOpacity(glowOp)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
        );
      }
      canvas.drawCircle(pt, rad, Paint()..color = col);
    }

    // Position de l'utilisateur (halo cyan)
    final uPt = _proj(userLat, userLon, size);
    canvas.drawCircle(uPt, 8, Paint()..color = kCyan.withOpacity(0.28));
    canvas.drawCircle(uPt, 3.8, Paint()..color = kCyan);
    canvas.drawCircle(uPt, 3.8, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.2..color = Colors.white);

    // Épingles dorées numérotées du Top 5 Mondial
    for (int i = 0; i < top5.length && i < 5; i++) {
      final c = top5[i];
      final lat = (c['lat'] as num?)?.toDouble();
      final lon = (c['lon'] as num?)?.toDouble();
      if (lat == null || lon == null) continue;
      final pt = _proj(lat, lon, size);
      canvas.drawCircle(pt, 6.5, Paint()..color = kGold);
      canvas.drawCircle(pt, 6.5, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.2..color = const Color(0xFF07091C));
      final tp = TextPainter(
        text: TextSpan(
          text: '${i + 1}',
          style: const TextStyle(color: Color(0xFF07091C), fontSize: 8, fontWeight: FontWeight.w900),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, pt - Offset(tp.width / 2, tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(covariant WorldVisibilityMapPainter old) =>
      old.mapPoints != mapPoints || old.top5 != top5 || old.userLat != userLat || old.userLon != userLon;
}

// ═══════════════════════════ BOUSSOLE-MONTRE QIBLA (AIGUILLE LIBRE + KAABA FIXE) ═══════════════════════════
class QiblaWatchPainter extends CustomPainter {
  final double qiblaDeg; // Direction géographique exacte de La Mecque (0..360°)
  final double? headingDeg; // Orientation réelle de l'appareil (null si aucun capteur détecté)
  final String westLabel;

  QiblaWatchPainter({
    required this.qiblaDeg,
    required this.headingDeg,
    this.westLabel = 'O',
  });

  /// Dessine une Kaaba reconnaissable (cube noir, bande dorée Kiswah, porte dorée) centrée sur [pos]
  void _drawKaaba(Canvas canvas, Offset pos, double s, bool aligned) {
    // Halo lumineux derrière la Kaaba
    canvas.drawCircle(
      pos,
      s * 1.55,
      Paint()
        ..shader = RadialGradient(
          colors: [(aligned ? kGreen : kGold).withOpacity(aligned ? 0.85 : 0.45), Colors.transparent],
        ).createShader(Rect.fromCircle(center: pos, radius: s * 1.55)),
    );

    final rect = Rect.fromCenter(center: pos, width: s * 1.38, height: s * 1.38);
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(s * 0.18));

    // Corps noir profond de la Kaaba
    canvas.drawRRect(
      rrect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF282834), Color(0xFF0A0A10)],
        ).createShader(rect),
    );
    // Contour doré ou vert émeraude vif
    canvas.drawRRect(
      rrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = aligned ? 2.2 : 1.6
        ..color = aligned ? kGreen : kGold,
    );
    // Bande calligraphique dorée (Kiswah / Hizam) dans le tiers supérieur
    final bandTop = rect.top + rect.height * 0.24;
    final bandRect = Rect.fromLTWH(rect.left + 1.5, bandTop, rect.width - 3.0, rect.height * 0.16);
    canvas.drawRect(bandRect, Paint()..color = kGold);
    canvas.drawLine(
      Offset(bandRect.left + 2, bandRect.center.dy),
      Offset(bandRect.right - 2, bandRect.center.dy),
      Paint()..color = const Color(0xFF3E2A00)..strokeWidth = 0.7,
    );
    // Porte dorée de la Kaaba (Multazam)
    final doorRect = Rect.fromLTWH(
      rect.left + rect.width * 0.56,
      rect.top + rect.height * 0.50,
      rect.width * 0.22,
      rect.height * 0.36,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(doorRect, const Radius.circular(1.5)),
      Paint()..color = kGold.withOpacity(0.95),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2 - 18;
    final hasSensor = headingDeg != null;
    final currentHeading = headingDeg ?? 0.0;
    final delta = ((qiblaDeg - currentHeading + 540) % 360) - 180;
    final aligned = hasSensor && delta.abs() <= 6.0;
    final accent = aligned ? kGreen : kGold;

    // 1. Fond du cadran-montre (s'illumine intégralement en vert émeraude quand l'aiguille atteint la Kaaba !)
    canvas.drawCircle(
      c,
      r + 10,
      Paint()
        ..shader = RadialGradient(
          colors: [accent.withOpacity(aligned ? 0.42 : 0.14), Colors.transparent],
        ).createShader(Rect.fromCircle(center: c, radius: r + 14)),
    );
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = RadialGradient(
          colors: aligned
              ? const [Color(0xFF135C3E), Color(0xFF093322)]
              : const [Color(0xFF192252), Color(0xFF0A0E26)],
        ).createShader(Rect.fromCircle(center: c, radius: r)),
    );
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = aligned ? 3.5 : 2.2
        ..color = accent.withOpacity(aligned ? 1.0 : 0.65),
    );
    canvas.drawCircle(
      c,
      r * 0.72,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9
        ..color = (aligned ? kGreen : Colors.white).withOpacity(aligned ? 0.35 : 0.12),
    );

    // 2. 60 graduations de montre FIXES (N en haut, E à droite, S en bas, O/W à gauche)
    for (int i = 0; i < 60; i++) {
      final deg = i * 6.0;
      final a = (deg - 90) * math.pi / 180.0;
      final dir = Offset(math.cos(a), math.sin(a));
      final isMajor = i % 15 == 0;
      final isHour = i % 5 == 0;
      final len = isMajor ? 11.0 : (isHour ? 7.0 : 3.5);
      canvas.drawLine(
        c + dir * (r - len),
        c + dir * (r - 1.5),
        Paint()
          ..color = aligned
              ? (isMajor ? kGreen : Colors.white54)
              : (isMajor ? kGold : (isHour ? Colors.white54 : Colors.white24))
          ..strokeWidth = isMajor ? 2.0 : (isHour ? 1.2 : 0.8),
      );
    }

    // 3. Points cardinaux FIXES : N (haut), E (droite), S (bas), O/W (gauche)
    final cardinals = [
      ('N', -math.pi / 2, aligned ? Colors.white : kCyan),
      ('E', 0.0, Colors.white70),
      ('S', math.pi / 2, Colors.white70),
      (westLabel, math.pi, Colors.white70),
    ];
    for (final item in cardinals) {
      final pos = c + Offset(math.cos(item.$2), math.sin(item.$2)) * (r - 24);
      final tp = TextPainter(
        text: TextSpan(
          text: item.$1,
          style: TextStyle(color: item.$3, fontSize: 12, fontWeight: FontWeight.w900),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, pos - Offset(tp.width / 2, tp.height / 2));
    }

    // 4. Emplacement FIXE de la Kaaba (La Mecque) à sa vraie direction géographique (qiblaDeg)
    final qRad = (qiblaDeg - 90) * math.pi / 180.0;
    final qDir = Offset(math.cos(qRad), math.sin(qRad));
    final kaabaCenter = c + qDir * (r * 0.80);

    // Repère radial subtil reliant le centre à la Kaaba (cible fixe)
    canvas.drawLine(
      c,
      c + qDir * (r * 0.64),
      Paint()
        ..color = (aligned ? kGreen : kGold).withOpacity(aligned ? 0.55 : 0.22)
        ..strokeWidth = aligned ? 2.2 : 1.2,
    );

    // Petit anneau cible autour de la Kaaba
    canvas.drawCircle(
      kaabaCenter,
      17.0,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = aligned ? 2.2 : 1.2
        ..color = (aligned ? kGreen : kGold).withOpacity(aligned ? 0.95 : 0.45),
    );

    // 5. Arc de guidage dynamique entre l'orientation actuelle de l'utilisateur et la Kaaba
    if (hasSensor && !aligned) {
      final startRad = (currentHeading - 90) * math.pi / 180.0;
      final sweepRad = delta * math.pi / 180.0;
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: r * 0.72),
        startRad,
        sweepRad,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.2
          ..strokeCap = StrokeCap.round
          ..color = kGold.withOpacity(0.75),
      );
    }

    // 6. La Kaaba dessinée à son emplacement géographique fixe
    _drawKaaba(canvas, kaabaCenter, 15.0, aligned);

    // 7. AIGUILLE DE MONTRE LIBRE : pointe EXACTEMENT là où l'utilisateur dirige son appareil (headingDeg) !
    // (Si dirigé vers l'Ouest -> aiguille à l'Ouest ; en tournant l'appareil, l'aiguille rejoint la Kaaba)
    final hRad = (currentHeading - 90) * math.pi / 180.0;
    final hDir = Offset(math.cos(hRad), math.sin(hRad));
    final hPerp = Offset(-hDir.dy, hDir.dx);
    final needleTip = c + hDir * (r * 0.64);
    final needleTail = c - hDir * (r * 0.24);

    final needlePath = Path()
      ..moveTo(needleTip.dx, needleTip.dy)
      ..lineTo(c.dx + hPerp.dx * 6.0, c.dy + hPerp.dy * 6.0)
      ..lineTo(needleTail.dx, needleTail.dy)
      ..lineTo(c.dx - hPerp.dx * 6.0, c.dy - hPerp.dy * 6.0)
      ..close();

    final needleOpacity = hasSensor ? 1.0 : 0.42;
    canvas.drawPath(
      needlePath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: aligned
              ? [const Color(0xFFB5FFE0), kGreen]
              : [const Color(0xFF8BE9FF).withOpacity(needleOpacity), kCyan.withOpacity(needleOpacity)],
        ).createShader(Rect.fromCircle(center: c, radius: r)),
    );
    canvas.drawPath(
      needlePath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..color = Colors.white.withOpacity(hasSensor ? 0.75 : 0.30),
    );

    // Marqueur lumineux au bout du cadran indiquant où l'appareil vise en ce moment
    if (hasSensor) {
      final rimMarker = c + hDir * (r + 1.0);
      canvas.drawCircle(
        rimMarker,
        5.0,
        Paint()..color = aligned ? kGreen : kCyan,
      );
      canvas.drawCircle(
        rimMarker,
        2.2,
        Paint()..color = Colors.white,
      );
    }

    // Pivot central de montre
    canvas.drawCircle(c, 8.0, Paint()..color = aligned ? kGreen : (hasSensor ? kCyan : Colors.white54));
    canvas.drawCircle(c, 3.4, Paint()..color = const Color(0xFF07091C));
  }

  @override
  bool shouldRepaint(covariant QiblaWatchPainter old) =>
      old.qiblaDeg != qiblaDeg || old.headingDeg != headingDeg || old.westLabel != westLabel;
}

/// Dessine une Kaaba reconnaissable (utilisée par les 3 modes Qibla)
void drawKaabaIcon(Canvas canvas, Offset pos, double s, bool highlightGreen) {
  canvas.drawCircle(
    pos,
    s * 1.55,
    Paint()
      ..shader = RadialGradient(
        colors: [(highlightGreen ? kGreen : kGold).withOpacity(highlightGreen ? 0.85 : 0.45), Colors.transparent],
      ).createShader(Rect.fromCircle(center: pos, radius: s * 1.55)),
  );
  final rect = Rect.fromCenter(center: pos, width: s * 1.38, height: s * 1.38);
  final rrect = RRect.fromRectAndRadius(rect, Radius.circular(s * 0.18));
  canvas.drawRRect(
    rrect,
    Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF282834), Color(0xFF0A0A10)],
      ).createShader(rect),
  );
  canvas.drawRRect(
    rrect,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = highlightGreen ? 2.2 : 1.6
      ..color = highlightGreen ? kGreen : kGold,
  );
  final bandTop = rect.top + rect.height * 0.24;
  final bandRect = Rect.fromLTWH(rect.left + 1.5, bandTop, rect.width - 3.0, rect.height * 0.16);
  canvas.drawRect(bandRect, Paint()..color = kGold);
  final doorRect = Rect.fromLTWH(
    rect.left + rect.width * 0.56,
    rect.top + rect.height * 0.50,
    rect.width * 0.22,
    rect.height * 0.36,
  );
  canvas.drawRRect(
    RRect.fromRectAndRadius(doorRect, const Radius.circular(1.5)),
    Paint()..color = kGold.withOpacity(0.95),
  );
}

// ═══════════════════════════ MODE 2 SANS BOUSSOLE : QIBLA PAR LE SOLEIL / LA LUNE (NASA DE421) ═══════════════════════════
class QiblaSunMoonPainter extends CustomPainter {
  final double qiblaDeg;
  final double refAzimuthDeg; // Azimut réel du Soleil ou de la Lune en ce moment (NASA DE421)
  final bool isSun; // true = Soleil, false = Lune

  QiblaSunMoonPainter({
    required this.qiblaDeg,
    required this.refAzimuthDeg,
    required this.isSun,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2 - 18;
    // Angle relatif de la Kaaba quand l'utilisateur fait face à l'astre (Soleil/Lune à 12h)
    final relDelta = ((qiblaDeg - refAzimuthDeg + 540) % 360) - 180;
    final relRad = (relDelta - 90) * math.pi / 180.0;
    final kDir = Offset(math.cos(relRad), math.sin(relRad));

    // Cadran cosmique
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0xFF1A2557), Color(0xFF090E25)],
        ).createShader(Rect.fromCircle(center: c, radius: r)),
    );
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..color = kGold.withOpacity(0.65),
    );
    canvas.drawCircle(
      c,
      r * 0.72,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9
        ..color = Colors.white.withOpacity(0.14),
    );

    // 24 graduations horaires discrètes
    for (int i = 0; i < 24; i++) {
      final a = (i * 15 - 90) * math.pi / 180.0;
      final dir = Offset(math.cos(a), math.sin(a));
      final isCard = i % 6 == 0;
      canvas.drawLine(
        c + dir * (r - (isCard ? 10 : 5)),
        c + dir * (r - 1.5),
        Paint()
          ..color = isCard ? kGold : Colors.white24
          ..strokeWidth = isCard ? 1.8 : 0.9,
      );
    }

    // Arc de guidage depuis le Soleil/Lune (12h) vers la Kaaba
    if (relDelta.abs() > 4) {
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: r * 0.72),
        -math.pi / 2,
        relDelta * math.pi / 180.0,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.5
          ..strokeCap = StrokeCap.round
          ..color = kGreen.withOpacity(0.82),
      );
    }

    // Ligne pointillée verticale vers le Soleil / la Lune (devant l'utilisateur = 12h)
    final bodyPos = Offset(c.dx, c.dy - r * 0.80);
    canvas.drawLine(
      c,
      Offset(c.dx, c.dy - r * 0.62),
      Paint()
        ..color = (isSun ? kOrange : kCyan).withOpacity(0.55)
        ..strokeWidth = 1.6,
    );

    // Astre de référence tout en haut (Soleil brillant ou Croissant lunaire)
    if (isSun) {
      canvas.drawCircle(
        bodyPos,
        18,
        Paint()
          ..shader = RadialGradient(
            colors: [kOrange.withOpacity(0.75), Colors.transparent],
          ).createShader(Rect.fromCircle(center: bodyPos, radius: 18)),
      );
      canvas.drawCircle(bodyPos, 10, Paint()..color = const Color(0xFFFFD66B));
      canvas.drawCircle(bodyPos, 7.5, Paint()..color = const Color(0xFFFFF5CC));
    } else {
      canvas.drawCircle(
        bodyPos,
        16,
        Paint()
          ..shader = RadialGradient(
            colors: [kCyan.withOpacity(0.55), Colors.transparent],
          ).createShader(Rect.fromCircle(center: bodyPos, radius: 16)),
      );
      canvas.drawCircle(bodyPos, 9, Paint()..color = const Color(0xFFE6F4FF));
      canvas.drawCircle(bodyPos + const Offset(4, -2), 7.5, Paint()..color = const Color(0xFF131B45));
    }

    // Flèche verte lumineuse vers la Kaaba (direction exacte pour prier)
    final kaabaPos = c + kDir * (r * 0.78);
    final perp = Offset(-kDir.dy, kDir.dx);
    final tip = c + kDir * (r * 0.60);
    final tail = c - kDir * (r * 0.18);
    final arrow = Path()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo(c.dx + perp.dx * 5.8, c.dy + perp.dy * 5.8)
      ..lineTo(tail.dx, tail.dy)
      ..lineTo(c.dx - perp.dx * 5.8, c.dy - perp.dy * 5.8)
      ..close();
    canvas.drawPath(
      arrow,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFFB5FFE0), kGreen],
        ).createShader(Rect.fromCircle(center: c, radius: r)),
    );
    drawKaabaIcon(canvas, kaabaPos, 14.5, true);

    // Silhouette/point utilisateur au centre
    canvas.drawCircle(c, 7.5, Paint()..color = kGreen);
    canvas.drawCircle(c, 3.2, Paint()..color = const Color(0xFF07091C));
  }

  @override
  bool shouldRepaint(covariant QiblaSunMoonPainter old) =>
      old.qiblaDeg != qiblaDeg || old.refAzimuthDeg != refAzimuthDeg || old.isSun != isSun;
}

// ═══════════════════════════ MODE 3 SANS BOUSSOLE : FAISCEAU QIBLA SUR CARTE DE RUE ═══════════════════════════
class QiblaMapOverlayPainter extends CustomPainter {
  final double qiblaDeg;
  final String westLabel;
  final bool fullScreen;

  QiblaMapOverlayPainter({
    required this.qiblaDeg,
    this.westLabel = 'O',
    this.fullScreen = false,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final qRad = (qiblaDeg - 90) * math.pi / 180.0;
    final qDir = Offset(math.cos(qRad), math.sin(qRad));

    double rayLen;
    if (fullScreen) {
      // Calcule la distance jusqu'aux marges sûres de l'écran pour que la Kaaba reste toujours visible en plein écran
      final maxX = math.max(40.0, size.width / 2 - 44.0);
      final maxY = math.max(40.0, size.height / 2 - 118.0);
      final tx = qDir.dx.abs() > 1e-4 ? maxX / qDir.dx.abs() : 1e9;
      final ty = qDir.dy.abs() > 1e-4 ? maxY / qDir.dy.abs() : 1e9;
      rayLen = math.min(tx, ty).clamp(80.0, 420.0);
    } else {
      rayLen = math.min(size.width, size.height) * 0.41;
    }
    final kaabaPos = c + qDir * rayLen;

    // Halo vert émeraude de la ligne géodésique vers La Mecque
    canvas.drawLine(
      c,
      kaabaPos,
      Paint()
        ..color = kGreen.withOpacity(fullScreen ? 0.52 : 0.45)
        ..strokeWidth = fullScreen ? 13.0 : 10.0
        ..strokeCap = StrokeCap.round
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    canvas.drawLine(
      c,
      kaabaPos,
      Paint()
        ..color = kGreen
        ..strokeWidth = fullScreen ? 4.8 : 3.6
        ..strokeCap = StrokeCap.round,
    );
    // Ligne blanche centrale très fine pour une lisibilité maximale sur les rues claires
    canvas.drawLine(
      c,
      kaabaPos,
      Paint()
        ..color = Colors.white.withOpacity(0.75)
        ..strokeWidth = fullScreen ? 1.4 : 1.0
        ..strokeCap = StrokeCap.round,
    );

    // Flèches directionnelles le long du trait vert
    final perp = Offset(-qDir.dy, qDir.dx);
    final chevronFracs = fullScreen ? [0.35, 0.68] : [0.56];
    for (final f in chevronFracs) {
      final mid = c + qDir * (rayLen * f);
      final sz = fullScreen ? 8.0 : 6.5;
      final chev = Path()
        ..moveTo(mid.dx + qDir.dx * sz, mid.dy + qDir.dy * sz)
        ..lineTo(mid.dx - qDir.dx * (sz * 0.55) + perp.dx * (sz * 0.85),
            mid.dy - qDir.dy * (sz * 0.55) + perp.dy * (sz * 0.85))
        ..lineTo(mid.dx - qDir.dx * (sz * 0.55) - perp.dx * (sz * 0.85),
            mid.dy - qDir.dy * (sz * 0.55) - perp.dy * (sz * 0.85))
        ..close();
      canvas.drawPath(chev, Paint()..color = Colors.white);
    }

    // Point utilisateur (votre maison / position au centre de la carte)
    canvas.drawCircle(c, fullScreen ? 20 : 15, Paint()..color = const Color(0xFF157EFB).withOpacity(0.24));
    canvas.drawCircle(c, fullScreen ? 11 : 8.5, Paint()..color = Colors.white);
    canvas.drawCircle(c, fullScreen ? 7.2 : 5.5, Paint()..color = const Color(0xFF157EFB));

    // Kaaba dessinée au bout du trait vert
    drawKaabaIcon(canvas, kaabaPos, fullScreen ? 17.0 : 13.5, true);

    // Petit repère Nord (en mode miniature ; en plein écran le header est en haut)
    if (!fullScreen) {
      const badgeCenter = Offset(22, 22);
      canvas.drawCircle(badgeCenter, 13, Paint()..color = const Color(0xCC0A0E26));
      canvas.drawCircle(
        badgeCenter,
        13,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = kGold.withOpacity(0.75),
      );
      final tp = TextPainter(
        text: const TextSpan(
          text: 'N',
          style: TextStyle(color: kCyan, fontSize: 10, fontWeight: FontWeight.w900),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, badgeCenter - Offset(tp.width / 2, tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(covariant QiblaMapOverlayPainter old) =>
      old.qiblaDeg != qiblaDeg || old.westLabel != westLabel || old.fullScreen != fullScreen;
}
