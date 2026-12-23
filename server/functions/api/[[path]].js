import { answer } from '../../src/index.js';

/// Toutes les adresses /api/… ; le reste du site est servi directement par Pages.
/// « later » : ce qui peut finir après la réponse (l'envoi des notifications).
export const onRequest = ({ request, env, waitUntil }) => answer(request, { ...env, later: (p) => waitUntil(p) });
