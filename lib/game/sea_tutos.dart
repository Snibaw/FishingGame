part of 'dive_game.dart';

/// Ce qu'on ne devine pas tout seul en descendant. Aucun texte ne reste dans la mer : la première fois, l'écran
/// passe au noir sauf autour de la chose, un doigt montre le geste, et le jeu attend un toucher.
enum SeaTuto { banc, portailOr, portailBleu, trouNoir, geant, lave, elan, predateur, carapace }

extension SeaTutos on DiveGame {
  /// Affiche le tuto [t] s'il n'a jamais été vu. [target] : ce qu'il éclaire, en coordonnées de l'écran.
  /// Vrai s'il vient de s'ouvrir.
  bool seaTuto(SeaTuto t, Offset Function() target) {
    // Seulement dans une vraie plongée : ni les premières, ni l'entraînement, ni le direct.
    if (!lively || spectating || phase != DivePhase.descending) return false;
    if (_seaTuto != null || _swipeTuto || _brakeTuto == 1) return false;
    // Jamais deux coup sur coup. Le trou noir ne peut pas attendre : sans le geste, il nous aspire.
    if (t != SeaTuto.trouNoir && clock - _seaTutoClosed < 20) return false;
    final key = 'vu_${t.name}';
    if (stats.cards.bossTutosSeen.contains(key) || !_bossTutosTaught.add(key)) return false;
    _seaTuto = t;
    _seaTarget = target;
    _seaTutoTime = 0;
    bannerTime = 0;
    _tapAt = -1;
    boosts.cancelPlunge();
    return true;
  }

  /// Fermé avant d'avoir pu être lu : il n'est pas compté comme vu.
  void _dropSeaTuto() {
    _bossTutosTaught.remove('vu_${_seaTuto!.name}');
    _seaTuto = null;
    _seaTarget = null;
  }

  void _closeSeaTuto({bool now = false}) {
    // Un doigt qui guidait déjà ne doit pas le fermer avant qu'on l'ait vu.
    if (!now && _seaTutoTime < 0.8) return;
    _seaTuto = null;
    _seaTarget = null;
    _seaTutoClosed = clock;
    _tapAt = -1;
    boosts._lastP.clear();
    boosts._lastA.clear();
    Feel.light();
  }

  void _drawSeaTuto(Canvas canvas, double w, double h) {
    final tuto = _seaTuto!;
    final at = _seaTarget!();
    final radius = switch (tuto) {
      SeaTuto.banc => w * 0.46,
      SeaTuto.geant => 110.0,
      SeaTuto.trouNoir => 100.0,
      SeaTuto.elan => DiveGame.powerRadius + 12,
      _ => 68.0,
    };
    final fade = min(1.0, _seaTutoTime / 0.3);
    final hole = Rect.fromCircle(center: at, radius: radius);
    canvas.drawPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(Offset.zero & Size(w, h))
          ..addOval(hole),
        Paint()..color = Color.fromRGBO(0, 8, 20, 0.86 * fade));
    final glow = (sin(_seaTutoTime * 5) + 1) / 2;
    canvas.drawOval(
        hole.inflate(2 + 3 * glow),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = Color.fromRGBO(255, 209, 102, (0.5 + 0.5 * glow) * fade));

    final text = switch (tuto) {
      SeaTuto.banc => tr('Passe à travers sans rien toucher :\nun poisson rare arrive !', 'Cross it without touching anything:\na rare fish shows up!'),
      SeaTuto.portailOr => tr('Passe dans le portail doré :\nil mène à la salle au trésor.', 'Go through the golden portal:\nit leads to the treasure room.'),
      SeaTuto.portailBleu => tr('Passe dans le portail bleu :\nil t\'emmène bien plus bas.', 'Go through the blue portal:\nit takes you much deeper.'),
      SeaTuto.trouNoir => tr('Fais des ronds avec ton doigt :\nle trou noir te lance vers le fond.', 'Circle with your finger:\nthe black hole flings you down.'),
      SeaTuto.geant => tr('Il t\'emmène vers le fond :\ngarde ton doigt sur lui.', 'It takes you down:\nkeep your finger on it.'),
      SeaTuto.lave => tr('Longe la paroi pour foncer.\nSi tu la touches, la lave s\'éteint.', 'Hug the wall to speed up.\nTouch it and the lava goes out.'),
      SeaTuto.elan => tr('Élan plein !\nAppuie sur le bouton pour plonger.', 'Momentum full!\nTap the button to plunge.'),
      SeaTuto.carapace => tr('Cogne sa carapace autant de fois qu\'indiqué,\npuis attrape-le par la bouche.', 'Hit its shell as many times as shown,\nthen catch it by the mouth.'),
      SeaTuto.predateur => tr('Il va foncer !\nGlisse sur le côté pour l\'esquiver.', 'It\'s about to charge!\nSlide sideways to dodge it.'),
    };
    // Le texte, là où il reste de la place : sous la chose si elle est en haut, sinon au-dessus.
    final ty = (at.dy < h * 0.5 ? at.dy + radius + 26 : at.dy - radius - 76).clamp(70.0, h - 150);
    _text(canvas, text, Offset(w / 2, ty), size: 17, bold: true, center: true, color: Color.fromRGBO(255, 255, 255, fade));

    // Le doigt fait le geste.
    final s = _seaTutoTime;
    final sway = sin(s * 2.6);
    final (Offset finger, bool tap) = switch (tuto) {
      SeaTuto.trouNoir => (at + Offset(cos(s * 4), sin(s * 4)) * 68, false),
      SeaTuto.elan => (at + Offset(0, 6 + 10 * sin(s * 5).abs()), true),
      SeaTuto.banc => (at + Offset(sin(s * 4) * radius * 0.3, -radius * 0.7 + (s % 2) / 2 * radius * 1.4), false),
      SeaTuto.predateur => (Offset(hookX + sway * 90, hookY - camY + 90), false),
      SeaTuto.lave => (at + Offset(34 + 8 * sway, 20), false),
      _ => (Offset.lerp(Offset(hookX, hookY - camY), at, Curves.easeInOut.transform(min(1.0, (s % 1.8) / 1.3)))!, false),
    };
    final icon = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(Icons.touch_app_rounded.codePoint),
        style: const TextStyle(fontFamily: 'MaterialIcons', fontSize: 58, color: Color(0xFFFFFFFF), shadows: [Shadow(color: Color(0xCC000000), blurRadius: 8)]),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final tip = Offset(finger.dx.clamp(30.0, w - 30), finger.dy.clamp(30.0, h - 70));
    if (tap) canvas.drawCircle(at, radius * (0.4 + 0.5 * ((s * 1.6) % 1)), Paint()..style = PaintingStyle.stroke..strokeWidth = 3..color = const Color(0x88FFFFFF));
    icon.paint(canvas, tip - Offset(icon.width * 0.42, 6));
    icon.dispose();

    if (s > 0.8) {
      final blink = (sin(s * 5) + 1) / 2;
      _text(canvas, tr('Touche l\'écran pour continuer', 'Tap the screen to continue'), Offset(w / 2, h - 60), size: 14, center: true,
          color: Color.fromRGBO(255, 209, 102, 0.5 + 0.5 * blink));
    }
  }
}
