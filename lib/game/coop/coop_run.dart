import 'dart:math';
import 'dart:ui';

import 'package:flutter/foundation.dart' show visibleForTesting;

import '../../data/coop.dart';

/// Terrain commun, le même sur tous les téléphones ; l'écran l'agrandit ou le réduit.
const coopW = 400.0, coopH = 720.0;

/// Tirage identique sur Android et sur le site : Random ne le garantit pas.
class CoopDice {
  CoopDice(int seed) : _x = seed % 2147483646 + 1 {
    for (var i = 0; i < 4; i++) {
      next();
    }
  }
  int _x;
  double next() => (_x = _x * 16807 % 2147483647) / 2147483647;
  int upTo(int n) => (next() * n).floor().clamp(0, n - 1);
  double between(double a, double b) => a + (b - a) * next();
}

/// Un essai en cours, vu par ce téléphone. Le défi y lit le temps, les hameçons et les prises, et y annonce ce qui m'arrive.
class CoopRun {
  CoopRun({required this.level, required this.seed, required this.names, required this.me, required this.send, required this.time, this.kept = 0})
      : hooks = [for (var i = 0; i < names.length; i++) Offset(coopW * (i + 1) / (names.length + 1), 150)];

  final CoopLevel level;
  final int seed;
  final List<String> names;

  /// Contre un boss : ce qui reste de la barre après l'échec précédent, le même chez tous.
  final int kept;

  /// Donné par les boss : la barre remplie, envoyée avec une défaite pour que le groupe en garde la moitié.
  int Function()? score;

  /// Ma place dans le groupe : ma couleur.
  final int me;

  /// Envoie au groupe : « hit », « take », « won », « blame ».
  final void Function(Map<String, dynamic>) send;

  /// Secondes depuis le départ, à l'heure du groupe. Négatif pendant le compte à rebours.
  final double Function() time;

  /// Hameçons de tous ; le mien suit mon doigt, les autres arrivent du groupe.
  final List<Offset> hooks;
  Offset get hook => hooks[me];
  int get players => names.length;

  /// Prises confirmées par le groupe : qui, et quand.
  final Map<String, (int, double)> takes = {};

  /// Demandées par moi, pas encore confirmées : on ne les demande pas deux fois.
  final Set<String> _asked = {};

  bool _over = false;

  void take(String id) {
    if (_over || takes.containsKey(id) || !_asked.add(id)) return;
    send({'a': 'take', 'id': id});
  }

  bool gone(String id) => takes.containsKey(id) || _asked.contains(id);

  void hit(String why) => _end({'a': 'hit', 'why': why});
  void won() => _end({'a': 'won'});

  /// Perdu à cause du temps : le nom à montrer est le même pour tous.
  void blame(int? who, String why) => _end({'a': 'blame', 'who': who == null ? null : names[who], 'why': why});

  void _end(Map<String, dynamic> m) {
    if (_over) return;
    _over = true;
    send({...m, if (m['a'] != 'won' && score != null) 'bar': score!()});
  }
}

/// Un défi : son calcul, son dessin, et ce qu'affiche le haut de l'écran.
abstract class CoopStage {
  CoopStage(this.run);
  final CoopRun run;

  /// Chaque image, une fois parti.
  void tick(double t);
  void draw(Canvas canvas, double t);

  /// Dessiné par-dessus les hameçons.
  void drawOver(Canvas canvas, double t) {}

  /// Avancée du groupe, de 0 à 1.
  double progress(double t);

  /// Une ligne par joueur si chacun a son but : (fait, à faire).
  (int, int)? share(int i) => null;
  String label(double t);
  double timeLeft(double t) => max(0, run.level.seconds - t);

  /// Pour les essais automatiques : à quel point il est mauvais d'aller en [p], atteint dans [away] secondes.
  @visibleForTesting
  double cost(Offset p, double t, double away);

  /// Mon rôle du moment, quand le défi en donne un.
  String? hint(double t) => null;

  /// Faux pour les prises qui ne servent qu'au calcul (lignes, hauteur du coffre).
  bool audible(String id) => !id.startsWith('v');

  /// Une prise vient d'être confirmée (son, vibration).
  bool good(String id, int by) => true;
}
