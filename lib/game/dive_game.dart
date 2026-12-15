import 'dart:math';
import 'dart:ui';

import 'package:flame/game.dart';
import 'package:flutter/painting.dart' show TextPainter, TextSpan, TextStyle, FontWeight, Shadow;

import '../data/species.dart';
import '../data/upgrades.dart';
import 'fish_painter.dart';

/// Pixels par mètre de profondeur.
const double ppm = 22;

enum DivePhase { descending, reeling, ascending, done }

/// Résultat d'une plongée : le poisson ferré, ou rien.
class DiveOutcome {
  const DiveOutcome({this.species, required this.maxDepth});
  final Species? species;
  final double maxDepth;
}

class SwimmingFish {
  SwimmingFish(this.s, this.x, this.y, this.dir, this.speed, this.len);

  final Species s;
  double x, y, dir, speed, len;
  double wobble = 0;
  double turnTimer = 1;
  double fleeTimer = 0;

  double get h => len * s.bodyRatio;
  Offset get mouth => Offset(x + dir * len * 0.47, y + h * 0.08);

  bool bodyContains(double px, double py) {
    final dx = (px - x) / (len * 0.48);
    final dy = (py - y) / (h * 0.5);
    return dx * dx + dy * dy < 1;
  }
}

/// La scène de plongée. Toute la logique et le dessin sont ici ; le widget lui transmet le doigt.
class DiveGame extends FlameGame {
  DiveGame({required this.stats, required this.onEnd, int? seed}) : rng = Random(seed);

  final DiveStats stats;
  final void Function(DiveOutcome) onEnd;
  final Random rng;

  DivePhase phase = DivePhase.descending;
  bool _ready = false;
  bool _ended = false;

  // Hameçon (coordonnées du monde : y = profondeur en pixels).
  double hookX = 0, hookY = 0, hookVx = 0, targetX = 0;
  double timeLeft = 0, maxDepthPx = 0;
  double bumpTimer = 0, bumpFlash = 0;
  bool finger = false;
  double camY = 0;
  double clock = 0;

  final List<SwimmingFish> fishes = [];
  double nextSpawnY = 0;
  SwimmingFish? hooked;
  bool caught = false;

  String? banner;
  double bannerTime = 0;
  double endDelay = 0;

  // Mini-jeu de ferrage : positions en part de la barre (0..1).
  double reelFish = 0.5, reelTarget = 0.5, reelRetarget = 0;
  double reelZone = 0.35, reelZoneVel = 0, reelProgress = 0.35;
  double reelDifficulty = 1;

  // --- Entrées transmises par le widget ---

  void pointerDown(Offset p) {
    finger = true;
    targetX = p.dx;
  }

  void pointerMove(Offset p) => targetX = p.dx;

  void pointerUp() => finger = false;

  // --- Boucle ---

  void _init() {
    hookX = size.x / 2;
    targetX = hookX;
    hookY = 0;
    timeLeft = stats.diveTime;
    nextSpawnY = ppm * 3;
    _ready = true;
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (size.x == 0) return;
    if (!_ready) _init();
    dt = min(dt, 1 / 20);
    clock += dt;
    if (bannerTime > 0) bannerTime -= dt;

    switch (phase) {
      case DivePhase.descending:
        _updateDescent(dt);
      case DivePhase.reeling:
        _updateReel(dt);
      case DivePhase.ascending:
        _updateAscent(dt);
      case DivePhase.done:
        endDelay -= dt;
        if (endDelay <= 0 && !_ended) {
          _ended = true;
          onEnd(DiveOutcome(species: caught ? hooked?.s : null, maxDepth: maxDepthPx / ppm));
        }
    }

    for (final f in fishes) {
      if (identical(f, hooked) && phase != DivePhase.descending) continue;
      _updateFish(f, dt);
    }
    fishes.removeWhere((f) => f.y < camY - 300 && !identical(f, hooked));

    // La caméra garde l'hameçon au tiers haut de l'écran.
    camY = hookY - size.y * 0.36;
  }

