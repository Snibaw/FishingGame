import { answer } from '../../src/index.js';

/// Toutes les adresses /api/… ; le reste du site est servi directement par Pages.
export const onRequest = ({ request, env }) => answer(request, env);
