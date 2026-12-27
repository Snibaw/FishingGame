import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../lang.dart';
import '../data/features.dart';
import '../game/feel.dart';
import '../game/notifier.dart';
import '../state/online.dart';
import '../state/player.dart';
import '../state/push.dart';
import '../state/updates.dart';
import 'account_sheet.dart';
import 'boss_book.dart';
import 'profile_sheet.dart';
import 'prologue.dart';
import 'sheets.dart' show showUpdateDialog;
import 'theme.dart';

/// Roue des réglages, la même sur l'accueil et en plongée.
class SettingsButton extends StatelessWidget {
  const SettingsButton({super.key, required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => IconButton(
        onPressed: onTap,
        icon: const GameIcon('engrenage', size: 34),
        tooltip: tr('Réglages', 'Settings'),
      );
}

/// Réglages : le son tout de suite, le reste dans des sous-menus. Renvoie true si le joueur abandonne la plongée.
Future<bool> showSettingsSheet(BuildContext context, {bool inDive = false, Player? player, String? quitLabel, Widget? header}) async {
  final quit = await showWoodSheet<bool>(
    context: context,
    wallet: false,
    isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => _page(inDive ? 'Pause' : tr('Réglages', 'Settings'), [
        // En plein combat de boss : ses étoiles, au-dessus de la pause.
        ?header,
        if (inDive) ...[
          const SizedBox(height: 10),
          Center(
            child: RopeButton(
                label: tr('Reprendre', 'Resume'),
                width: 240,
                height: 56,
                color: Sea.teal,
                shadow: Sea.tealShadow,
                onTap: () => Navigator.pop(ctx, false)),
          ),
        ],
        _Group(tr('Son', 'Sound'), [
          _Volume(
            label: tr('Musique', 'Music'),
            icon: 'music',
            on: Feel.musicOn,
            value: Feel.musicVolume,
            onToggle: (v) => set(() => Feel.setMusic(v)),
            onChanged: (v) => set(() => Feel.setMusicVolume(v)),
          ),
          _Volume(
            label: tr('Bruitages', 'Effects'),
            icon: 'son',
            on: Feel.soundOn,
            value: Feel.soundVolume,
            onToggle: (v) => set(() => Feel.setSound(v)),
            onChanged: (v) => set(() => Feel.setSoundVolume(v)),
            onEnd: () => Feel.play(Sfx.pieces),
          ),
          if (!kIsWeb) _Toggle(tr('Vibrations', 'Vibration'), 'vibration', Feel.hapticsOn, (v) => set(() => Feel.setHaptics(v))),
        ]),
        const SizedBox(height: 6),
        _Menu(tr('Affichage', 'Display'), 'affichage', () => _showDisplay(ctx)),
        _Menu(tr('Jeu', 'Game'), 'jeu', () => _showGame(ctx, inDive: inDive, player: player)),
        if (!inDive && !kIsWeb) _Menu('Notifications', 'cloche', () => _showNotifications(ctx)),
        if (!inDive) _Menu(tr('Langue', 'Language'), 'globe', () => _showLanguage(ctx)),
        if (!inDive && player != null) _Menu(tr('Compte', 'Account'), 'compte', () => _showAccount(ctx, player)),
        if (!inDive) _Menu(tr('Nous écrire et mises à jour', 'Contact and updates'), 'envoyer', () => _showHelp(ctx)),
        if (!inDive)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text('Build $buildNumber',
                textAlign: TextAlign.center, style: const TextStyle(color: Sea.inkSoft, fontSize: 13, fontWeight: FontWeight.w700)),
          ),
        if (inDive)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(quitLabel ?? tr('Abandonner et tout perdre', 'Give up and lose everything'), style: TextStyle(color: Sea.coralShadow, fontWeight: FontWeight.w800, fontSize: 15)),
            ),
          ),
      ]),
    ),
  );
  return quit == true;
}

/// Le contenu d'une fenêtre des réglages : son titre, puis ses lignes.
Widget _page(String title, List<Widget> children) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [SheetTitle(title), ...children],
        ),
      ),
    );

/// Un sous-menu : une fenêtre par-dessus les réglages, que sa croix referme.
Future<void> _sub(BuildContext context, String Function() title, List<Widget> Function(BuildContext, StateSetter) children) {
  Feel.play(Sfx.clic);
  return showWoodSheet<void>(
    context: context,
    wallet: false,
    isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) => _page(title(), children(ctx, set))),
  );
}