  void _updateDescent(double dt) {
    timeLeft -= dt;
    if (timeLeft <= 0) {
      timeLeft = 0;
      _showBanner('Plus d\'air…');
      phase = DivePhase.ascending;
      return;
    }

    if (bumpTimer > 0) bumpTimer -= dt;
    if (bumpFlash > 0) bumpFlash -= dt;
    final speed = stats.descentSpeed * ppm * (bumpTimer > 0 ? 0.3 : 1);
    hookY += speed * dt;
    maxDepthPx = max(maxDepthPx, hookY);

    final prevX = hookX;
    hookX += (targetX - hookX) * min(1.0, stats.follow * dt);
    hookX = hookX.clamp(14.0, size.x - 14.0);
    hookVx = (hookX - prevX) / dt;

    while (nextSpawnY < hookY + size.y * 1.1) {
      _spawn(nextSpawnY);
      nextSpawnY += ppm * (1.4 + rng.nextDouble() * 1.8);
    }

    for (final f in fishes) {
      if ((f.y - hookY).abs() > 120) continue;
      if ((f.mouth - Offset(hookX, hookY)).distance < stats.mouthRadius) {
        _startReel(f);
        return;
      }
      if (bumpTimer <= 0 && f.bodyContains(hookX, hookY)) {
        // Toucher le corps ne ferre pas, mais l'hameçon rebondit et ralentit.
        bumpTimer = 0.45;
        bumpFlash = 0.3;
        hookX += (hookX < f.x ? -1 : 1) * 18;
        targetX = hookX;
      }
    }
  }

  void _spawn(double y) {
    final depth = y / ppm;
    final pool = allSpecies.where((s) => depth >= s.minDepth && depth <= s.maxDepth).toList();
    if (pool.isEmpty) return;
    final total = pool.fold<double>(0, (a, s) => a + s.rarity.weight);
    var r = rng.nextDouble() * total;
    var s = pool.first;
    for (final c in pool) {
      r -= c.rarity.weight;
      if (r <= 0) {
        s = c;
        break;
      }
    }
    final len = s.length * (0.85 + rng.nextDouble() * 0.3);
    final dir = rng.nextBool() ? 1.0 : -1.0;
    final speed = s.speed * (0.8 + rng.nextDouble() * 0.4);
    fishes.add(SwimmingFish(s, len + rng.nextDouble() * (size.x - 2 * len), y, dir, speed, len)
      ..wobble = rng.nextDouble() * 6);
  }

  void _updateFish(SwimmingFish f, double dt) {
    f.wobble += dt * (4 + f.speed / 30);
    var speed = f.speed;
    if (f.fleeTimer > 0) {
      f.fleeTimer -= dt;
      speed *= 2.2;
    }
    // Les poissons rares fuient un hameçon qui arrive trop vite.
    if (phase == DivePhase.descending &&
        f.s.rarity.index >= Rarity.rare.index &&
        f.fleeTimer <= 0 &&
        (Offset(f.x, f.y) - Offset(hookX, hookY)).distance < 130 &&
        hookVx.abs() > 380) {
      f.dir = f.x > hookX ? 1 : -1;
      f.fleeTimer = 0.8;
    }
    if (f.s.erratic) {
      f.turnTimer -= dt;
      if (f.turnTimer <= 0) {
        if (rng.nextDouble() < 0.5) f.dir = -f.dir;
        f.turnTimer = 0.6 + rng.nextDouble() * 1.6;
      }
    }
    f.x += f.dir * speed * dt;
    final margin = f.len * 0.5;
    if (f.x < margin && f.dir < 0) f.dir = 1;
    if (f.x > size.x - margin && f.dir > 0) f.dir = -1;
  }

  // --- Ferrage ---

  void _startReel(SwimmingFish f) {
    hooked = f;
    phase = DivePhase.reeling;
    reelDifficulty = f.s.rarity.difficulty;
    reelFish = 0.5;
    reelTarget = 0.5;
    reelZone = 0.5 - stats.reelZone / 2;
    reelZoneVel = 0;
    reelProgress = 0.35;
    _showBanner('Ça mord !');
  }

  void _updateReel(double dt) {
    final f = hooked!;
    f.wobble += dt * 14;
    f.x = hookX - f.dir * f.len * 0.47;
    f.y = hookY - f.h * 0.08;

    reelRetarget -= dt;
    if (reelRetarget <= 0) {
      final jump = 0.25 + 0.35 * min(1.0, reelDifficulty / 2);
      reelTarget = (reelFish + (rng.nextDouble() * 2 - 1) * jump * 1.6).clamp(0.03, 0.97);
      reelRetarget = (0.5 + rng.nextDouble() * 1.1) / reelDifficulty;
    }
    reelFish += (reelTarget - reelFish) * min(1.0, dt * 2.2 * reelDifficulty);

    final acc = finger ? 2.6 : -2.3;
    reelZoneVel = (reelZoneVel + acc * dt) * (1 - 0.6 * dt);
    reelZone += reelZoneVel * dt;
    final maxZone = 1 - stats.reelZone;
    if (reelZone < 0) {
      reelZone = 0;
      reelZoneVel = -reelZoneVel * 0.3;
    } else if (reelZone > maxZone) {
      reelZone = maxZone;
      reelZoneVel = -reelZoneVel * 0.3;
    }

    final inside = reelFish >= reelZone && reelFish <= reelZone + stats.reelZone;
    reelProgress += dt * (inside ? 0.34 : -0.2 * sqrt(reelDifficulty));
    if (reelProgress >= 1) {
      caught = true;
      _showBanner('Ferré : ${f.s.name} !');
      phase = DivePhase.ascending;
    } else if (reelProgress <= 0) {
      hooked = null;
      f.fleeTimer = 2;
      f.dir = -f.dir;
      _showBanner('Il s\'est échappé…');
      phase = DivePhase.ascending;
    }
  }

