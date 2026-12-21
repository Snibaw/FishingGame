import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
        tooltip: 'Réglages',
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
              Text(inDive ? 'Pause' : 'Réglages', style: Sea.titleStyle, textAlign: TextAlign.center),
              if (inDive) ...[
                const SizedBox(height: 10),
                Center(
                  child: RopeButton(
                      label: 'Reprendre',
                      width: 240,
                      height: 56,
                      color: Sea.teal,
                      shadow: Sea.tealShadow,
                      onTap: () => Navigator.pop(ctx, false)),
                ),
              ],
              _Group('Son', [
                _Volume(
                  label: 'Musique',
                  icon: Icons.music_note_rounded,
                  on: Feel.musicOn,
                  value: Feel.musicVolume,
                  onToggle: (v) => set(() => Feel.setMusic(v)),
                  onChanged: (v) => set(() => Feel.setMusicVolume(v)),
                ),
                _Volume(
                  label: 'Bruitages',
                  icon: Icons.volume_up_rounded,
                  on: Feel.soundOn,
                  value: Feel.soundVolume,
                  onToggle: (v) => set(() => Feel.setSound(v)),
                  onChanged: (v) => set(() => Feel.setSoundVolume(v)),
                  onEnd: () => Feel.play(Sfx.pieces),
                ),
                if (!kIsWeb) _Toggle('Vibrations', Icons.vibration_rounded, Feel.hapticsOn, (v) => set(() => Feel.setHaptics(v))),
              ]),
              _Group('Affichage', [
                _Toggle('60 images par seconde', Icons.speed_rounded, Feel.targetFps >= 60, (v) => set(() => Feel.setTargetFps(v ? 60 : 30)),
                    hint: 'Coupé : 30, la batterie dure plus longtemps'),
                _Toggle('Effets doux', Icons.blur_on_rounded, Feel.calmEffects, (v) => set(() => Feel.setCalmEffects(v)),
                    hint: 'Moins de flashs et de secousses'),
                _Toggle('Compteur d\'images', Icons.timer_rounded, Feel.showFps, (v) => set(() => Feel.setShowFps(v))),
                _Toggle('Masquer l\'interface', Icons.photo_camera_rounded, Feel.hideUi.value, (v) {
                  set(() => Feel.setHideUi(v));
                  if (v) Navigator.pop(ctx, false);
                }, hint: 'Pour une capture. Double-tape l\'écran pour tout revoir'),
              ]),
              _Group('Jeu', [
                if (player != null && player.unlocked(Feature.cartes))
                  _Toggle('Tirages de cartes plus tard', Icons.style_rounded, player.deferCardDraws, (v) => set(() => player.setDeferCardDraws(v)),
                      hint: 'Ils attendent sur le bouton carte de l\'accueil'),
                if (!inDive && !kIsWeb)
                  _Toggle('Prévenir quand une cale est pleine', Icons.notifications_rounded, Notifier.fleetOn, (v) => set(() => Notifier.setFleet(v))),
                Theme(
                  data: Theme.of(ctx).copyWith(dividerColor: Colors.transparent),
                  child: ExpansionTile(
                    tilePadding: const EdgeInsets.symmetric(horizontal: 12),
                    leading: const Icon(Icons.campaign_rounded, color: Sea.title),
                    title: const Text('Annonces en plongée', style: TextStyle(color: Sea.ink, fontWeight: FontWeight.w800, fontSize: 15)),
                    subtitle: Text('${Feel.announces.length} sur ${Feel.announceKinds.length} affichées',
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
                    child: const Text('Abandonner et tout perdre', style: TextStyle(color: Sea.coralShadow, fontWeight: FontWeight.w800, fontSize: 15)),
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
        const Padding(
          padding: EdgeInsets.fromLTRB(4, 14, 4, 6),
          child: Text('Sauvegarde', style: TextStyle(color: Sea.coralShadow, fontWeight: FontWeight.w900, fontSize: 16)),
        ),
        if (Online.enabled) OnlineBox(player: widget.player),
        if (PlayGames.instance.available) const _PlayGamesBox(),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: Sea.row(0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('Ta partie dans un code', style: TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 15)),
            const Text('Colle-le dans une note : il remet tout, même sur un autre appareil.', style: TextStyle(color: Sea.inkSoft, fontSize: 13)),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: Sea.teal),
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: widget.player.exportCode()));
                    if (mounted) setState(() => _copied = true);
                  },
                  child: FittedBox(child: Text(_copied ? 'Copié !' : 'Copier le code')),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  onPressed: _import,
                  child: const FittedBox(child: Text('Remettre un code', style: TextStyle(color: Sea.ink, fontWeight: FontWeight.w900))),
                ),
              ),
            ]),
            if (_refused != null) ...[
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: () async {
                  final ok = await _confirm('Reprendre la partie mise de côté ?', 'Elle remplace la partie de cet appareil.');
                  if (!ok) return;
                  await widget.player.importSave(_refused!);
                  (await SharedPreferences.getInstance()).remove(Player.refusedKey);
                  if (mounted) setState(() => _refused = null);
                },
                child: const FittedBox(
                    child: Text('Reprendre la partie mise de côté', style: TextStyle(color: Sea.ink, fontWeight: FontWeight.w900))),
              ),
            ],
          ]),
        ),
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
              RopeButton(label: 'Oui', width: 200, height: 52, fontSize: 18, onTap: () => Navigator.pop(d, true)),
              TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Annuler', style: TextStyle(color: Sea.inkSoft))),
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
              const Text('Remettre un code', style: TextStyle(color: Sea.ink, fontSize: 20, fontWeight: FontWeight.w900)),
              const SizedBox(height: 6),
              const Text('Il remplace la partie de cet appareil.', style: TextStyle(color: Sea.inkSoft, fontSize: 15)),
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
                child: const Text('Coller', style: TextStyle(color: Sea.title, fontWeight: FontWeight.w900)),
              ),
              RopeButton(
                label: 'Remettre',
                width: 200,
                height: 52,
                fontSize: 18,
                onTap: () async {
                  final ok = await widget.player.importCode(field.text);
                  if (!d.mounted) return;
                  if (ok) {
                    Navigator.pop(d);
                  } else {
                    set(() => error = 'Ce code n\'est pas une partie valide.');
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
      _msg = r.error ?? (r.upToDate ? 'Tu as la dernière version (build ${Updates.installed}).' : null);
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
            label: const Text('Vérifier les mises à jour', style: TextStyle(color: Sea.ink, fontWeight: FontWeight.w900)),
          ),
          if (_msg != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(_msg!, textAlign: TextAlign.center, style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700)),
            ),
        ]),
      );
}