Future<void> _showDisplay(BuildContext context) => _sub(context, () => tr('Affichage', 'Display'), (ctx, set) => [
      _Group(null, [
        _Toggle(tr('Bilan de plongée réduit', 'Short dive report'), Icons.receipt_long_rounded, Feel.shortReport, (v) => set(() => Feel.setShortReport(v)),
            hint: tr('Tout sur un seul écran au retour, sans les animations une par une', 'Everything on one screen when you surface, without the step by step animations')),
        _Toggle(tr('Fluidité maximale', 'Maximum smoothness'), Icons.speed_rounded, Feel.targetFps >= 60, (v) => set(() => Feel.setTargetFps(v ? 60 : 30)),
            hint: tr('Coupé : 30 images par seconde, la batterie dure plus longtemps', 'Off: 30 frames per second, the battery lasts longer')),
        _Toggle(tr('Effets doux', 'Soft effects'), Icons.blur_on_rounded, Feel.calmEffects, (v) => set(() => Feel.setCalmEffects(v)),
            hint: tr('Moins de flashs et de secousses', 'Fewer flashes and shakes')),
        _Toggle(tr('Compteur d\'images', 'Frame counter'), Icons.timer_rounded, Feel.showFps, (v) => set(() => Feel.setShowFps(v))),
      ]),
    ]);

Future<void> _showGame(BuildContext context, {required bool inDive, Player? player}) => _sub(context, () => tr('Jeu', 'Game'), (ctx, set) => [
      _Group(null, [
        if (!inDive && player != null)
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 12),
            leading: const Icon(Icons.movie_rounded, color: Sea.title),
            title: Text(tr('Revoir le prologue', 'Replay the prologue'), style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w800, fontSize: 15)),
            trailing: const Icon(Icons.play_arrow_rounded, color: Sea.inkSoft),
            onTap: () {
              // Ferme ce sous-menu et les réglages.
              final nav = Navigator.of(ctx)
                ..pop()
                ..pop(false);
              nav.push(MaterialPageRoute<void>(builder: (c) => PrologueScreen(player: player, onDone: () => Navigator.of(c).pop())));
            },
          ),
        if (player != null && player.unlocked(Feature.cartes))
          _Toggle(tr('Tirages de cartes plus tard', 'Card draws later'), Icons.style_rounded, player.deferCardDraws, (v) => set(() => player.setDeferCardDraws(v)),
              hint: tr('Ils attendent sur le bouton carte de l\'accueil', 'They wait on the home screen card button')),
        Theme(
          data: Theme.of(ctx).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            tilePadding: const EdgeInsets.symmetric(horizontal: 12),
            leading: const Icon(Icons.campaign_rounded, color: Sea.title),
            title: Text(tr('Annonces en plongée', 'Dive announcements'), style: TextStyle(color: Sea.ink, fontWeight: FontWeight.w800, fontSize: 15)),
            subtitle: Text(tr('${Feel.announces.length} sur ${Feel.announceKinds.length} affichées', '${Feel.announces.length} of ${Feel.announceKinds.length} shown'),
                style: const TextStyle(color: Sea.inkSoft, fontSize: 13)),
            children: [
              for (final (key, label) in Feel.announceKinds)
                _Toggle(label, null, Feel.announce(key), (v) => set(() => Feel.setAnnounce(key, v))),
            ],
          ),
        ),
      ]),
      if (!inDive && player != null && Online.instance.tester)
        Padding(
          padding: const EdgeInsets.only(top: 14),
          child: RopeButton(label: tr('Essayer un boss', 'Try a boss'), icon: 'rank_boss', height: 52, fontSize: 17, onTap: () => showBossBook(ctx, player, test: true)),
        ),
    ]);

Future<void> _showNotifications(BuildContext context) => _sub(context, () => 'Notifications', (ctx, set) => [
      const _NotificationsOff(),
      _Group(null, [
        _Toggle(tr('Port plein', 'Port full'), Icons.anchor_rounded, Notifier.fleetOn, (v) => set(() => Notifier.setFleet(v))),
        _Toggle(tr('Messages d\'équipage', 'Crew messages'), Icons.forum_rounded, Push.team, (v) => set(() => Push.setTeam(v))),
        _Toggle(tr('Messages privés', 'Private messages'), Icons.mail_rounded, Push.dm, (v) => set(() => Push.setDm(v))),
        _Toggle(tr('Invitations en coop', 'Co-op invites'), Icons.group_add_rounded, Push.invite, (v) => set(() => Push.setInvite(v))),
      ]),
    ]);

/// Coupées dans le téléphone, les interrupteurs ci-dessous ne servent à rien : on le dit, avec le chemin pour les rallumer.
class _NotificationsOff extends StatefulWidget {
  const _NotificationsOff();

  @override
  State<_NotificationsOff> createState() => _NotificationsOffState();
}

