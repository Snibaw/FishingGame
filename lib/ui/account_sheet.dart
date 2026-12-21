import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../state/online.dart';
import '../state/player.dart';
import 'theme.dart';

const _title = TextStyle(color: Sea.ink, fontSize: 20, fontWeight: FontWeight.w900);
const _text = TextStyle(color: Sea.inkSoft, fontSize: 15, fontWeight: FontWeight.w700);
const _strong = TextStyle(color: Sea.ink, fontWeight: FontWeight.w900);

Future<T?> _panel<T>(BuildContext context, List<Widget> Function(BuildContext d) children, {bool dismissible = true}) => showDialog<T>(
      context: context,
      barrierDismissible: dismissible,
      builder: (d) => Dialog(
        backgroundColor: Colors.transparent,
        child: WoodPanel(
          padding: const EdgeInsets.fromLTRB(18, 20, 18, 14),
          child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: children(d))),
        ),
      ),
    );

Future<bool> _sure(BuildContext context, String title, String text, String yes) async =>
    await _panel<bool>(context, (d) => [
          Text(title, textAlign: TextAlign.center, style: _title),
          const SizedBox(height: 8),
          Text(text, textAlign: TextAlign.center, style: _text),
          const SizedBox(height: 16),
          RopeButton(label: yes, width: 230, height: 52, fontSize: 18, onTap: () => Navigator.pop(d, true)),
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Annuler', style: _text)),
        ]) ==
    true;

/// Une question avec un champ. [send] renvoie l'erreur à afficher, ou null quand c'est bon.
class _Ask extends StatefulWidget {
  const _Ask({required this.title, required this.text, required this.hint, required this.button, required this.send, this.paste = false, this.maxLength});
  final String title, text, hint, button;
  final Future<String?> Function(String value) send;
  final bool paste;
  final int? maxLength;

  @override
  State<_Ask> createState() => _AskState();
}

class _AskState extends State<_Ask> {
  final _field = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await widget.send(_field.text);
    if (!mounted) return;
    if (error == null) return Navigator.pop(context, true);
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, children: [
        Text(widget.title, textAlign: TextAlign.center, style: _title),
        const SizedBox(height: 6),
        Text(widget.text, textAlign: TextAlign.center, style: _text),
        const SizedBox(height: 12),
        Material(
          type: MaterialType.transparency,
          child: TextField(
            controller: _field,
            maxLength: widget.maxLength,
            autocorrect: false,
            enableSuggestions: false,
            onSubmitted: (_) => _go(),
            style: const TextStyle(color: Sea.ink, fontSize: 17, fontWeight: FontWeight.w800),
            decoration: InputDecoration(
              hintText: widget.hint,
              errorText: _error,
              errorMaxLines: 3,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
            ),
          ),
        ),
        if (widget.paste)
          TextButton(
            onPressed: () async {
              final t = await Clipboard.getData('text/plain');
              if (t?.text != null) _field.text = t!.text!;
            },
            child: const Text('Coller', style: TextStyle(color: Sea.title, fontWeight: FontWeight.w900)),
          ),
        const SizedBox(height: 8),
        RopeButton(label: _busy ? 'Un instant…' : widget.button, width: 220, height: 52, fontSize: 18, onTap: _busy ? null : _go),
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler', style: _text)),
      ]);
}

Future<bool> _ask(BuildContext context, _Ask ask) async => await _panel<bool>(context, (_) => [ask]) == true;

/// Lance une action en ligne et rend son erreur en clair.
Future<String?> _try(Future<void> Function() action) async {
  try {
    await action();
    return null;
  } on OnlineError catch (e) {
    return e.message;
  }
}

/// Nouveau compte, puis le code secret à garder. Renvoie true si le compte est créé.
Future<bool> showCreateAccount(BuildContext context) async {
  final ok = await _ask(
    context,
    _Ask(
      title: 'Choisis ton pseudo',
      text: 'Il s\'affichera dans les classements.',
      hint: 'Ton pseudo',
      button: 'Créer mon compte',
      maxLength: 16,
      send: (v) => _try(() => Online.instance.register(v)),
    ),
  );
  if (!context.mounted) return ok;
  if (ok) await showAccountCode(context);
  return ok;
}

/// Reprendre une partie : le code du compte, ou un code de sauvegarde « FE1: ».
Future<bool> showLogin(BuildContext context, Player player) => _ask(
      context,
      _Ask(
        title: 'Reprendre ma partie',
        text: 'Le code secret est dans les réglages du jeu, sur l\'appareil où tu joues déjà.',
        hint: 'ABCD-EFGH-JKMN-PQRS',
        button: 'Reprendre',
        paste: true,
        send: (v) async {
          if (v.trimLeft().startsWith('FE1:')) {
            return await player.importCode(v) ? null : 'Ce code n\'est pas une partie valide.';
          }
          return _try(() => Online.instance.login(v));
        },
      ),
    );