/// Réglages : compte Google Play Jeux et sauvegarde dans le cloud.
class _PlayGamesBox extends StatelessWidget {
  const _PlayGamesBox();

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: PlayGames.instance,
        builder: (context, _) {
          final g = PlayGames.instance;
          final last = g.lastCloudSave;
          String ago() {
            if (last == null) return 'pas encore';
            final m = DateTime.now().difference(last).inMinutes;
            return m < 1 ? 'à l\'instant' : 'il y a $m min';
          }

          return Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Sea.rowA,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Sea.rowABorder, width: 2),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                const Icon(Icons.sports_esports_rounded, color: Sea.teal, size: 26),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(g.signedIn ? 'Google Play Jeux : ${g.playerName ?? 'connecté'}' : 'Google Play Jeux',
                      style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 15)),
                ),
              ]),
              const SizedBox(height: 6),
              if (!g.signedIn)
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: Sea.teal),
                  onPressed: g.signIn,
                  child: const Text('Se connecter', style: TextStyle(fontWeight: FontWeight.w900)),
                )
              else ...[
                Text('Sauvegarde Google : ${ago()}', style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                Row(children: [
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: Sea.teal, padding: const EdgeInsets.symmetric(horizontal: 6)),
                      onPressed: g.busy ? null : () => g.uploadNow(),
                      child: const FittedBox(child: Text('Sauvegarder', style: TextStyle(fontWeight: FontWeight.w900))),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: g.busy ? null : () => _restore(context),
                      child: const FittedBox(child: Text('Récupérer', style: TextStyle(color: Sea.ink, fontWeight: FontWeight.w900))),
                    ),
                  ),
                ]),
              ],
            ]),
          );
        },
      );

  Future<void> _restore(BuildContext context) async {
    final g = PlayGames.instance;
    final cloud = await g.readCloud();
    if (!context.mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => Dialog(
        backgroundColor: Colors.transparent,
        child: WoodPanel(
          padding: const EdgeInsets.fromLTRB(18, 20, 18, 16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(cloud == null ? 'Aucune sauvegarde Google' : 'Récupérer la sauvegarde Google ?',
                textAlign: TextAlign.center, style: const TextStyle(color: Sea.ink, fontSize: 20, fontWeight: FontWeight.w900)),
            const SizedBox(height: 8),
            if (cloud != null)
              Text('Niveau ${cloud.level}, ${shortNumber(cloud.totalGold)} or gagnés. Elle remplace la partie de cet appareil.',
                  textAlign: TextAlign.center, style: const TextStyle(color: Sea.inkSoft, fontSize: 15)),
            const SizedBox(height: 16),
            if (cloud != null)
              RopeButton(label: 'Récupérer', width: 220, height: 52, fontSize: 18, onTap: () => Navigator.pop(d, true)),
            TextButton(onPressed: () => Navigator.pop(d, false), child: Text(cloud == null ? 'OK' : 'Annuler', style: const TextStyle(color: Sea.inkSoft))),
          ]),
        ),
      ),
    );
    if (ok == true && cloud != null) {
      final p = g.player;
      if (p != null) await p.importSave(cloud.raw);
    }
  }
}