class _NotificationsOffState extends State<_NotificationsOff> {
  bool _off = false;
  // Au retour des réglages du téléphone, on regarde à nouveau.
  late final AppLifecycleListener _back = AppLifecycleListener(onResume: _check);

  @override
  void initState() {
    super.initState();
    _back;
    _check();
  }

  Future<void> _check() async {
    final off = !await Push.allowed();
    if (mounted && off != _off) setState(() => _off = off);
  }

  @override
  void dispose() {
    _back.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => !_off
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(tr('Ton téléphone bloque les notifications du jeu.', 'Your phone is blocking the game\'s notifications.'),
                textAlign: TextAlign.center, style: const TextStyle(color: Sea.coralShadow, fontWeight: FontWeight.w900, fontSize: 15)),
            const SizedBox(height: 8),
            RopeButton(label: tr('Les autoriser', 'Allow them'), height: 48, fontSize: 16, color: Sea.teal, shadow: Sea.tealShadow, onTap: Push.openSystemSettings),
          ]),
        );
}

Future<void> _showLanguage(BuildContext context) =>
    _sub(context, () => tr('Langue', 'Language'), (_, _) => const [_Group(null, [_LanguagePicker()])]);

Future<void> _showAccount(BuildContext context, Player player) => _sub(context, () => tr('Compte', 'Account'), (ctx, _) => [
      Padding(
        padding: const EdgeInsets.only(top: 14),
        child: RopeButton(label: tr('Mon profil', 'My profile'), height: 52, fontSize: 17, color: Sea.teal, shadow: Sea.tealShadow, onTap: () => showMyProfile(ctx, player)),
      ),
      SaveGroup(player: player),
    ]);

Future<void> _showHelp(BuildContext context) => _sub(context, () => tr('Nous écrire', 'Contact us'), (_, _) => [
      const _ContactBox(),
      if (Updates.canCheck) const _UpdateBox(),
      TextButton(
        onPressed: openPrivacy,
        child: Text(tr('Règles de confidentialité', 'Privacy policy'), style: const TextStyle(color: Sea.inkSoft, fontSize: 13, fontWeight: FontWeight.w700)),
      ),
    ]);

/// Une ligne qui ouvre un sous-menu.
class _Menu extends StatelessWidget {
  const _Menu(this.label, this.icon, this.onTap);
  final String label;
  final String icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Semantics(
          button: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 13, 8, 13),
              decoration: Sea.row(0),
              child: Row(children: [
                GameIcon(icon, size: 34),
                const SizedBox(width: 10),
                Expanded(child: Text(label, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 16))),
                const Icon(Icons.chevron_right_rounded, color: Sea.title, size: 24),
              ]),
            ),
          ),
        ),
      );
}

/// Langue du jeu : celle de l'appareil, ou un choix du joueur. Tout change tout de suite.
class _LanguagePicker extends StatelessWidget {
  const _LanguagePicker();

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(8),
        child: Row(children: [
          for (final (code, label) in [(null, tr('Automatique', 'Automatic')), ('fr', 'Français'), ('en', 'English')])
            Expanded(
              child: Semantics(
                button: true,
                selected: Lang.choice == code,
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => Lang.choose(code),
                  child: Container(
                    height: 48,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Lang.choice == code ? Sea.teal : Sea.barBack,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: FittedBox(
                      child: Text(label,
                          style: TextStyle(color: Lang.choice == code ? Colors.white : Sea.ink, fontWeight: FontWeight.w900, fontSize: 15)),
                    ),
                  ),
                ),
              ),
            ),
        ]),
      );
}

class _Group extends StatelessWidget {
  const _Group(this.title, this.children);
  final String? title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (title case final title?)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
            child: Text(title, style: const TextStyle(color: Sea.coralShadow, fontWeight: FontWeight.w900, fontSize: 16)),
          )
        else
          const SizedBox(height: 14),
        Container(
          clipBehavior: Clip.antiAlias,
          decoration: Sea.row(0),
          child: Material(type: MaterialType.transparency, child: Column(children: children)),
        ),
      ]);
}

class _Toggle extends StatelessWidget {
  const _Toggle(this.label, this.icon, this.value, this.onChanged, {this.hint});
  final String label;
  final String? hint;

  /// Un dessin (son nom) ou un pictogramme ([IconData]).
  final Object? icon;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: () => onChanged(!value),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 8, 4),
          child: Row(children: [
            if (icon case final String art)
              ...[GameIcon(art, size: 32), const SizedBox(width: 4)]
            else if (icon case final IconData pic)
              ...[Icon(pic, color: Sea.title, size: 24), const SizedBox(width: 12)]
            else
              const SizedBox(width: 36),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w800, fontSize: 15)),
                if (hint != null) Text(hint!, style: const TextStyle(color: Sea.inkSoft, fontSize: 13)),
              ]),
            ),
            Switch(value: value, onChanged: onChanged),
          ]),
        ),
      );
}