  void _updateAscent(double dt) {
    final speed = max(hookY / 1.3, ppm * 30);
    hookY = max(0, hookY - speed * dt);
    final f = hooked;
    if (caught && f != null) {
      f.wobble += dt * 10;
      f.x = hookX;
      f.y = hookY + f.len * 0.4;
    }
    if (hookY <= 0) {
      phase = DivePhase.done;
      endDelay = 0.35;
    }
  }

  void _showBanner(String text) {
    banner = text;
    bannerTime = 1.6;
  }

  // --- Dessin ---

  static Color _waterAt(double depth) {
    const stops = [
      (0.0, Color(0xFF4FB3D9)),
      (40.0, Color(0xFF1F78A8)),
      (120.0, Color(0xFF0E4A73)),
      (250.0, Color(0xFF07263F)),
      (450.0, Color(0xFF020B16)),
    ];
    if (depth <= stops.first.$1) return stops.first.$2;
    for (var i = 1; i < stops.length; i++) {
      if (depth <= stops[i].$1) {
        final a = stops[i - 1], b = stops[i];
        return Color.lerp(a.$2, b.$2, (depth - a.$1) / (b.$1 - a.$1))!;
      }
    }
    return stops.last.$2;
  }

  static double _darknessAt(double depth) => (depth / 260).clamp(0.0, 0.93);

