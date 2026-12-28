import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart' show Clipboard, ClipboardData, PlatformException;
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../lang.dart';
import '../state/online.dart';
import '../state/player.dart';
import '../state/site_update.dart';
import '../state/updates.dart';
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
          TextButton(onPressed: () => Navigator.pop(d, false), child: Text(tr('Annuler', 'Cancel'), style: _text)),
        ]) ==
    true;

/// Une question avec un champ. [send] renvoie l'erreur à afficher, ou null quand c'est bon.
class _Ask extends StatefulWidget {
  const _Ask({required this.title, required this.text, required this.hint, required this.button, required this.send, this.paste = false, this.maxLength, this.message = false});
  final String title, text, hint, button;
  final Future<String?> Function(String value) send;
  final bool paste;
  final bool message; // texte libre sur plusieurs lignes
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
            autocorrect: widget.message,
            enableSuggestions: widget.message,
            minLines: widget.message ? 4 : 1,
            maxLines: widget.message ? 6 : 1,
            textCapitalization: widget.message ? TextCapitalization.sentences : TextCapitalization.none,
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
            child: Text(tr('Coller', 'Paste'), style: TextStyle(color: Sea.title, fontWeight: FontWeight.w900)),
          ),
        const SizedBox(height: 8),
        RopeButton(label: _busy ? tr('Un instant…', 'One moment…') : widget.button, width: 220, height: 52, fontSize: 18, onTap: _busy ? null : _go),
        TextButton(onPressed: () => Navigator.pop(context, false), child: Text(tr('Annuler', 'Cancel'), style: _text)),
      ]);
}

Future<bool> _ask(BuildContext context, _Ask ask) async => await _panel<bool>(context, (_) => [ask]) == true;

/// Les mêmes fenêtres pour l'écran d'équipage : une question avec un champ, une confirmation, une annonce.
Future<bool> askText(BuildContext context,
        {required String title, required String text, required String button, required int maxLength, required Future<void> Function(String) send, String hint = ''}) =>
    _ask(context, _Ask(title: title, text: text, hint: hint, button: button, maxLength: maxLength, send: (v) => _try(() => send(v))));

/// « Nous écrire » : le message arrive au développeur. Renvoie true s'il est parti.
Future<bool> askMessage(BuildContext context, Future<void> Function(String) send) => _ask(
    context,
    _Ask(
      title: tr('Nous écrire', 'Write to us'),
      text: tr('Un problème, un avis, une idée ? Pour avoir une réponse, écris-nous plutôt par mail.', 'A problem, some feedback, an idea? If you need a reply, email us instead.'),
      hint: tr('Ton message', 'Your message'),
      button: tr('Envoyer', 'Send'),
      maxLength: 2000,
      message: true,
      send: (v) async => v.trim().isEmpty ? tr('Écris quelques mots.', 'Write a few words.') : _try(() => send(v.trim())),
    ));

Future<bool> askSure(BuildContext context, String title, String text, String yes) => _sure(context, title, text, yes);

Future<void> tell(BuildContext context, String title, String text) => _tell(context, title, text);

/// Lance une action en ligne ; un refus du serveur s'affiche. Renvoie true si elle a réussi.
Future<bool> tryOnline(BuildContext context, Future<void> Function() action) async {
  final error = await _try(action);
  if (error != null && context.mounted) await _tell(context, tr('Ça n\'a pas marché', 'That didn\'t work'), error);
  return error == null;
}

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

/// La page des règles (web/confidentialite.html).
void openPrivacy() => unawaited(launchUrl(Uri.parse('https://snibawfishing.pages.dev/confidentialite'), mode: LaunchMode.externalApplication));

const _rulesKey = 'regles_acceptees';

