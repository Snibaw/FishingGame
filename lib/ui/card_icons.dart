import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../data/cards.dart';
import '../game/dive_game.dart' show powerArt, powerIcons;
import 'theme.dart';

/// Un symbole par carte : on la reconnaît sans lire son nom.
const _icons = {
  'double_crochet': Icons.phishing_rounded,
  'verrou_hamecon': Icons.lock_rounded,
  'oeil_shiny': Icons.visibility_rounded,
  'chasseur_tresors': Icons.inventory_2_rounded,
  'aimant': Icons.attractions_rounded,
  'seconde_chance': Icons.replay_rounded,
  'coupe_fil': Icons.content_cut_rounded,
  'sonar': Icons.radar_rounded,
  'poumons_acier': Icons.air_rounded,
  'lampe_frontale': Icons.flashlight_on_rounded,
  'lest': Icons.fitness_center_rounded,
  'main_sure': Icons.pan_tool_rounded,
  'fil_tresse': Icons.cable_rounded,
  'expert_ferrage': Icons.gps_fixed_rounded,
  'plongeur_profond': Icons.scuba_diving_rounded,
  'peau_dure': Icons.health_and_safety_rounded,
  'ricochet': Icons.call_missed_outgoing_rounded,
  'bancs_fournis': Icons.workspaces_rounded,
  'chasseur_boss': Icons.dangerous_rounded,
  'funambule': Icons.surfing_rounded,
  'nerfs_acier': Icons.psychology_rounded,
  'second_souffle': Icons.bubble_chart_rounded,
  'combo_fou': Icons.whatshot_rounded,
  'sens_marche': Icons.storefront_rounded,
  'sagesse': Icons.school_rounded,
  'collectionneur': Icons.collections_bookmark_rounded,
  'ecailleur': Icons.layers_rounded,
  'perlier': Icons.trip_origin_rounded,
  'coup_chance': Icons.casino_rounded,
  'premier_lancer': Icons.wb_twilight_rounded,
  'fidele': Icons.favorite_rounded,
  'trophee_boss': Icons.emoji_events_rounded,
  'chance_shiny': Icons.auto_awesome_rounded,
  'treve': Icons.handshake_rounded,
  'catalyseur': Icons.science_rounded,
  'echo_coquille': Icons.graphic_eq_rounded,
  'cocon_taille': Icons.open_in_full_rounded,
  'cocon_mutant': Icons.egg_rounded,
  'evolution_legendaire': Icons.upgrade_rounded,
  'coeur_froid': Icons.ac_unit_rounded,
  'maitre_trempe': Icons.water_drop_rounded,
  'pare_geyser': Icons.shield_rounded,
  'forgeron_abysses': Icons.hardware_rounded,
  'ecaille_braise': Icons.local_fire_department_rounded,
  'sang_magma': Icons.volcano_rounded,
  'stabilisateur': Icons.balance_rounded,
  'oeil_etoiles': Icons.remove_red_eye_rounded,
  'comete_doree': Icons.star_rounded,
  'chasseur_eclipse': Icons.brightness_2_rounded,
  'lien_celeste': Icons.hub_rounded,
  'ame_cosmos': Icons.public_rounded,
  'mutagene': Icons.biotech_rounded,
  'roi_lagon': Icons.beach_access_rounded,
  'gardien_recif': Icons.grass_rounded,
  'grand_large': Icons.waves_rounded,
  'veilleur_crepuscule': Icons.nightlight_round,
  'seigneur_abysses': Icons.dark_mode_rounded,
  'maitre_fosse': Icons.arrow_drop_down_circle_rounded,
  'sardinier': Icons.set_meal_rounded,
  'petits_tresors': Icons.savings_rounded,
  'poissonnier': Icons.shopping_basket_rounded,
  'thonier': Icons.directions_boat_filled_rounded,
  'roche_secrete': Icons.terrain_rounded,
  'lumieres_profondes': Icons.lightbulb_rounded,
  'coffre_chanceux': Icons.redeem_rounded,
  'nez_tresor': Icons.travel_explore_rounded,
  'pilleur_epaves': Icons.explore_rounded,
  'coffre_ecailles': Icons.all_inbox_rounded,
  'marche_du_jour': Icons.today_rounded,
  'appat_du_jour': Icons.notifications_active_rounded,
  'naturaliste': Icons.menu_book_rounded,
  'mouette_apprivoisee': Icons.flutter_dash_rounded,
  'relance': Icons.refresh_rounded,
  'main_doree': Icons.back_hand_rounded,
  'grand_choix': Icons.view_carousel_rounded,
  'doublon': Icons.filter_none_rounded,
  'deux_mains': Icons.sign_language_rounded,
  'ame_ancienne': Icons.self_improvement_rounded,
  'crochet_sup': Icons.add_link_rounded,
  'hamecon_total': Icons.all_inclusive_rounded,
  'quatrieme_choix': Icons.filter_4_rounded,
  'marin_mousse': Icons.cleaning_services_rounded,
  'marin_bosco': Icons.engineering_rounded,
  'marin_cuisinier': Icons.soup_kitchen_rounded,
  'marin_vigie': Icons.visibility_rounded,
  'marin_vieux_loup': Icons.elderly_rounded,
  'marin_contrebandier': Icons.no_luggage_rounded,
  'marin_apprentie': Icons.backpack_rounded,
  'marin_mareyeur': Icons.local_shipping_rounded,
  'marin_plongeur': Icons.scuba_diving_rounded,
  'marin_harponneur': Icons.gps_fixed_rounded,
  'marin_dresseur': Icons.flutter_dash_rounded,
  'marin_chef_quai': Icons.assignment_rounded,
  'marin_capitaine': Icons.military_tech_rounded,
  'marin_timonier': Icons.explore_rounded,
  'marin_perliere': Icons.trip_origin_rounded,
  'marin_epaves': Icons.inventory_2_rounded,
  'marin_matelot': Icons.sailing_rounded,
  'marin_second': Icons.badge_rounded,
  'marin_cartographe': Icons.map_rounded,
  'marin_amiral': Icons.stars_rounded,
  'marin_joueur': Icons.style_rounded,
  'marin_nageur': Icons.pool_rounded,
  'marin_conteuse': Icons.auto_stories_rounded,
  'marin_pilote': Icons.speed_rounded,
  'marin_soigneuse': Icons.healing_rounded,
  'marin_tresorier': Icons.account_balance_wallet_rounded,
  'marin_ligne': Icons.phishing_rounded,
};