  @override
  void render(Canvas canvas) {
    super.render(canvas);
    if (!_ready) return;
    final w = size.x, h = size.y;
    final screen = Rect.fromLTWH(0, 0, w, h);

    // Eau, plus sombre en profondeur.
    final topDepth = max(0.0, camY / ppm), bottomDepth = max(0.0, (camY + h) / ppm);
    canvas.drawRect(
      screen,
      Paint()..shader = Gradient.linear(Offset.zero, Offset(0, h), [_waterAt(topDepth), _waterAt(bottomDepth)]),
    );

    // Ciel et surface quand on est près du bateau.
    if (camY < 0) {
      final surface = -camY;
      canvas.drawRect(
        Rect.fromLTWH(0, 0, w, surface),
        Paint()..shader = Gradient.linear(Offset.zero, Offset(0, surface), [const Color(0xFFFFD9B0), const Color(0xFFBFE6F5)]),
      );
      final wave = Path()..moveTo(0, surface);
      for (double x = 0; x <= w; x += 8) {
        wave.lineTo(x, surface + sin(x / 26 + clock * 2) * 3);
      }
      wave
        ..lineTo(w, surface + 10)
        ..lineTo(0, surface + 10)
        ..close();
      canvas.drawPath(wave, Paint()..color = const Color(0xFF4FB3D9));
      _drawBoat(canvas, Offset(w / 2, surface));
    }

    canvas.save();
    canvas.translate(0, -camY);

    // Neige marine : des particules fixes dans le monde, qui défilent quand on descend.
    final dot = Paint()..color = const Color(0x40FFFFFF);
    final startCell = (camY / 70).floor();
    for (var c = startCell; c < startCell + h / 70 + 2; c++) {
      if (c < 0) continue;
      final r1 = _hash(c), r2 = _hash(c * 7 + 3);
      canvas.drawCircle(Offset(r1 * w, c * 70 + r2 * 70), 1 + r2 * 1.5, dot);
    }

    // Repères de profondeur.
    final firstMark = max(1, (camY / ppm / 25).ceil());
    for (var m = firstMark; m * 25 * ppm < camY + h; m++) {
      final y = m * 25 * ppm;
      canvas.drawLine(Offset(0, y), Offset(18, y), Paint()..color = const Color(0x55FFFFFF)..strokeWidth = 1);
      _text(canvas, '${m * 25} m', Offset(22, y - 7), size: 11, color: const Color(0x88FFFFFF));
    }

    for (final f in fishes) {
      if (f.y < camY - 100 || f.y > camY + h + 100) continue;
      drawFish(canvas, f.s, Offset(f.x, f.y), length: f.len, dir: f.dir, wobble: f.wobble);
    }

    // Ligne et hameçon.
    canvas.drawLine(
      Offset(w / 2, min(0, camY)),
      Offset(hookX, hookY - 10),
      Paint()
        ..color = const Color(0xAAFFFFFF)
        ..strokeWidth = 1.2,
    );
    _drawHook(canvas, Offset(hookX, hookY));
    if (bumpFlash > 0) {
      canvas.drawCircle(
        Offset(hookX, hookY),
        14 + (0.3 - bumpFlash) * 60,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = Color.fromRGBO(255, 255, 255, bumpFlash * 2),
      );
    }
    canvas.restore();

    // Obscurité : un voile noir percé par la lumière de l'hameçon.
    final dark = _darknessAt(hookY / ppm);
    if (dark > 0.02) {
      final hookScreen = Offset(hookX, hookY - camY);
      canvas.saveLayer(screen, Paint());
      canvas.drawRect(screen, Paint()..color = Color.fromRGBO(0, 4, 12, dark));
      canvas.drawCircle(
        hookScreen,
        stats.lightRadius,
        Paint()
          ..blendMode = BlendMode.dstOut
          ..shader = Gradient.radial(
            hookScreen,
            stats.lightRadius,
            [const Color(0xFFFFFFFF), const Color(0xCCFFFFFF), const Color(0x00FFFFFF)],
            [0, 0.55, 1],
          ),
      );
      canvas.restore();

      // Ce qui brille quand même dans le noir : poissons bioluminescents et éclats des raretés.
      canvas.save();
      canvas.translate(0, -camY);
      for (final f in fishes) {
        if (f.y < camY - 50 || f.y > camY + h + 50) continue;
        if (f.s.glows) {
          final p = Paint()
            ..color = f.s.belly.withValues(alpha: 0.85)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
          for (var i = 0; i < 4; i++) {
            canvas.drawCircle(Offset(f.x + f.dir * (-f.len * 0.25 + i * f.len * 0.15), f.y + f.h * 0.28), 2.6, p);
          }
          canvas.drawCircle(Offset(f.x + f.dir * f.len * 0.3, f.y - f.h * 0.1), 2, Paint()..color = const Color(0xFFFFFFFF));
        }
        if (f.s.rarity.index >= Rarity.rare.index) {
          _drawSparkle(canvas, Offset(f.x, f.y), f.s.rarity.color, dark);
        }
      }
      canvas.restore();
    }

    _drawHud(canvas, w, h);
    if (phase == DivePhase.reeling) _drawReel(canvas, w, h);
  }

  void _drawSparkle(Canvas canvas, Offset p, Color color, double dark) {
    final t = (sin(clock * 3 + p.dx) + 1) / 2;
    final a = dark * (0.25 + 0.5 * t);
    final paint = Paint()
      ..color = color.withValues(alpha: a)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
    canvas.drawCircle(p, 10 + 6 * t, paint);
    final star = Paint()
      ..color = const Color(0xFFFFFFFF).withValues(alpha: a)
      ..strokeWidth = 1.5;
    final r = 8 + 5 * t;
    canvas.drawLine(p - Offset(r, 0), p + Offset(r, 0), star);
    canvas.drawLine(p - Offset(0, r), p + Offset(0, r), star);
  }