/// Avant de montrer quoi que ce soit aux autres joueurs (pseudo, nom d'équipage, fanion, message), les règles
/// s'acceptent, une fois par appareil : Google l'exige. Le texte est celui de web/confidentialite.html.
Future<bool> acceptRules(BuildContext context) async {
  final prefs = await SharedPreferences.getInstance();
  if (prefs.getBool(_rulesKey) == true) return true;
  if (!context.mounted) return false;
  final ok = await _panel<bool>(context, (d) => [
        Text(tr('Règles à respecter', 'Rules to follow'), textAlign: TextAlign.center, style: _title),
        const SizedBox(height: 10),
        Text(tr('Les pseudos, noms d\'équipage, fanions et messages sont vus par d\'autres joueurs.', 'Nicknames, crew names, flags and messages are seen by other players.'), textAlign: TextAlign.center, style: _text),
        const SizedBox(height: 8),
        Text(tr('Sont interdits : les insultes, le harcèlement, les propos haineux ou sexuels, la violence, la publicité et la diffusion d\'informations personnelles.', 'Forbidden: insults, harassment, hateful or sexual content, violence, advertising and sharing personal information.'), textAlign: TextAlign.center, style: _text.copyWith(color: Sea.ink)),
        const SizedBox(height: 8),
        Text(tr('Tu peux signaler et bloquer un joueur dans le jeu. Le développeur peut retirer un contenu et bannir son auteur.', 'You can report and block a player in the game. The developer can remove content and ban its author.'), textAlign: TextAlign.center, style: _text),
        TextButton(onPressed: openPrivacy, child: Text(tr('Règles de confidentialité', 'Privacy policy'), style: TextStyle(color: Sea.title, fontWeight: FontWeight.w900))),
        RopeButton(label: tr('J\'accepte', 'I agree'), width: 230, height: 52, fontSize: 18, onTap: () => Navigator.pop(d, true)),
        TextButton(onPressed: () => Navigator.pop(d, false), child: Text(tr('Annuler', 'Cancel'), style: _text)),
      ]);
  if (ok != true) return false;
  await prefs.setBool(_rulesKey, true);
  return true;
}

/// La petite fenêtre du compte, pour les autres écrans qui en ont besoin.
const panelTitle = _title, panelText = _text;
Future<T?> showPanel<T>(BuildContext context, List<Widget> Function(BuildContext d) children) => _panel<T>(context, children);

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
    if (e.code != 'CANCELED' && context.mounted) await _tell(context, tr('Google ne répond pas', 'Google isn\'t responding'), tr('Réessaie dans un instant.', 'Try again in a moment.'));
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
  if (error != null) return _tell(context, tr('Connexion Google', 'Google sign-in'), error);
  if (known) {
    return _tell(context, linking ? tr('Partie reliée à Google', 'Game linked to Google') : tr('Content de te revoir, ${Online.instance.playerName} !', 'Good to see you again, ${Online.instance.playerName}!'),
        linking ? tr('Sur un nouvel appareil, touche « Continuer avec Google » pour tout retrouver.', 'On a new device, tap “Continue with Google” to get everything back.') : tr('Ta partie est sauvegardée en ligne.', 'Your game is saved online.'));
  }
  if (!await acceptRules(context) || !context.mounted) return;
  await _ask(
    context,
    _Ask(
      title: tr('Choisis ton pseudo', 'Choose your nickname'),
      text: tr('Il s\'affichera dans les classements. Ta partie sera reliée à ton compte Google.', 'It will show in the leaderboards. Your game will be linked to your Google account.'),
      hint: tr('Ton pseudo', 'Your nickname'),
      button: tr('C\'est parti', 'Let\'s go'),
      maxLength: 16,
      send: (v) => _try(() => Online.instance.googleFinish(answer, name: v)),
    ),
  );
}

/// Bouton blanc avec le logo, comme Google le demande.
class GoogleButton extends StatelessWidget {
  const GoogleButton({super.key, required this.onTap, this.label});
  final String? label;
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
            Image.asset('assets/ui/google.webp', width: 22, height: 22),
            const SizedBox(width: 10),
            Text(label ?? tr('Continuer avec Google', 'Continue with Google'), style: const TextStyle(color: Color(0xFF1F1F1F), fontSize: 16, fontWeight: FontWeight.w700)),
          ]),
        ),
      );
}

