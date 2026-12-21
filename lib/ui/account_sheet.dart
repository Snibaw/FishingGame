import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart' show Clipboard, ClipboardData, PlatformException;
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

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

Future<void> _tell(BuildContext context, String title, String text) => _panel<void>(context, (d) => [
      Text(title, textAlign: TextAlign.center, style: _title),
      const SizedBox(height: 8),
      Text(text, textAlign: TextAlign.center, style: _text),
      TextButton(onPressed: () => Navigator.pop(d), child: const Text('OK', style: _text)),
    ]);

/// Se connecter avec Google, ou relier le compte ouvert.
/// Sur le navigateur, la page part chez Google et le jeu redémarre au retour ([finishGoogleReturn]).
Future<void> continueWithGoogle(BuildContext context) async {
  final url = await Online.instance.googleStart();
  if (kIsWeb) {
    Online.instance.flush();
    await launchUrl(url, webOnlyWindowName: '_self');
    return;
  }
  final String back;
  try {
    // Même nom dans AndroidManifest.xml et web/connexion.html.
    back = await FlutterWebAuth2.authenticate(url: '$url', callbackUrlScheme: 'fishingevolved');
  } on PlatformException catch (e) {
    if (e.code != 'CANCELED' && context.mounted) await _tell(context, 'Google ne répond pas', 'Réessaie dans un instant.');
    return;
  }
  if (context.mounted) await _finishGoogle(context, Uri.parse(back).queryParameters);
}

/// Sur le navigateur, au redémarrage : termine la connexion Google en cours, s'il y en a une.
Future<void> finishGoogleReturn(BuildContext context) async {
  final answer = await Online.instance.takeGoogleReturn();
  if (answer != null && context.mounted) await _finishGoogle(context, answer);
}

Future<void> _finishGoogle(BuildContext context, Map<String, String> answer) async {
  final linking = Online.instance.signedIn;
  var known = true;
  final error = await _try(() async => known = await Online.instance.googleFinish(answer));
  if (!context.mounted) return;
  if (error != null) return _tell(context, 'Connexion Google', error);
  if (known) {
    return _tell(context, linking ? 'Partie reliée à Google' : 'Content de te revoir, ${Online.instance.playerName} !',
        linking ? 'Sur un nouvel appareil, touche « Continuer avec Google » pour tout retrouver.' : 'Ta partie est sauvegardée en ligne.');
  }
  await _ask(
    context,
    _Ask(
      title: 'Choisis ton pseudo',
      text: 'Il s\'affichera dans les classements. Ta partie sera reliée à ton compte Google.',
      hint: 'Ton pseudo',
      button: 'C\'est parti',
      maxLength: 16,
      send: (v) => _try(() => Online.instance.googleFinish(answer, name: v)),
    ),
  );
}

/// Bouton blanc avec le logo, comme Google le demande.
class GoogleButton extends StatelessWidget {
  const GoogleButton({super.key, required this.onTap, this.label = 'Continuer avec Google'});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => OutlinedButton(
        style: OutlinedButton.styleFrom(
          backgroundColor: Colors.white,
          minimumSize: const Size(240, 50),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          side: const BorderSide(color: Color(0xFF747775)),
        ),
        onPressed: onTap,
        child: FittedBox(
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Image.asset('assets/ui/google.png', width: 22, height: 22),
            const SizedBox(width: 10),
            Text(label, style: const TextStyle(color: Color(0xFF1F1F1F), fontSize: 16, fontWeight: FontWeight.w700)),
          ]),
        ),
      );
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

/// Le code secret du compte. Entré avec Google, l'appareil ne le connaît pas : on en fait un nouveau.
Future<void> showAccountCode(BuildContext context) async {
  if (Online.instance.code == null) {
    if (!await _sure(context, 'Créer un code secret ?', 'Il ouvre ton compte sans passer par Google. Si tu avais déjà un code, il ne marchera plus.', 'Créer le code')) return;
    final error = await _try(Online.instance.renewCode);
    if (!context.mounted) return;
    if (error != null) return _tell(context, 'Code non créé', error);
  }
  await _panel<void>(context, (d) => [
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
}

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

const _inviteKey = 'online_invitation_google';

/// Une seule fois : au tout début, retrouver sa partie ; plus tard, relier la sienne à Google.
Future<void> showOnlineInvite(BuildContext context, Player player) async {
  if (!Online.enabled || Online.instance.google) return;
  final linked = Online.instance.signedIn;
  final fresh = player.dives == 0;
  if (!fresh && player.level < 4) return;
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
              ? 'Tu as déjà une partie ? Retrouve-la ici.'
              : 'Relie ta partie à Google : tu la retrouves si tu changes de téléphone, et tu peux la continuer sur navigateur.',
          textAlign: TextAlign.center,
          style: _text),
      const SizedBox(height: 16),
      if (fresh) ...[
        RopeButton(label: 'Commencer à pêcher', width: 240, height: 54, fontSize: 18, onTap: () => Navigator.pop(d)),
        const SizedBox(height: 10),
      ],
      GoogleButton(onTap: () => Navigator.pop(d, 'google')),
      const SizedBox(height: 4),
      if (!linked)
        TextButton(
            onPressed: () => Navigator.pop(d, fresh ? 'code' : 'creer'),
            child: Text(fresh ? 'J\'ai un code secret' : 'Créer un compte sans Google', style: _text)),
      if (!fresh) TextButton(onPressed: () => Navigator.pop(d), child: const Text('Plus tard', style: _text)),
    ],
  );
  if (!context.mounted) return;
  if (choice == 'google') {
    await continueWithGoogle(context);
  } else if (choice == 'creer') {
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
              if (!o.google) ...[
                GoogleButton(label: o.signedIn ? 'Relier à Google' : 'Continuer avec Google', onTap: () => continueWithGoogle(context)),
                const SizedBox(height: 4),
              ],
              if (!o.signedIn)
                Wrap(alignment: WrapAlignment.center, children: [
                  _link('Créer un compte sans Google', () => showCreateAccount(context)),
                  _link('J\'ai un code secret', () => showLogin(context, player)),
                ])
              else ...[
                _fill('Sauvegarder maintenant', o.sync),
                Wrap(alignment: WrapAlignment.center, children: [
                  _link(o.code == null ? 'Créer un code secret' : 'Voir mon code secret', () => showAccountCode(context)),
                  if (o.google) _link('Ne plus relier à Google', () => _unlink(context)),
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

  /// Sans Google, il ne reste que le code : le joueur doit l'avoir vu avant.
  Future<void> _unlink(BuildContext context) async {
    if (!await _sure(context, 'Ne plus relier à Google ?', 'Il te faudra ton code secret pour retrouver ta partie sur un autre appareil.', 'Continuer')) return;
    if (!context.mounted) return;
    await showAccountCode(context);
    if (Online.instance.code == null) return;
    final error = await _try(Online.instance.googleUnlink);
    if (error != null && context.mounted) await _tell(context, 'Toujours relié à Google', error);
  }

  Future<void> _logout(BuildContext context) async {
    final o = Online.instance;
    final back = o.google ? 'Pour la retrouver ailleurs, touche « Continuer avec Google ».' : 'Garde ton code secret pour te reconnecter : ${o.code ?? ''}';
    if (await _sure(context, 'Se déconnecter ?', 'Ta partie reste sur cet appareil. $back', 'Se déconnecter')) {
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
      await _tell(context, 'Compte non supprimé', error);
    }
  }
}