/// Les dessins de chaque carte : le symbole principal (ce qu'elle donne), puis après « + » le petit symbole qui précise
/// (profondeur, boss…). « /sardine » désigne un poisson du jeu. Un pouvoir a son dessin dans [powerArt].
const _art = {
  'double_crochet': 'double_hamecon',
  'verrou_hamecon': 'coop_cadenas',
  'oeil_shiny': 'variante',
  'chasseur_tresors': 'chest',
  'aimant': 'aimant',
  'seconde_chance': 'seconde_chance',
  'coupe_fil': 'ciseaux',
  'sonar': 'p_sonar_flash',
  'poumons_acier': 'poumons',
  'lampe_frontale': 'lanterne',
  'lest': 'plomb',
  'main_sure': 'ferrage',
  'fil_tresse': 'moulinet',
  'expert_ferrage': 'ferrage+xp',
  'plongeur_profond': 'poumons+profondeur',
  'peau_dure': 'combinaison',
  'ricochet': 'p_onde_choc',
  'bancs_fournis': 'banc',
  'chasseur_boss': 'crane',
  'funambule': 'frole+coin',
  'nerfs_acier': 'coque+coin',
  'second_souffle': 'frole+p_bulle_air',
  'combo_fou': 'flamme',
  'sens_marche': 'prix',
  'sagesse': 'xp',
  'collectionneur': 'scale',
  'ecailleur': 'grattoir',
  'perlier': 'pearl',
  'coup_chance': 'coin+star',
  'premier_lancer': 'coin+calendrier',
  'fidele': 'calendrier+coin',
  'trophee_boss': 'trophy+crane',
  'chance_shiny': 'variante',
  'treve': 'coque',
  'catalyseur': 'mutation',
  'echo_coquille': 'banc',
  'cocon_taille': 'mutation',
  'cocon_mutant': 'variante',
  'evolution_legendaire': 'crane',
  'coeur_froid': 'glaciere',
  'maitre_trempe': 'trempe',
  'pare_geyser': 'coque',
  'forgeron_abysses': 'pince',
  'ecaille_braise': 'scale',
  'sang_magma': 'coin+xp',
  'stabilisateur': 'ancre_gravite',
  'oeil_etoiles': 'fil_etoiles',
  'comete_doree': 'coin+star',
  'chasseur_eclipse': 'coin+xp',
  'lien_celeste': 'lanterne',
  'ame_cosmos': 'variante+coin',
  'mutagene': 'mutation',
  'roi_lagon': 'coin+profondeur',
  'gardien_recif': 'coin+profondeur',
  'grand_large': 'coin+profondeur',
  'veilleur_crepuscule': 'coin+profondeur',
  'seigneur_abysses': 'coin+profondeur',
  'maitre_fosse': 'coin+profondeur',
  'sardinier': 'coin+/sardine',
  'petits_tresors': 'coin+/hippocampe',
  'poissonnier': 'coin+/dorade',
  'thonier': 'coin+/thon',
  'roche_secrete': 'coin+/merou',
  'lumieres_profondes': 'coin+/lanterne',
  'coffre_chanceux': 'chest+star',
  'nez_tresor': 'chest',
  'pilleur_epaves': 'coin+chest',
  'coffre_ecailles': 'scale+chest',
  'marche_du_jour': 'prix+calendrier',
  'appat_du_jour': 'calendrier',
  'naturaliste': 'book',
  'mouette_apprivoisee': 'bottle',
  'relance': 'card+exchange',
  'grand_choix': 'card',
  'doublon': 'card+jumeau',
  'ame_ancienne': 'ascension',
  'esprit_equipe': 'xp',
  'froleur': 'frole',
  'commande_speciale': 'prix',
  'tresor_partage': 'chest',
  'crochet_sup': 'double_hamecon',
  'hamecon_total': 'p_gros_hamecon',
  'quatrieme_choix': 'card',
  'main_doree': 'main_doree',
  'eclat_inedit': 'variante',
  'deux_mains': 'deux_mains',
  'ligne_jumelle': 'ligne_jumelle',
  // Phase 2
  'tresor_flots': 'coin',
  'savoir_marin': 'xp',
  'or_fossile': 'coin',
  'memoire_ancestrale': 'xp',
  'lingot_magma': 'coin',
  'flammes_savoir': 'xp',
  'poussiere_stellaire': 'coin',
  'eveil_cosmique': 'xp',
  'saut_bulle': 'bulle_saut',
  'bulle_tetue': 'bulle_saut+seconde_chance',
  'quitte_triple': 'triple_hamecon',
  'chaine_infernale': 'triple_hamecon+apex',
  'de_capitaine': 'de_casino',
  'pluie_coffres': 'pluie_coffres',
  'fievre_doree': 'sablier_or',
  'main_chaude': 'etoile_cosmique',
  'danseur_courants': 'ailes_esquive',
  'halo_esquive': 'ailes_esquive',
  'pisteur_especes': 'radar_espece',
  'turbo_elan': 'ailes_esquive',
  'double_mutation': 'mutation+etoile_cosmique',
  'maitre_etoiles': 'etoile_cosmique',
  'chasseur_squelettes': 'crane_squelette',
  'aimant_abyssal': 'aimant_abyssal',
  'appetit_sans_fin': 'triple_hamecon',
  'echo_boss': 'couronne_apex',
  'courant_or': 'sablier_or',
  'surcharge_appat': 'boite',
};