  void _drawHook(Canvas canvas, Offset p) {
    canvas.drawCircle(
      p,
      10,
      Paint()
        ..color = const Color(0x66FFF3C4)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    final hook = Path()
      ..moveTo(p.dx, p.dy - 12)
      ..lineTo(p.dx, p.dy - 1)
      ..arcToPoint(Offset(p.dx - 8, p.dy - 4), radius: const Radius.circular(5), clockwise: true);
    canvas.drawPath(
      hook,
      Paint()
        ..color = const Color(0xFFE0E0E0)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round,
    );
  }

  void _drawBoat(Canvas canvas, Offset surface) {
    final c = surface + Offset(0, sin(clock * 1.6) * 2);
    final hull = Path()
      ..moveTo(c.dx - 60, c.dy - 18)
      ..lineTo(c.dx + 60, c.dy - 18)
      ..quadraticBezierTo(c.dx + 50, c.dy + 8, c.dx + 30, c.dy + 8)
      ..lineTo(c.dx - 34, c.dy + 8)
      ..quadraticBezierTo(c.dx - 52, c.dy + 6, c.dx - 60, c.dy - 18)
      ..close();
    canvas.drawPath(hull, Paint()..color = const Color(0xFF8D5A3B));
    canvas.drawRect(Rect.fromLTWH(c.dx - 60, c.dy - 22, 120, 5), Paint()..color = const Color(0xFFB07A52));
    canvas.drawLine(c + const Offset(0, -22), c + const Offset(24, -70), Paint()..color = const Color(0xFF5D4037)..strokeWidth = 3);
  }

  void _drawHud(Canvas canvas, double w, double h) {
    final depth = (hookY / ppm).round();
    _text(canvas, '$depth m', Offset(w - 16, 44), size: 26, bold: true, alignRight: true);

    // Jauge d'air.
    final ratio = (timeLeft / stats.diveTime).clamp(0.0, 1.0);
    final bar = Rect.fromLTWH(16, 50, w * 0.5, 12);
    canvas.drawRRect(RRect.fromRectAndRadius(bar, const Radius.circular(6)), Paint()..color = const Color(0x55000000));
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(bar.left, bar.top, bar.width * ratio, bar.height), const Radius.circular(6)),
      Paint()..color = Color.lerp(const Color(0xFFFF6B6B), const Color(0xFF8BE9FD), ratio)!,
    );
    _text(canvas, 'Air', Offset(16, 30), size: 12, color: const Color(0xCCFFFFFF));

    if (bannerTime > 0 && banner != null) {
      final a = min(1.0, bannerTime * 2);
      _text(canvas, banner!, Offset(w / 2, h * 0.2), size: 26, bold: true, center: true,
          color: Color.fromRGBO(255, 255, 255, a));
    }
  }

  void _drawReel(Canvas canvas, double w, double h) {
    final panel = Rect.fromLTWH(16, h - 190, w - 32, 150);
    canvas.drawRRect(RRect.fromRectAndRadius(panel, const Radius.circular(18)), Paint()..color = const Color(0xCC08182A));
    final f = hooked!;
    _text(canvas, '${f.s.name} · ${f.s.rarity.label}', Offset(panel.center.dx, panel.top + 14),
        size: 15, bold: true, center: true, color: f.s.rarity.color);

    final bar = Rect.fromLTWH(panel.left + 18, panel.top + 52, panel.width - 36, 34);
    canvas.drawRRect(RRect.fromRectAndRadius(bar, const Radius.circular(10)), Paint()..color = const Color(0xFF16324F));
    final zone = Rect.fromLTWH(bar.left + bar.width * reelZone, bar.top, bar.width * stats.reelZone, bar.height);
    final inside = reelFish >= reelZone && reelFish <= reelZone + stats.reelZone;
    canvas.drawRRect(
      RRect.fromRectAndRadius(zone, const Radius.circular(10)),
      Paint()..color = inside ? const Color(0xCC7CFC9A) : const Color(0x997CB8FC),
    );
    drawFish(canvas, f.s, Offset(bar.left + bar.width * reelFish, bar.center.dy),
        length: 30, dir: 1, wobble: clock * 12, showMouth: false);

    final prog = Rect.fromLTWH(bar.left, bar.bottom + 14, bar.width, 10);
    canvas.drawRRect(RRect.fromRectAndRadius(prog, const Radius.circular(5)), Paint()..color = const Color(0xFF16324F));
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(prog.left, prog.top, prog.width * reelProgress.clamp(0, 1), prog.height),
          const Radius.circular(5)),
      Paint()..color = const Color(0xFFFFD54F),
    );
    _text(canvas, 'Maintiens le doigt pour pousser la zone vers la droite', Offset(panel.center.dx, prog.bottom + 8),
        size: 11, center: true, color: const Color(0xAAFFFFFF));
  }

  static double _hash(int n) {
    final x = sin(n * 12.9898) * 43758.5453;
    return x - x.floorToDouble();
  }

  void _text(Canvas canvas, String s, Offset at,
      {double size = 14, Color color = const Color(0xFFFFFFFF), bool bold = false, bool center = false, bool alignRight = false}) {
    final tp = TextPainter(
      text: TextSpan(
        text: s,
        style: TextStyle(
          fontSize: size,
          color: color,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
          shadows: const [Shadow(color: Color(0x88000000), blurRadius: 4)],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    var dx = at.dx;
    if (center) dx -= tp.width / 2;
    if (alignRight) dx -= tp.width;
    tp.paint(canvas, Offset(dx, at.dy));
  }
}
