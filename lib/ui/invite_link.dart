import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../game/feel.dart';
import '../lang.dart';
import '../state/crew.dart';
import '../state/online.dart';
import '../state/player.dart';
import 'account_sheet.dart';
import 'theme.dart';

/// Inviter par un lien : il ouvre le jeu dans le navigateur et fait entrer dans l'équipage.

/// Le code d'un lien ouvert, mis de côté par web/index.html (même nom là-bas) jusqu'à ce que le joueur ait répondu.
const inviteLinkKey = 'invitation_equipage';

/// Le lien de mon équipage, à copier ou à annuler.
Future<void> showInviteLink(BuildContext context, Crew crew) async {
  ({Uri url, DateTime until})? link;
  if (!await tryOnline(context, () async => link = await crew.link()) || !context.mounted) return;
  final (:url, :until) = link!;
  final days = (until.difference(DateTime.now()).inHours / 24).ceil().clamp(1, 7);
  Feel.play(Sfx.clic);
  await showPanel<void>(context, (d) => [
        Text(tr('Lien d\'invitation', 'Invite link'), textAlign: TextAlign.center, style: panelTitle),
        const SizedBox(height: 8),
        Text(
            tr('Envoie-le à un ami : il ouvre le jeu et rejoint ton équipage. Il marche encore $days jour${days > 1 ? 's' : ''}, pour tous ceux qui l\'ont.',
                'Send it to a friend: it opens the game and adds them to your crew. It works for $days more day${days > 1 ? 's' : ''}, for anyone who has it.'),
            textAlign: TextAlign.center,
            style: panelText),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: Sea.row(0),
          child: Text('$url', textAlign: TextAlign.center, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w800, fontSize: 13)),
        ),
        const SizedBox(height: 14),
        CopyButton(text: '$url', label: tr('Copier le lien', 'Copy the link')),
        TextButton(
          onPressed: () async {
            if (await tryOnline(d, crew.unlink) && d.mounted) Navigator.pop(d);
          },
          child: Text(tr('Annuler ce lien', 'Cancel this link'), style: const TextStyle(color: Sea.coralShadow, fontWeight: FontWeight.w800, fontSize: 14)),
        ),
        TextButton(onPressed: () => Navigator.pop(d), child: Text(tr('Fermer', 'Close'), style: panelText)),
      ]);
}

/// Au retour sur l'accueil après un lien. Renvoie false s'il n'y en a pas.
Future<bool> offerCrewInvite(BuildContext context, Player player, {Crew? crew, Online? online}) async {
  final prefs = await SharedPreferences.getInstance();
  final code = prefs.getString(inviteLinkKey);
  if (code == null || !context.mounted) return false;
  final c = crew ?? Crew.instance, o = online ?? Online.instance;
  Future<void> forget() => prefs.remove(inviteLinkKey);
  ({String name, String by, int level, bool full})? invite;
  try {
    invite = await c.peek(code);
  } on OnlineError catch (e) {
    // Sans réseau, le lien attend la prochaine ouverture.
    if (e.status == 404) await forget();
    if (context.mounted) await tell(context, tr('Invitation', 'Invitation'), e.message);
    return true;
  }
  if (!context.mounted) return true;
  final (:name, :by, :level, :full) = invite;
  if (full) {
    await forget();
    if (context.mounted) await tell(context, tr('Invitation', 'Invitation'), tr('L\'équipage « $name » est complet.', 'The crew “$name” is full.'));
    return true;
  }
  final head = tr('$by t\'invite dans son équipage « $name » (niveau $level).', '$by invites you to their crew “$name” (level $level).');
  if (!o.signedIn) {
    final go = await _ask(context, head, tr('Il te faut un compte : un pseudo suffit.', 'You need an account: a nickname is enough.'), tr('Mon compte', 'My account'));
    if (go != true) {
      if (go == false) await forget();
      return true;
    }
    if (!context.mounted) return true;
    await showAccountSheet(context, player);
    // Pas encore de compte : l'invitation reviendra à la prochaine ouverture.
    if (!o.signedIn || !context.mounted) return true;
  }
  // Mon équipage actuel doit être connu avant de demander.
  await c.beat();
  if (!context.mounted) return true;
  if (c.name == name) {
    await forget();
    return true;
  }
  final mine = c.name;
  final go = await _ask(
      context,
      head,
      mine == null
          ? tr('Tu montes à bord ?', 'Coming aboard?')
          : tr('Tu quittes « $mine » pour « $name ». Si tu y es seul à bord, « $mine » disparaît avec son niveau.', 'You leave “$mine” for “$name”. If you\'re its only member, “$mine” disappears along with its level.'),
      mine == null ? tr('Rejoindre', 'Join') : tr('Changer d\'équipage', 'Switch crews'));
  if (go == null) return true;
  await forget();
  if (go && context.mounted && await tryOnline(context, () => c.enter(code, swap: mine != null))) Feel.play(Sfx.carteRare);
  return true;
}

/// true : oui ; false : non merci ; null : fermé sans répondre, à reproposer.
Future<bool?> _ask(BuildContext context, String head, String text, String yes) => showPanel<bool>(context, (d) => [
      Text(head, textAlign: TextAlign.center, style: panelTitle),
      const SizedBox(height: 8),
      Text(text, textAlign: TextAlign.center, style: panelText),
      const SizedBox(height: 16),
      RopeButton(label: yes, width: 240, height: 54, fontSize: 18, onTap: () => Navigator.pop(d, true)),
      TextButton(onPressed: () => Navigator.pop(d, false), child: Text(tr('Non merci', 'No thanks'), style: panelText)),
    ]);