/// Nouveau compte, puis le code secret à garder. Renvoie true si le compte est créé.
Future<bool> showCreateAccount(BuildContext context) async {
  if (!await acceptRules(context) || !context.mounted) return false;
  final ok = await _ask(
    context,
    _Ask(
      title: tr('Choisis ton pseudo', 'Choose your nickname'),
      text: tr('Il s\'affichera dans les classements.', 'It will show in the leaderboards.'),
      hint: tr('Ton pseudo', 'Your nickname'),
      button: tr('Créer mon compte', 'Create my account'),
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
        title: tr('Reprendre ma partie', 'Resume my game'),
        text: tr('Le code secret est dans les réglages du jeu, sur l\'appareil où tu joues déjà.', 'The secret code is in the game settings, on the device where you already play.'),
        hint: 'ABCD-EFGH-JKMN-PQRS',
        button: tr('Reprendre', 'Resume'),
        paste: true,
        send: (v) async {
          if (v.trimLeft().startsWith('FE1:')) {
            return await player.importCode(v) ? null : tr('Ce code n\'est pas une partie valide.', 'This code isn\'t a valid game.');
          }
          return _try(() => Online.instance.login(v));
        },
      ),
    );

/// Le code secret du compte. Entré avec Google, l'appareil ne le connaît pas : on en fait un nouveau.
Future<void> showAccountCode(BuildContext context) async {
  if (Online.instance.code == null) {
    if (!await _sure(context, tr('Créer un code secret ?', 'Create a secret code?'), tr('Il ouvre ton compte sans passer par Google. Si tu avais déjà un code, il ne marchera plus.', 'It opens your account without going through Google. If you already had a code, it will stop working.'), tr('Créer le code', 'Create the code'))) return;
    final error = await _try(Online.instance.renewCode);
    if (!context.mounted) return;
    if (error != null) return _tell(context, tr('Code non créé', 'Code not created'), error);
  }
  await _panel<void>(context, (d) => [
      Text(tr('Ton code secret', 'Your secret code'), style: _title),
      const SizedBox(height: 8),
      Text(tr('Entre-le sur un autre appareil pour y retrouver ta partie. Garde-le pour toi : il donne accès à ton compte.', 'Enter it on another device to find your game there. Keep it to yourself: it gives access to your account.'),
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
      CopyButton(text: Online.instance.code ?? '', label: tr('Copier le code', 'Copy the code')),
      TextButton(onPressed: () => Navigator.pop(d), child: Text(tr('Fermer', 'Close'), style: _text)),
    ]);
}

class CopyButton extends StatefulWidget {
  const CopyButton({super.key, required this.text, required this.label});
  final String text, label;

  @override
  State<CopyButton> createState() => _CopyButtonState();
}

class _CopyButtonState extends State<CopyButton> {
  bool _done = false;

  @override
  Widget build(BuildContext context) => RopeButton(
        label: _done ? tr('Copié !', 'Copied!') : widget.label,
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
      Text(fresh ? tr('Bienvenue à bord !', 'Welcome aboard!') : tr('Ta partie partout', 'Your game everywhere'), textAlign: TextAlign.center, style: _title),
      const SizedBox(height: 8),
      Text(
          fresh
              ? tr('Tu as déjà une partie ? Retrouve-la ici.', 'Already have a game? Get it back here.')
              : tr('Relie ta partie à Google : tu la retrouves si tu changes de téléphone, et tu peux la continuer sur navigateur.', 'Link your game to Google: you keep it if you change phones, and you can continue it in a browser.'),
          textAlign: TextAlign.center,
          style: _text),
      const SizedBox(height: 16),
      if (fresh) ...[
        RopeButton(label: tr('Commencer à pêcher', 'Start fishing'), width: 240, height: 54, fontSize: 18, onTap: () => Navigator.pop(d)),
        const SizedBox(height: 10),
      ],
      GoogleButton(onTap: () => Navigator.pop(d, 'google')),
      const SizedBox(height: 4),
      if (!linked)
        TextButton(
            onPressed: () => Navigator.pop(d, fresh ? 'code' : 'creer'),
            child: Text(fresh ? tr('J\'ai un code secret', 'I have a secret code') : tr('Créer un compte sans Google', 'Create an account without Google'), style: _text)),
      if (!fresh) TextButton(onPressed: () => Navigator.pop(d), child: Text(tr('Plus tard', 'Later'), style: _text)),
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

/// La partie en ligne vient d'un jeu plus récent : sans ce message, le joueur croit l'avoir perdue.
Future<void> showSaveTooNew(BuildContext context) async {
  final update = await _panel<bool>(
    context,
    dismissible: false,
    (d) => [
      Text(tr('Mets le jeu à jour', 'Update the game'), textAlign: TextAlign.center, style: _title),
      const SizedBox(height: 8),
      Text(
          tr('Ta partie n\'est pas perdue : elle est gardée en ligne, mais elle vient d\'une version plus récente du jeu. Mets le jeu à jour pour la retrouver.',
              'Your game is not lost: it is saved online, but it comes from a newer version of the game. Update the game to get it back.'),
          textAlign: TextAlign.center,
          style: _text),
      if (!kIsWeb) ...[
        const SizedBox(height: 8),
        Text(tr('Pas encore de mise à jour ? Ta partie t\'attend sur snibawfishing.pages.dev.', 'No update yet? Your game is waiting on snibawfishing.pages.dev.'),
            textAlign: TextAlign.center, style: _text),
      ],
      const SizedBox(height: 16),
      RopeButton(label: tr('Mettre à jour', 'Update'), width: 230, height: 52, fontSize: 18, onTap: () => Navigator.pop(d, true)),
      TextButton(onPressed: () => Navigator.pop(d, false), child: Text(tr('Plus tard', 'Later'), style: _text)),
    ],
  );
  if (update != true) return;
  if (kIsWeb) return reloadSite();
  await launchUrl(Uri.parse(Updates.fromStore ? storeUrl : 'https://github.com/Snibaw/FishingGame/releases/latest'), mode: LaunchMode.externalApplication);
}

/// La partie a avancé ici et ailleurs : le joueur choisit, l'autre est gardée de côté.
Future<void> showSaveConflict(BuildContext context, Player player) async {
  final online = Online.instance.conflict;
  if (online == null) return;
  String line(int level, num gold, int asc) =>
      tr('Niveau $level, ${shortNumber(gold)} or gagnés${asc > 0 ? ', $asc ascension${asc > 1 ? 's' : ''}' : ''}', 'Level $level, ${shortNumber(gold)} gold earned${asc > 0 ? ', $asc ascension${asc > 1 ? 's' : ''}' : ''}');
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
      Text(tr('Quelle partie garder ?', 'Which game do you want to keep?'), textAlign: TextAlign.center, style: _title),
      const SizedBox(height: 6),
      Text(tr('Tu as joué sur deux appareils. L\'autre partie reste récupérable dans les réglages.', 'You played on two devices. The other game can still be recovered in the settings.'), textAlign: TextAlign.center, style: _text),
      const SizedBox(height: 12),
      card(tr('Partie en ligne (${online.device}, ${_ago(online.at)})', 'Online game (${online.device}, ${_ago(online.at)})'), line(online.level, online.gold, online.ascensions), tr('Garder celle-ci', 'Keep this one'), Sea.coral,
          Sea.coralShadow, () => Navigator.pop(d, true)),
      card(tr('Partie de cet appareil', 'This device\'s game'), line(player.level, player.totalGoldEarned, player.ascensions), tr('Garder celle-ci', 'Keep this one'), Sea.teal, Sea.tealShadow,
          () => Navigator.pop(d, false)),
    ],
  );
  if (take != null) await Online.instance.resolve(takeOnline: take);
}

String _ago(DateTime at) {
  final d = DateTime.now().difference(at);
  if (d.inMinutes < 1) return tr('à l\'instant', 'just now');
  if (d.inHours < 1) return tr('il y a ${d.inMinutes} min', '${d.inMinutes} min ago');
  if (d.inDays < 1) return tr('il y a ${d.inHours} h', '${d.inHours} h ago');
  return tr('il y a ${d.inDays} jour${d.inDays > 1 ? 's' : ''}', '${d.inDays} day${d.inDays > 1 ? 's' : ''} ago');
}

String get _syncState {
  final o = Online.instance;
  if (o.tooOld) return tr('Mets le jeu à jour pour continuer la sauvegarde en ligne.', 'Update the game to keep saving online.');
  return o.lastError ?? (o.lastSync == null ? tr('Pas encore sauvegardée en ligne', 'Not saved online yet') : tr('Sauvegardée en ligne ${_ago(o.lastSync!)}', 'Saved online ${_ago(o.lastSync!)}'));
}

/// Réglages : où en est la sauvegarde, et un bouton vers tout le reste.
class SaveGroup extends StatelessWidget {
  const SaveGroup({super.key, required this.player});
  final Player player;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Online.instance,
        builder: (context, _) {
          final o = Online.instance;
          final signedIn = o.signedIn;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _Heading(tr('Sauvegarde', 'Save')),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: Sea.row(0),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Icon(signedIn ? Icons.cloud_done_rounded : Icons.cloud_off_rounded, color: signedIn ? Sea.teal : Sea.inkFaint, size: 28),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(signedIn ? o.playerName ?? '' : tr('Seulement sur cet appareil', 'Only on this device'), style: _strong.copyWith(fontSize: 16)),
                      Text(signedIn ? _syncState : o.lastError ?? tr('Relie ta partie : sinon elle est perdue si tu changes d\'appareil ou effaces le jeu.', 'Link your game: otherwise it is lost if you change devices or erase the game.'), style: _hint),
                    ]),
                  ),
                ]),
                const SizedBox(height: 10),
                if (!o.google) ...[
                  GoogleButton(label: signedIn ? tr('Relier à Google', 'Link to Google') : tr('Continuer avec Google', 'Continue with Google'), onTap: () => continueWithGoogle(context)),
                  const SizedBox(height: 8),
                ],
                OutlinedButton(
                  onPressed: () => showAccountSheet(context, player),
                  child: Text(signedIn ? tr('Gérer le compte', 'Manage account') : tr('Autres options', 'Other options'), style: _strong),
                ),
              ]),
            ),
          ]);
        },
      );
}

