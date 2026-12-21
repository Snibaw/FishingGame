import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../lang.dart';
import '../data/features.dart';
import '../game/feel.dart';
import '../game/notifier.dart';
import '../state/online.dart';
import '../state/play_games.dart';
import '../state/player.dart';
import '../state/updates.dart';
import 'account_sheet.dart';
import 'sheets.dart' show showUpdateDialog;
import 'theme.dart';

/// Roue des réglages, la même sur l'accueil et en plongée.
class SettingsButton extends StatelessWidget {
  const SettingsButton({super.key, required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => IconButton(
        onPressed: onTap,
        icon: const Icon(Icons.settings_rounded,
            color: Colors.white, size: 30, shadows: [Shadow(color: Color(0x88003250), blurRadius: 6, offset: Offset(0, 2))]),
        tooltip: tr('Réglages', 'Settings'),
      );
}

/// Réglages, rangés par sujet. Renvoie true si le joueur abandonne la plongée.
Future<bool> showSettingsSheet(BuildContext context, {bool inDive = false, Player? player}) async {
  final quit = await showWoodSheet<bool>(
    context: context,
    wallet: !inDive,
    isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(inDive ? 'Pause' : tr('Réglages', 'Settings'), style: Sea.titleStyle, textAlign: TextAlign.center),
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
                  icon: Icons.music_note_rounded,
                  on: Feel.musicOn,
                  value: Feel.musicVolume,
                  onToggle: (v) => set(() => Feel.setMusic(v)),
                  onChanged: (v) => set(() => Feel.setMusicVolume(v)),
                ),
                _Volume(
                  label: tr('Bruitages', 'Effects'),
                  icon: Icons.volume_up_rounded,
                  on: Feel.soundOn,
                  value: Feel.soundVolume,
                  onToggle: (v) => set(() => Feel.setSound(v)),
                  onChanged: (v) => set(() => Feel.setSoundVolume(v)),
                  onEnd: () => Feel.play(Sfx.pieces),
                ),
                if (!kIsWeb) _Toggle(tr('Vibrations', 'Vibration'), Icons.vibration_rounded, Feel.hapticsOn, (v) => set(() => Feel.setHaptics(v))),
              ]),
              _Group(tr('Affichage', 'Display'), [
                _Toggle(tr('60 images par seconde', '60 frames per second'), Icons.speed_rounded, Feel.targetFps >= 60, (v) => set(() => Feel.setTargetFps(v ? 60 : 30)),
                    hint: tr('Coupé : 30, la batterie dure plus longtemps', 'Off: 30, the battery lasts longer')),
                _Toggle(tr('Effets doux', 'Soft effects'), Icons.blur_on_rounded, Feel.calmEffects, (v) => set(() => Feel.setCalmEffects(v)),
                    hint: tr('Moins de flashs et de secousses', 'Fewer flashes and shakes')),
                _Toggle(tr('Compteur d\'images', 'Frame counter'), Icons.timer_rounded, Feel.showFps, (v) => set(() => Feel.setShowFps(v))),
                _Toggle(tr('Masquer l\'interface', 'Hide the interface'), Icons.photo_camera_rounded, Feel.hideUi.value, (v) {
                  set(() => Feel.setHideUi(v));
                  if (v) Navigator.pop(ctx, false);
                }, hint: tr('Pour une capture. Double-tape l\'écran pour tout revoir', 'For a screenshot. Double-tap the screen to bring it back')),
              ]),
              if (!inDive) _Group(tr('Langue', 'Language'), const [_LanguagePicker()]),
              _Group(tr('Jeu', 'Game'), [
                if (player != null && player.unlocked(Feature.cartes))
                  _Toggle(tr('Tirages de cartes plus tard', 'Card draws later'), Icons.style_rounded, player.deferCardDraws, (v) => set(() => player.setDeferCardDraws(v)),
                      hint: tr('Ils attendent sur le bouton carte de l\'accueil', 'They wait on the home screen card button')),
                if (!inDive && !kIsWeb)
                  _Toggle(tr('Prévenir quand une cale est pleine', 'Tell me when a hold is full'), Icons.notifications_rounded, Notifier.fleetOn, (v) => set(() => Notifier.setFleet(v))),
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
              if (!inDive && player != null) _SaveGroup(player: player),
              if (!inDive && Updates.enabled) const _UpdateBox(),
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
                    child: Text(tr('Abandonner et tout perdre', 'Give up and lose everything'), style: TextStyle(color: Sea.coralShadow, fontWeight: FontWeight.w800, fontSize: 15)),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
  return quit == true;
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
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
          child: Text(title, style: const TextStyle(color: Sea.coralShadow, fontWeight: FontWeight.w900, fontSize: 16)),
        ),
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
  final IconData? icon;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: () => onChanged(!value),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 8, 4),
          child: Row(children: [
            if (icon != null) ...[Icon(icon, color: Sea.title, size: 24), const SizedBox(width: 12)] else const SizedBox(width: 36),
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
  final IconData icon;
  final bool on;
  final double value;
  final ValueChanged<bool> onToggle;
  final ValueChanged<double> onChanged;
  final VoidCallback? onEnd;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 8, 4),
        child: Row(children: [
          Icon(icon, color: on ? Sea.title : Sea.inkFaint, size: 24),
          const SizedBox(width: 12),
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

/// Tout ce qui protège la partie : le compte Google et le code de sauvegarde à garder où on veut.
class _SaveGroup extends StatefulWidget {
  const _SaveGroup({required this.player});
  final Player player;

  @override
  State<_SaveGroup> createState() => _SaveGroupState();
}

class _SaveGroupState extends State<_SaveGroup> {
  String? _refused;
  bool _copied = false;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      final r = p.getString(Player.refusedKey);
      if (r != null && mounted) setState(() => _refused = r);
    });
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: EdgeInsets.fromLTRB(4, 14, 4, 6),
          child: Text(tr('Sauvegarde', 'Save'), style: TextStyle(color: Sea.coralShadow, fontWeight: FontWeight.w900, fontSize: 16)),
        ),
        if (Online.enabled) OnlineBox(player: widget.player),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: Sea.row(0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(tr('Ta partie dans un code', 'Your game in a code'), style: TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 15)),
            Text(tr('Colle-le dans une note : il remet tout, même sur un autre appareil.', 'Paste it in a note: it restores everything, even on another device.'), style: TextStyle(color: Sea.inkSoft, fontSize: 13)),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: Sea.teal),
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: widget.player.exportCode()));
                    if (mounted) setState(() => _copied = true);
                  },
                  child: FittedBox(child: Text(_copied ? tr('Copié !', 'Copied!') : tr('Copier le code', 'Copy the code'))),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  onPressed: _import,
                  child: FittedBox(child: Text(tr('Remettre un code', 'Restore a code'), style: TextStyle(color: Sea.ink, fontWeight: FontWeight.w900))),
                ),
              ),
            ]),
            if (_refused != null) ...[
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: () async {
                  final ok = await _confirm(tr('Reprendre la partie mise de côté ?', 'Resume the game set aside?'), tr('Elle remplace la partie de cet appareil.', 'It replaces the game on this device.'));
                  if (!ok) return;
                  await widget.player.importSave(_refused!);
                  (await SharedPreferences.getInstance()).remove(Player.refusedKey);
                  if (mounted) setState(() => _refused = null);
                },
                child: FittedBox(
                    child: Text(tr('Reprendre la partie mise de côté', 'Resume the game set aside'), style: TextStyle(color: Sea.ink, fontWeight: FontWeight.w900))),
              ),
            ],
          ]),
        ),
        if (PlayGames.instance.available) _OldSaveLink(player: widget.player),
      ]);

  Future<bool> _confirm(String title, String text) async =>
      await showDialog<bool>(
        context: context,
        builder: (d) => Dialog(
          backgroundColor: Colors.transparent,
          child: WoodPanel(
            padding: const EdgeInsets.fromLTRB(18, 20, 18, 16),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(title, textAlign: TextAlign.center, style: const TextStyle(color: Sea.ink, fontSize: 20, fontWeight: FontWeight.w900)),
              const SizedBox(height: 8),
              Text(text, textAlign: TextAlign.center, style: const TextStyle(color: Sea.inkSoft, fontSize: 15)),
              const SizedBox(height: 16),
              RopeButton(label: tr('Oui', 'Yes'), width: 200, height: 52, fontSize: 18, onTap: () => Navigator.pop(d, true)),
              TextButton(onPressed: () => Navigator.pop(d, false), child: Text(tr('Annuler', 'Cancel'), style: TextStyle(color: Sea.inkSoft))),
            ]),
          ),
        ),
      ) ==
      true;

  Future<void> _import() async {
    final field = TextEditingController();
    String? error;
    await showDialog<void>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, set) => Dialog(
          backgroundColor: Colors.transparent,
          child: WoodPanel(
            padding: const EdgeInsets.fromLTRB(18, 20, 18, 16),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(tr('Remettre un code', 'Restore a code'), style: TextStyle(color: Sea.ink, fontSize: 20, fontWeight: FontWeight.w900)),
              const SizedBox(height: 6),
              Text(tr('Il remplace la partie de cet appareil.', 'It replaces the game on this device.'), style: TextStyle(color: Sea.inkSoft, fontSize: 15)),
              const SizedBox(height: 10),
              Material(
                type: MaterialType.transparency,
                child: TextField(
                  controller: field,
                  minLines: 2,
                  maxLines: 4,
                  style: const TextStyle(color: Sea.ink, fontSize: 13),
                  decoration: InputDecoration(
                    hintText: 'FE1:…',
                    errorText: error,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                ),
              ),
              TextButton(
                onPressed: () async {
                  final t = await Clipboard.getData('text/plain');
                  if (t?.text != null) field.text = t!.text!;
                },
                child: Text(tr('Coller', 'Paste'), style: TextStyle(color: Sea.title, fontWeight: FontWeight.w900)),
              ),
              RopeButton(
                label: tr('Remettre', 'Restore'),
                width: 200,
                height: 52,
                fontSize: 18,
                onTap: () async {
                  final ok = await widget.player.importCode(field.text);
                  if (!d.mounted) return;
                  if (ok) {
                    Navigator.pop(d);
                  } else {
                    set(() => error = tr('Ce code n\'est pas une partie valide.', 'This code isn\'t a valid game.'));
                  }
                },
              ),
            ]),
          ),
        ),
      ),
    );
    field.dispose();
  }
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

