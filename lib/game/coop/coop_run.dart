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
  CoopRun({required this.level, required this.seed, required this.names, required this.me, required this.send, required this.time, this.kept = 0, this.gear = const []})
      : hooks = [for (var i = 0; i < names.length; i++) Offset(coopW * (i + 1) / (names.length + 1), 150)];

  final CoopLevel level;
  final int seed;
  final List<String> names;

  /// Contre un boss : ce qui reste de la barre après l'échec précédent, le même chez tous.
  final int kept;

  /// Donné par les boss : la barre remplie, envoyée avec une défaite pour que le groupe en garde la moitié.
  int Function()? score;

  /// L'hameçon et la traînée de chacun.
  final List<(String, String)> gear;
  (String, String) gearOf(int i) => i < gear.length ? gear[i] : ('classique', 'classique');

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

  /// Les défis d'étoile manqués par quelqu'un du groupe (« z<défi>.<joueur> »), à part des prises.
  final Set<String> faults = {};
  void fault(StarRule rule) => take('z${rule.index}.$me');
  bool faulted(StarRule rule) => faults.any((f) => f.startsWith('z${rule.index}.'));

  /// Les défis réussis (1 pour la 2ᵉ étoile, 2 pour la 3ᵉ) à [t] secondes, et le moment de la victoire.
  int Function(double t)? judge;
  double? wonAt;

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
  CoopStage(this.run) {
    run.judge = (t) => (earned(run.level.stars.$1, t) ? 1 : 0) | (earned(run.level.stars.$2, t) ? 2 : 0);
  }
  final CoopRun run;

  /// Le défi est-il réussi, la victoire tombant à [t] ? Se juge sur ce que tout le groupe sait.
  bool earned(CoopStar s, double t) =>
      !run.faulted(s.rule) &&
      switch (s.rule) {
        StarRule.fast => t <= s.n,
        StarRule.clean => mistakes == 0,
        _ => true,
      };

  /// Ratés qui ne font pas perdre.
  int get mistakes => 0;

  /// Ce téléphone est-il en train de manquer ce défi ?
  bool broken(StarRule rule) {
    final others = [for (var i = 0; i < run.players; i++) if (i != run.me) run.hooks[i]];
    return switch (rule) {
      StarRule.low => run.hook.dy < coopH / 2,
      StarRule.centre => !const Rect.fromLTRB(60, 150, 340, 570).contains(run.hook),
      StarRule.apart => others.any((h) => (h - run.hook).distance < 50),
      StarRule.together => others.any((h) => (h - run.hook).distance > 170),
      _ => false,
    };
  }

  /// Chaque image : signale au groupe un défi manqué. Trois secondes pour se placer.
  void watch(double t) {
    if (t < 3) return;
    for (final s in [run.level.stars.$1, run.level.stars.$2]) {
      if (broken(s.rule)) run.fault(s.rule);
    }
  }

  /// L'hameçon est-il posé sous le doigt (défis à toucher) plutôt que poussé ?
  bool get direct => false;
  void down(double t) {}
  void slide(Offset from, Offset to, double t) {}
  void up(double t) {}

  /// Chaque image, une fois parti.
  void tick(double t);
  void draw(Canvas canvas, double t);

  /// Dessiné par-dessus les hameçons.
  void drawOver(Canvas canvas, double t) {}

  /// Avancée du groupe, de 0 à 1.
  double progress(double t);

  /// Une ligne par joueur si chacun a son but : (fait, à faire).
  (int, int)? share(int i) => null;

  /// Les réussites d'un joueur, montrées dans les scores après la victoire. Null : ce défi n'en a pas par joueur.
  int? tally(int i) => share(i)?.$1;

  /// Les poissons pêchés par [i] dans la manche ; 0 pour les défis sans pêche.
  int fishTaken(int i) => 0;

  /// Combien de prises de ce nom [i] a faites.
  int took(int i, String prefix) => takes(prefix).where((e) => e.value.$1 == i).length;
  Iterable<MapEntry<String, (int, double)>> takes(String prefix) => run.takes.entries.where((e) => e.key.startsWith(prefix));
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