const _hint = TextStyle(color: Sea.inkSoft, fontSize: 13);

class _Heading extends StatelessWidget {
  const _Heading(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
        child: Text(text, style: const TextStyle(color: Sea.coralShadow, fontWeight: FontWeight.w900, fontSize: 16)),
      );
}

/// Tout ce qu'on peut faire de son compte et de sa partie.
Future<void> showAccountSheet(BuildContext context, Player player) => showWoodSheet<void>(
      context: context,
      wallet: false,
      isScrollControlled: true,
      builder: (_) => SafeArea(
        child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(12, 10, 12, 12), child: _Account(player: player)),
      ),
    );

class _Account extends StatefulWidget {
  const _Account({required this.player});
  final Player player;

  @override
  State<_Account> createState() => _AccountState();
}

class _AccountState extends State<_Account> {
  /// La partie écartée par le joueur quand il a dû choisir.
  String? _aside;
  bool _copied = false;

  @override
  void initState() {
    super.initState();
    Online.instance.addListener(_readAside);
    _readAside();
  }

  @override
  void dispose() {
    Online.instance.removeListener(_readAside);
    super.dispose();
  }

  Future<void> _readAside() async {
    final raw = (await SharedPreferences.getInstance()).getString(Player.refusedKey);
    if (mounted) setState(() => _aside = raw);
  }

