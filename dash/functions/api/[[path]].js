import { answer } from '../../src/index.js';

export const onRequest = ({ request, env }) => answer(request, env);