/// Réglages : reprendre l'ancienne sauvegarde Google Play Jeux.
class _OldSaveLink extends StatelessWidget {
  const _OldSaveLink({required this.player});
  final Player player;

  @override
  Widget build(BuildContext context) => TextButton(
        onPressed: () => _restore(context),
        child: Text(tr('Récupérer mon ancienne sauvegarde Play Jeux', 'Recover my old Play Games save'),
            textAlign: TextAlign.center, style: TextStyle(color: Sea.inkSoft, fontSize: 13, fontWeight: FontWeight.w800)),
      );

  Future<void> _restore(BuildContext context) async {
    final cloud = await PlayGames.instance.readCloud();
    if (!context.mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => Dialog(
        backgroundColor: Colors.transparent,
        child: WoodPanel(
          padding: const EdgeInsets.fromLTRB(18, 20, 18, 16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(cloud == null ? tr('Aucune sauvegarde Play Jeux trouvée', 'No Play Games save found') : tr('Récupérer cette partie ?', 'Recover this game?'),
                textAlign: TextAlign.center, style: const TextStyle(color: Sea.ink, fontSize: 20, fontWeight: FontWeight.w900)),
            const SizedBox(height: 8),
            if (cloud != null)
              Text(tr('Niveau ${cloud.level}, ${shortNumber(cloud.totalGold)} or gagnés. Elle remplace la partie de cet appareil.', 'Level ${cloud.level}, ${shortNumber(cloud.totalGold)} gold earned. It replaces the game on this device.'),
                  textAlign: TextAlign.center, style: const TextStyle(color: Sea.inkSoft, fontSize: 15)),
            const SizedBox(height: 16),
            if (cloud != null)
              RopeButton(label: tr('Récupérer', 'Recover'), width: 220, height: 52, fontSize: 18, onTap: () => Navigator.pop(d, true)),
            TextButton(onPressed: () => Navigator.pop(d, false), child: Text(cloud == null ? 'OK' : tr('Annuler', 'Cancel'), style: const TextStyle(color: Sea.inkSoft))),
          ]),
        ),
      ),
    );
    if (ok == true && cloud != null) await player.importSave(cloud.raw);
  }
}