  @override
  Widget build(BuildContext context) {
    final o = Online.instance;
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SheetTitle(o.signedIn ? o.playerName ?? '' : tr('Mon compte', 'My account')),
      if (o.signedIn) Text(_syncState, textAlign: TextAlign.center, style: _hint),
      _group(tr('Compte', 'Account'), [
        if (o.signedIn) ...[
          _row(Icons.edit_rounded, tr('Changer de pseudo', 'Change nickname'), () => _rename(context)),
          if (o.google)
            _row(Icons.link_off_rounded, tr('Ne plus relier à Google', 'Unlink from Google'), () => _unlink(context))
          else
            _row(Icons.link_rounded, tr('Relier à Google', 'Link to Google'), () => continueWithGoogle(context)),
          _row(Icons.key_rounded, o.code == null ? tr('Créer un code secret', 'Create a secret code') : tr('Voir mon code secret', 'See my secret code'), () => showAccountCode(context),
              hint: tr('Pour entrer sans Google', 'To sign in without Google')),
          _row(Icons.logout_rounded, tr('Se déconnecter', 'Sign out'), () => _logout(context)),
        ] else ...[
          _row(Icons.link_rounded, tr('Continuer avec Google', 'Continue with Google'), () => continueWithGoogle(context)),
          _row(Icons.key_rounded, tr('J\'ai un code secret', 'I have a secret code'), () => showLogin(context, widget.player)),
          _row(Icons.person_add_rounded, tr('Créer un compte sans Google', 'Create an account without Google'), () => showCreateAccount(context)),
        ],
      ]),
      _group(tr('Copie de secours', 'Backup copy'), [
        _row(Icons.copy_rounded, _copied ? tr('Copié !', 'Copied!') : tr('Copier ma partie', 'Copy my game'), () async {
          await Clipboard.setData(ClipboardData(text: widget.player.exportCode()));
          if (mounted) setState(() => _copied = true);
        }, hint: tr('Un long code à coller dans une note', 'A long code to paste in a note')),
        _row(Icons.content_paste_rounded, tr('Remettre une partie copiée', 'Restore a copied game'), _import),
        if (_aside != null) _row(Icons.history_rounded, tr('Reprendre la partie mise de côté', 'Resume the game set aside'), _takeAside),
      ]),
      if (o.signedIn)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: TextButton(
            onPressed: () => _delete(context),
            child: Text(tr('Supprimer le compte', 'Delete account'), style: const TextStyle(color: Sea.coralShadow, fontWeight: FontWeight.w800, fontSize: 15)),
          ),
        ),
    ]);
  }

  Widget _group(String title, List<Widget> rows) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _Heading(title),
        Container(
          clipBehavior: Clip.antiAlias,
          decoration: Sea.row(0),
          child: Material(type: MaterialType.transparency, child: Column(children: rows)),
        ),
      ]);

  Widget _row(IconData icon, String label, VoidCallback onTap, {String? hint}) => InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
            child: Row(children: [
              Icon(icon, color: Sea.title, size: 24),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(label, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w800, fontSize: 15)),
                  if (hint != null) Text(hint, style: _hint),
                ]),
              ),
              const Icon(Icons.chevron_right_rounded, color: Sea.inkFaint),
            ]),
          ),
        ),
      );

  Future<void> _import() => _ask(
        context,
        _Ask(
          title: tr('Remettre une partie copiée', 'Restore a copied game'),
          text: tr('Elle remplace la partie de cet appareil.', 'It replaces the game on this device.'),
          hint: 'FE1:…',
          button: tr('Remettre', 'Restore'),
          paste: true,
          send: (v) async => await widget.player.importCode(v) ? null : tr('Ce code n\'est pas une partie valide.', 'This code isn\'t a valid game.'),
        ),
      );

  Future<void> _takeAside() async {
    if (!await _sure(context, tr('Reprendre la partie mise de côté ?', 'Resume the game set aside?'), tr('Elle remplace la partie de cet appareil.', 'It replaces the game on this device.'), tr('Reprendre', 'Resume'))) return;
    if (!await widget.player.importSave(_aside!)) return;
    await (await SharedPreferences.getInstance()).remove(Player.refusedKey);
    await _readAside();
  }

  Future<void> _rename(BuildContext context) async {
    if (!await acceptRules(context) || !context.mounted) return;
    await _ask(
        context,
        _Ask(
            title: tr('Nouveau pseudo', 'New nickname'),
            text: tr('Il s\'affichera dans les classements.', 'It will show in the leaderboards.'),
            hint: Online.instance.playerName ?? '',
            button: tr('Changer', 'Change'),
            maxLength: 16,
            send: (v) => _try(() => Online.instance.rename(v))));
  }

  /// Sans Google, il ne reste que le code : le joueur doit l'avoir vu avant.
  Future<void> _unlink(BuildContext context) async {
    if (!await _sure(context, tr('Ne plus relier à Google ?', 'Unlink from Google?'), tr('Il te faudra ton code secret pour retrouver ta partie sur un autre appareil.', 'You will need your secret code to get your game back on another device.'), tr('Continuer', 'Continue'))) return;
    if (!context.mounted) return;
    await showAccountCode(context);
    if (Online.instance.code == null) return;
    final error = await _try(Online.instance.googleUnlink);
    if (error != null && context.mounted) await _tell(context, tr('Toujours relié à Google', 'Still linked to Google'), error);
  }

  Future<void> _logout(BuildContext context) async {
    final o = Online.instance;
    final back = o.google ? tr('Pour la retrouver ailleurs, touche « Continuer avec Google ».', 'To get it back elsewhere, tap “Continue with Google”.') : tr('Garde ton code secret pour te reconnecter : ${o.code ?? ''}', 'Keep your secret code to sign in again: ${o.code ?? ''}');
    if (await _sure(context, tr('Se déconnecter ?', 'Sign out?'), tr('Ta partie reste sur cet appareil. $back', 'Your game stays on this device. $back'), tr('Se déconnecter', 'Sign out'))) {
      await Online.instance.logout();
    }
  }

  Future<void> _delete(BuildContext context) async {
    if (!await _sure(context, tr('Supprimer le compte ?', 'Delete the account?'),
        tr('La sauvegarde en ligne et ta place au classement sont effacées pour toujours. La partie de cet appareil reste.', 'The online save and your place in the leaderboard are erased forever. The game on this device stays.'), tr('Supprimer', 'Delete'))) {
      return;
    }
    final error = await _try(Online.instance.deleteAccount);
    if (error != null && context.mounted) {
      await _tell(context, tr('Compte non supprimé', 'Account not deleted'), error);
    }
  }
}
