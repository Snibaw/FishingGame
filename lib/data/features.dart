/// Éléments de l'interface qui se débloquent au fil des niveaux, avec leur bulle d'explication.
/// Au début, l'écran est presque vide : seulement « Lancer la ligne ».
enum Feature {
  canne(2, 'Les améliorations', 'Dépense ton or pour améliorer ta canne. Commence par le plomb : l\'hameçon descend plus vite.'),
  cartes(3, 'Les cartes', 'Les cartes changent ta façon de pêcher et se gardent pour toujours. La première est offerte !'),
  bestiaire(4, 'Le bestiaire', 'Chaque espèce et chaque variante que tu attrapes y est notée. Les plus rares vivent tout au fond.'),
  poissonDuJour(6, 'Le poisson du jour', 'Une espèce par jour vaut 3 fois plus cher jusqu\'à minuit.'),
  defis(8, 'Les quêtes du jour', 'Trois petites quêtes chaque jour, payées en or et en écailles. Les trois réussies donnent un bonus.'),
  boutique(10, 'L\'échoppe', 'Dépense tes écailles : des appâts pour la prochaine plongée, et des paquets de cartes.'),
  maree(12, 'La marée', 'Chaque heure, pendant 5 minutes, la marée haute donne un bonus qui change : plus d\'or, plus de shinies, plus de coffres…'),
  port(15, 'Le port', 'Achète des bateaux qui pêchent pour toi, même quand le jeu est fermé. Reviens vider leur cale !'),
  ascension(25, 'L\'ascension', 'Repars au niveau 1 en gagnant des perles. Les perles améliorent tes cartes, et chaque ascension donne +25 % sur toutes tes monnaies, pour toujours.');

  const Feature(this.level, this.title, this.tip);

  /// Niveau du joueur à partir duquel l'élément apparaît.
  final int level;
  final String title;
  final String tip;
}