/// Le code secret du compte.
Future<void> showAccountCode(BuildContext context) => _panel<void>(context, (d) => [
      const Text('Ton code secret', style: _title),
      const SizedBox(height: 8),
      const Text('Entre-le sur un autre appareil pour y retrouver ta partie. Garde-le pour toi : il donne accès à ton compte.',
          textAlign: TextAlign.center, style: _text),
      const SizedBox(height: 14),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: Sea.row(0),
        child: FittedBox(
          child: Text(Online.instance.code ?? '', style: const TextStyle(color: Sea.ink, fontSize: 22, fontWeight: FontWeight.w900, letterSpacing: 1.5)),
        ),
      ),
      const SizedBox(height: 14),
      _CopyButton(text: Online.instance.code ?? ''),
      TextButton(onPressed: () => Navigator.pop(d), child: const Text('Fermer', style: _text)),
    ]);

class _CopyButton extends StatefulWidget {
  const _CopyButton({required this.text});
  final String text;

  @override
  State<_CopyButton> createState() => _CopyButtonState();
}

class _CopyButtonState extends State<_CopyButton> {
  bool _done = false;

  @override
  Widget build(BuildContext context) => RopeButton(
        label: _done ? 'Copié !' : 'Copier le code',
        width: 220,
        height: 52,
        fontSize: 18,
        onTap: () async {
          await Clipboard.setData(ClipboardData(text: widget.text));
          if (mounted) setState(() => _done = true);
        },
      );
}

const _inviteKey = 'online_invitation';

/// Une seule fois : sur le navigateur, retrouver sa partie avant de commencer ; ailleurs, créer son compte.
Future<void> showOnlineInvite(BuildContext context, Player player) async {
  if (!Online.enabled || Online.instance.signedIn) return;
  final fresh = player.dives == 0;
  // Un nouveau joueur sur téléphone découvre d'abord le jeu.
  if (fresh ? !kIsWeb : player.level < 4) return;
  final key = fresh ? '${_inviteKey}_debut' : _inviteKey;
  final prefs = await SharedPreferences.getInstance();
  if (prefs.getBool(key) == true || !context.mounted) return;
  await prefs.setBool(key, true);
  if (!context.mounted) return;
  final choice = await _panel<String>(
    context,
    dismissible: !fresh,
    (d) => [
      Text(fresh ? 'Bienvenue à bord !' : 'Ta partie partout', textAlign: TextAlign.center, style: _title),
      const SizedBox(height: 8),
      Text(
          fresh
              ? 'Tu joues déjà sur un autre appareil ? Retrouve ta partie ici.'
              : 'Crée ton compte pour jouer la même partie sur téléphone et sur navigateur, et entrer dans le classement. Il faut juste un pseudo.',
          textAlign: TextAlign.center,
          style: _text),
      const SizedBox(height: 16),
      RopeButton(
          label: fresh ? 'Nouvelle partie' : 'Créer mon compte',
          width: 240,
          height: 54,
          fontSize: 18,
          onTap: () => Navigator.pop(d, fresh ? '' : 'creer')),
      const SizedBox(height: 10),
      RopeButton(
          label: 'J\'ai déjà un code',
          width: 240,
          height: 54,
          fontSize: 18,
          color: Sea.teal,
          shadow: Sea.tealShadow,
          onTap: () => Navigator.pop(d, 'code')),
      if (!fresh) TextButton(onPressed: () => Navigator.pop(d), child: const Text('Plus tard', style: _text)),
    ],
  );
  if (!context.mounted) return;
  if (choice == 'creer') {
    await showCreateAccount(context);
  } else if (choice == 'code') {
    await showLogin(context, player);
  }
}

/// La partie a avancé ici et ailleurs : le joueur choisit, l'autre est gardée de côté.
Future<void> showSaveConflict(BuildContext context, Player player) async {
  final online = Online.instance.conflict;
  if (online == null) return;
  String line(int level, int gold, int asc) =>
      'Niveau $level, ${shortNumber(gold)} or gagnés${asc > 0 ? ', $asc ascension${asc > 1 ? 's' : ''}' : ''}';
  Widget card(String title, String text, String button, Color color, Color shadow, VoidCallback onTap) => Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: Sea.row(0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(title, textAlign: TextAlign.center, style: _strong.copyWith(fontSize: 16)),
          Text(text, textAlign: TextAlign.center, style: _text),
          const SizedBox(height: 8),
          RopeButton(label: button, height: 48, fontSize: 17, color: color, shadow: shadow, onTap: onTap),
        ]),
      );
  final take = await _panel<bool>(
    context,
    dismissible: false,
    (d) => [
      const Text('Quelle partie garder ?', textAlign: TextAlign.center, style: _title),
      const SizedBox(height: 6),
      const Text('Tu as joué sur deux appareils. L\'autre partie reste récupérable dans les réglages.', textAlign: TextAlign.center, style: _text),
      const SizedBox(height: 12),
      card('Partie en ligne (${online.device}, ${_ago(online.at)})', line(online.level, online.gold, online.ascensions), 'Garder celle-ci', Sea.coral,
          Sea.coralShadow, () => Navigator.pop(d, true)),
      card('Partie de cet appareil', line(player.level, player.totalGoldEarned, player.ascensions), 'Garder celle-ci', Sea.teal, Sea.tealShadow,
          () => Navigator.pop(d, false)),
    ],
  );
  if (take != null) await Online.instance.resolve(takeOnline: take);
}