/// Un interrupteur et sa réglette de volume sur la même ligne.
class _Volume extends StatelessWidget {
  const _Volume({required this.label, required this.icon, required this.on, required this.value, required this.onToggle, required this.onChanged, this.onEnd});
  final String label;
  final String icon;
  final bool on;
  final double value;
  final ValueChanged<bool> onToggle;
  final ValueChanged<double> onChanged;
  final VoidCallback? onEnd;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 8, 4),
        child: Row(children: [
          Opacity(opacity: on ? 1 : 0.35, child: GameIcon(icon, size: 34)),
          const SizedBox(width: 6),
          SizedBox(width: 78, child: Text(label, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w800, fontSize: 15))),
          Expanded(
            child: Slider(
              value: value,
              activeColor: Sea.teal,
              inactiveColor: Sea.barBack,
              onChanged: on ? onChanged : null,
              onChangeEnd: (_) => onEnd?.call(),
            ),
          ),
          Switch(value: on, onChanged: onToggle),
        ]),
      );
}

/// Adresse où les joueurs écrivent.
const contactEmail = 'snibawdev@gmail.com';

/// Réglages : un problème, un avis ou une idée. Le message part au serveur ; l'adresse mail reste là pour qui veut une réponse.
class _ContactBox extends StatefulWidget {
  const _ContactBox();

  @override
  State<_ContactBox> createState() => _ContactBoxState();
}

class _ContactBoxState extends State<_ContactBox> {
  bool _copied = false;
  bool _sent = false;

  Future<void> _write() async {
    final sent = await askMessage(context, (message) => Online.instance.call('POST', 'request', {'message': message, 'version': buildNumber, 'device': Online.deviceName}));
    if (sent && mounted) setState(() => _sent = true);
  }

  Future<void> _mail() async {
    // La version du jeu dans l'objet aide à comprendre un problème.
    final subject = Uri.encodeComponent('Fishing Evolved (build $buildNumber)');
    var opened = false;
    try {
      opened = await launchUrl(Uri.parse('mailto:$contactEmail?subject=$subject'));
    } catch (_) {}
    if (!opened) await _copy();
  }

  Future<void> _copy() async {
    await Clipboard.setData(const ClipboardData(text: contactEmail));
    if (mounted) setState(() => _copied = true);
  }

  @override
  Widget build(BuildContext context) => _Group(tr('Un problème, un avis, une idée ?', 'A problem, some feedback, an idea?'), [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 2),
          child: RopeButton(label: _sent ? tr('Message envoyé, merci !', 'Message sent, thank you!') : tr('Nous écrire', 'Write to us'), height: 52, fontSize: 17, color: Sea.teal, shadow: Sea.tealShadow, onTap: _write),
        ),
        TextButton.icon(
          onPressed: _mail,
          onLongPress: _copy,
          icon: Icon(_copied ? Icons.check_rounded : Icons.mail_outline_rounded, color: Sea.inkSoft, size: 16),
          label: Text(_copied ? tr('Adresse copiée', 'Address copied') : contactEmail, style: const TextStyle(color: Sea.inkSoft, fontSize: 13, fontWeight: FontWeight.w700)),
        ),
      ]);
}

/// Réglages : vérifier soi-même s'il existe une nouvelle version.
class _UpdateBox extends StatefulWidget {
  const _UpdateBox();

  @override
  State<_UpdateBox> createState() => _UpdateBoxState();
}

class _UpdateBoxState extends State<_UpdateBox> {
  bool _busy = false;
  String? _msg;

  Future<void> _check() async {
    setState(() {
      _busy = true;
      _msg = null;
    });
    final r = await Updates.check();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _msg = r.error ?? (r.upToDate ? tr('Tu as la dernière version (build ${Updates.installed}).', 'You have the latest version (build ${Updates.installed}).') : null);
    });
    final v = r.version;
    if (v != null) await showUpdateDialog(context, v);
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          OutlinedButton.icon(
            onPressed: _busy ? null : _check,
            icon: _busy
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.5))
                : const Icon(Icons.system_update_rounded, color: Sea.teal),
            label: Text(tr('Vérifier les mises à jour', 'Check for updates'), style: TextStyle(color: Sea.ink, fontWeight: FontWeight.w900)),
          ),
          if (_msg != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(_msg!, textAlign: TextAlign.center, style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700)),
            ),
        ]),
      );
}