IconData cardIcon(CardDef c) =>
    _icons[c.id] ??
    powerIcons[c.id] ??
    switch (c.family) {
      CardFamily.gameplay => Icons.sports_esports_rounded,
      CardFamily.bonus => Icons.trending_up_rounded,
      CardFamily.meta => Icons.auto_awesome_rounded,
      CardFamily.pouvoir => Icons.flash_on_rounded,
      CardFamily.marin => Icons.sailing_rounded,
    };

/// L'image d'une carte : le portrait d'un marin posé sur le bas du cadre, sinon son symbole au centre.
class CardPicture extends StatelessWidget {
  const CardPicture(this.card, {super.key, required this.iconSize, this.shadows, this.margin = EdgeInsets.zero});
  final CardDef card;

  /// Taille du symbole ; un portrait, lui, remplit la place.
  final double iconSize;
  final List<Shadow>? shadows;

  /// Espace laissé autour d'un portrait.
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) {
    final icon = CardArt(card, size: iconSize, shadows: shadows);
    if (!card.isSailor) return icon;
    return Padding(
      padding: margin,
      child: Image.asset('assets/sprites/sailors/${card.id}.webp',
          width: double.infinity, height: double.infinity, alignment: Alignment.bottomCenter, filterQuality: FilterQuality.medium, errorBuilder: (_, _, _) => icon),
    );
  }
}

/// Le symbole dessiné d'une carte, et en bas à droite dans une pastille ce qui le précise : le monde de la carte,
/// la coop, une profondeur, un boss… de quoi reconnaître de loin ce qu'elle fait. Sans dessin, le pictogramme.
class CardArt extends StatelessWidget {
  const CardArt(this.card, {super.key, required this.size, this.shadows});
  final CardDef card;
  final double size;
  final List<Shadow>? shadows;

  @override
  Widget build(BuildContext context) {
    final [main, ...extra] = (_art[card.id] ?? powerArt[card.id] ?? '').split('+');
    if (main.isEmpty) return Center(child: Icon(cardIcon(card), color: Colors.white, size: size, shadows: shadows));
    final badge = card.coop != null
        ? 'monde_coop'
        : switch (card.world) { 1 => 'monde_prehistoire', 2 => 'monde_volcan', 3 => 'monde_astral', _ => extra.firstOrNull };
    final side = size * 1.2;
    return Center(
      child: SizedBox.square(
        dimension: side,
        child: Stack(clipBehavior: Clip.none, children: [
          Positioned.fill(child: GameIcon(main, size: side)),
          if (badge != null)
            Positioned(
              right: -side * 0.12,
              bottom: -side * 0.08,
              child: Container(
                width: side * 0.48,
                height: side * 0.48,
                padding: EdgeInsets.all(side * 0.04),
                decoration: BoxDecoration(color: Sea.cream, shape: BoxShape.circle, border: Border.all(color: const Color(0xFF0B2B36), width: max(1, side * 0.02))),
                child: badge.startsWith('/')
                    ? Image.asset('assets/sprites/fish$badge.webp', filterQuality: FilterQuality.medium)
                    : GameIcon(badge, size: side * 0.4),
              ),
            ),
        ]),
      ),
    );
  }
}
