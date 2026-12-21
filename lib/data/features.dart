import '../lang.dart';

/// Éléments de l'interface qui se débloquent au fil des niveaux, avec leur bulle d'explication.
/// Au début, l'écran est presque vide : seulement « Lancer la ligne ».
enum Feature {
  canne(2, Tr('Les améliorations', 'Upgrades'), Tr('Dépense ton or pour améliorer ta canne. Commence par le plomb : l\'hameçon descend plus vite.', 'Spend your gold to upgrade your rod. Start with the sinker: the hook goes down faster.')),
  cartes(3, Tr('Les cartes', 'Cards'), Tr('Les cartes changent ta façon de pêcher et se gardent pour toujours. La première est offerte !', 'Cards change the way you fish and are yours forever. The first one is free!')),
  bestiaire(4, Tr('Le bestiaire', 'The bestiary'), Tr('Chaque espèce et chaque variante que tu attrapes y est notée. Les plus rares vivent tout au fond.', 'Every species and variant you catch is recorded there. The rarest ones live at the very bottom.')),
  poissonDuJour(6, Tr('Le poisson du jour', 'The fish of the day'), Tr('Une espèce par jour vaut 3 fois plus cher jusqu\'à minuit.', 'Each day, one species is worth 3 times more until midnight.')),
  defis(8, Tr('Les quêtes du jour', 'Daily quests'), Tr('Trois petites quêtes chaque jour, payées en or et en écailles. Les trois réussies donnent un bonus.', 'Three small quests every day, paid in gold and scales. Complete all three for a bonus.')),
  boutique(10, Tr('L\'échoppe', 'The shop'), Tr('Dépense tes écailles : des appâts pour la prochaine plongée, et des paquets de cartes.', 'Spend your scales on bait for your next dive and on card packs.')),
  port(15, Tr('Le port', 'The port'), Tr('Achète des bateaux qui pêchent pour toi, même quand le jeu est fermé. Reviens vider leur cale !', 'Buy boats that fish for you, even when the game is closed. Come back to empty their holds!')),
  ascension(25, Tr('L\'ascension', 'Ascension'), Tr('Repars au niveau 1 en gagnant des perles. Les perles améliorent tes cartes, et chaque ascension donne +50 % d\'or et d\'XP, et +25 % d\'écailles et de perles, pour toujours.', 'Start again at level 1 and earn pearls. Pearls upgrade your cards, and each ascension gives +50% gold and XP, and +25% scales and pearls, forever.'));

  const Feature(this.level, this._title, this._tip);

  /// Niveau du joueur à partir duquel l'élément apparaît.
  final int level;
  final Tr _title;
  String get title => _title.text;
  final Tr _tip;
  String get tip => _tip.text;
}
