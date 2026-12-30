import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:shared_preferences/shared_preferences.dart';

import '../data/daily.dart';
import '../data/species.dart';
import '../data/variants.dart';
import '../game/dive_game.dart';

/// Le bulletin de la plongée en cours, sur le site seulement. Safari peut fermer la page et la recharger au milieu
/// d'une pêche (mémoire) : au retour, l'accueil rend les prises et relance le combat de boss (home_screen.dart).
/// Écrit pendant la plongée, effacé dès qu'elle se termine, de quelque façon que ce soit.
class DiveSlip {
  const DiveSlip({required this.world, required this.baits, required this.outcome, this.boss});

  static const _key = 'plongee_en_cours';

  final int world;

  /// Les appâts partis avec cette plongée.
  final List<Bait> baits;

  /// Ce qui était déjà pris quand la page s'est fermée.
  final DiveOutcome outcome;

  /// Le boss qu'on était en train de combattre.
  final Species? boss;

  bool get caughtSomething => outcome.catches.isNotEmpty || outcome.chests.isNotEmpty;

  static Future<void> write(int world, List<Bait> baits, DiveGame game) async {
    if (!kIsWeb) return;
    final (:outcome, :boss) = game.slip;
    final text = jsonEncode({
      'monde': world,
      'appats': [for (final b in baits) b.name],
      'boss': boss?.id,
      'prises': [for (final f in outcome.catches) [f.species.id, f.variant.index, f.mutation.index, f.mult, f.xpMult]],
      'coffres': [for (final c in outcome.chests) [c.tier.index, c.depth]],
      'profondeur': outcome.maxDepth,
      'coffre_bonus': outcome.chestBonus,
      'equipe': outcome.team,
    });
    await (await SharedPreferences.getInstance()).setString(_key, text);
  }

  static Future<void> clear() async {
    if (!kIsWeb) return;
    await (await SharedPreferences.getInstance()).remove(_key);
  }

  /// Le bulletin laissé par une plongée interrompue. Il n'est rendu qu'une fois.
  static Future<DiveSlip?> take() async {
    if (!kIsWeb) return null;
    final prefs = await SharedPreferences.getInstance();
    final text = prefs.getString(_key);
    if (text == null) return null;
    await prefs.remove(_key);
    try {
      final j = jsonDecode(text) as Map<String, dynamic>;
      final boss = j['boss'] as String?;
      return DiveSlip(
        world: j['monde'] as int,
        baits: [for (final n in j['appats'] as List) Bait.values.byName(n as String)],
        boss: boss == null ? null : speciesById(boss),
        outcome: DiveOutcome(
          catches: [
            for (final [id as String, v as int, m as int, mult as num, xp as num] in (j['prises'] as List).cast<List<dynamic>>())
              HookedFish(speciesById(id), Variant.values[v], Mutation.values[m], mult.toDouble(), xp.toDouble()),
          ],
          chests: [
            for (final [tier as int, depth as num] in (j['coffres'] as List).cast<List<dynamic>>()) ChestFound(ChestTier.values[tier], depth.toDouble()),
          ],
          maxDepth: (j['profondeur'] as num).toDouble(),
          chestBonus: (j['coffre_bonus'] as num).toDouble(),
          team: j['equipe'] as int,
        ),
      );
    } catch (_) {
      return null; // Bulletin illisible (version d'avant) : tant pis.
    }
  }
}