String _ago(DateTime at) {
  final d = DateTime.now().difference(at);
  if (d.inMinutes < 1) return 'à l\'instant';
  if (d.inHours < 1) return 'il y a ${d.inMinutes} min';
  if (d.inDays < 1) return 'il y a ${d.inHours} h';
  return 'il y a ${d.inDays} jour${d.inDays > 1 ? 's' : ''}';
}

/// Réglages : le compte Fishing Evolved.
class OnlineBox extends StatelessWidget {
  const OnlineBox({super.key, required this.player});
  final Player player;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Online.instance,
        builder: (context, _) {
          final o = Online.instance;
          final state = o.tooOld
              ? 'Mets le jeu à jour pour continuer la sauvegarde en ligne.'
              : o.lastError ?? (o.lastSync == null ? 'Pas encore sauvegardée en ligne' : 'Sauvegardée en ligne ${_ago(o.lastSync!)}');
          return Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(12),
            decoration: Sea.row(0),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                const Icon(Icons.cloud_done_rounded, color: Sea.teal, size: 26),
                const SizedBox(width: 8),
                Expanded(child: Text(o.signedIn ? 'Compte : ${o.playerName}' : 'Compte Fishing Evolved', style: _strong.copyWith(fontSize: 15))),
              ]),
              const SizedBox(height: 4),
              Text(o.signedIn ? state : o.lastError ?? 'La même partie sur téléphone et sur navigateur, et ta place au classement.',
                  style: const TextStyle(color: Sea.inkSoft, fontSize: 13)),
              const SizedBox(height: 8),
              if (!o.signedIn)
                Row(children: [
                  Expanded(child: _fill('Créer un compte', () => showCreateAccount(context))),
                  const SizedBox(width: 8),
                  Expanded(child: _line('J\'ai un code', () => showLogin(context, player))),
                ])
              else ...[
                Row(children: [
                  Expanded(child: _fill('Voir mon code', () => showAccountCode(context))),
                  const SizedBox(width: 8),
                  Expanded(child: _line('Sauvegarder', o.sync)),
                ]),
                Wrap(alignment: WrapAlignment.center, children: [
                  _link('Changer de pseudo', () => _rename(context)),
                  _link('Se déconnecter', () => _logout(context)),
                  _link('Supprimer le compte', () => _delete(context)),
                ]),
              ],
            ]),
          );
        },
      );

  Widget _fill(String label, VoidCallback onTap) => FilledButton(
      style: FilledButton.styleFrom(backgroundColor: Sea.teal, padding: const EdgeInsets.symmetric(horizontal: 6)),
      onPressed: onTap,
      child: FittedBox(child: Text(label, style: const TextStyle(fontWeight: FontWeight.w900))));

  Widget _line(String label, VoidCallback onTap) => OutlinedButton(
      style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 6)),
      onPressed: onTap,
      child: FittedBox(child: Text(label, style: _strong)));

  Widget _link(String label, VoidCallback onTap) =>
      TextButton(onPressed: onTap, child: Text(label, style: const TextStyle(color: Sea.inkSoft, fontSize: 13, fontWeight: FontWeight.w800)));

  void _rename(BuildContext context) => unawaited(_ask(
      context,
      _Ask(
          title: 'Nouveau pseudo',
          text: 'Il s\'affichera dans les classements.',
          hint: Online.instance.playerName ?? '',
          button: 'Changer',
          maxLength: 16,
          send: (v) => _try(() => Online.instance.rename(v)))));

  Future<void> _logout(BuildContext context) async {
    if (await _sure(context, 'Se déconnecter ?', 'Ta partie reste sur cet appareil. Garde ton code secret pour te reconnecter : ${Online.instance.code ?? ''}',
        'Se déconnecter')) {
      await Online.instance.logout();
    }
  }

  Future<void> _delete(BuildContext context) async {
    if (!await _sure(context, 'Supprimer le compte ?',
        'La sauvegarde en ligne et ta place au classement sont effacées pour toujours. La partie de cet appareil reste.', 'Supprimer')) {
      return;
    }
    final error = await _try(Online.instance.deleteAccount);
    if (error != null && context.mounted) {
      await _panel<void>(context, (d) => [
            const Text('Compte non supprimé', style: _title),
            const SizedBox(height: 8),
            Text(error, textAlign: TextAlign.center, style: _text),
            TextButton(onPressed: () => Navigator.pop(d), child: const Text('OK', style: _text)),
          ]);
    }
  }
}
