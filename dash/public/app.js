// Tableau de bord des applis. Pour ajouter une appli : un objet de plus dans APPS (nom, load, summary, render),
// son icône dans ICONS et sa couleur dans style.css.
// Tout texte venu d'un joueur passe par textContent (fonction el), jamais par du HTML.

const GOOGLE_CLIENT_ID = '385860946645-4qh09rtq4l7avnmgdt7f0e31psfb3m79.apps.googleusercontent.com';
const GOOGLE_RETURN = 'https://snibawfishing.pages.dev/connexion'; // déjà autorisée chez Google ; elle nous renvoie ici
const SUPABASE = 'https://paqejdxlfjlnfszfxbem.supabase.co';
const SUPABASE_KEY = 'sb_publishable_uCfI_MauhaXvgqo_9Pe1EA_3ZoGj_RK'; // clé publique, la même que dans l'appli

const HOUR = 3_600_000;
const DAY = 24 * HOUR;
const view = document.getElementById('view');
const store = {
  get: (k) => JSON.parse(localStorage.getItem(k) ?? 'null'),
  set: (k, v) => (v === null ? localStorage.removeItem(k) : localStorage.setItem(k, JSON.stringify(v))),
};

// --- Outils d'affichage ---

function el(tag, props = {}, ...children) {
  const node = document.createElement(tag);
  for (const [k, v] of Object.entries(props)) {
    if (k.startsWith('on')) node.addEventListener(k.slice(2), v);
    else node[k] = v;
  }
  node.append(...children.flat().filter((c) => c !== null && c !== undefined && c !== false));
  return node;
}
const soft = (text) => el('div', { className: 'soft', textContent: text });
const title = (text) => el('h2', { textContent: text });
const card = (...children) => el('div', { className: 'card' }, ...children);
const button = (text, onclick, className = '') => el('button', { type: 'button', textContent: text, onclick, className });
const tiles = (list) => el('div', { className: 'tiles' }, list.map(([value, label, open]) =>
  el('button', { type: 'button', className: 'tile', onclick: open }, el('b', { textContent: value }), el('span', { textContent: label }))));
/// Repère un élément pour qu'une alerte ou une liste puisse y mener.
const anchor = (key, node) => {
  node.dataset.anchor = key;
  return node;
};
const entry = (name, sub, onclick) => el('button', { type: 'button', className: 'entry', onclick }, el('b', { textContent: name }), el('span', { textContent: sub }));
const table = (head, rows) => el('table', {},
  el('tr', {}, head.map((h) => el('th', { textContent: h }))),
  rows.map((r) => el('tr', {}, r.map((c) => el('td', { textContent: c })))));
const empty = (list, text) => (list.length ? list : [soft(text)]);

const number = new Intl.NumberFormat('fr-FR', { notation: 'compact', maximumFractionDigits: 1 });
const dateTime = (t) => (t ? new Date(t).toLocaleString('fr-FR', { day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit' }) : 'jamais');

function toast(text) {
  const t = document.getElementById('toast');
  t.textContent = text;
  t.hidden = false;
  clearTimeout(toast.timer);
  toast.timer = setTimeout(() => (t.hidden = true), 3500);
}

/// La fiche qui monte du bas : la liste derrière un carré. rows : [nom, détail, où aller].
function sheet(name, rows, app) {
  const box = document.getElementById('sheet');
  const go = (key) => () => {
    box.close();
    goTo(app, key);
  };
  box.replaceChildren(
    el('div', { className: 'head' }, el('h3', { textContent: `${name} (${rows.length})` }), button('Fermer', () => box.close())),
    ...empty(rows.map(([who, sub, key]) => entry(who, sub, go(key))), 'Personne pour le moment.'),
    button(`Ouvrir ${APPS.find((a) => a.id === app).name}`, go(null), 'wide'));
  box.showModal();
}

async function goTo(app, key) {
  await show(app);
  if (!key) return window.scrollTo(0, 0);
  const target = view.querySelector(`[data-anchor="${CSS.escape(key)}"]`);
  if (!target) return;
  for (let n = target; n && n !== view; n = n.parentElement) if (n.tagName === 'DETAILS') n.open = true;
  const inside = target.querySelector('details');
  if (inside) inside.open = true;
  target.scrollIntoView({ block: 'center' });
  target.classList.add('flash');
}

// Icônes au trait, dessinées ici.
const ICONS = {
  home: 'M4 4h7v7H4zM13 4h7v7h-7zM4 13h7v7H4zM13 13h7v7h-7z',
  fishing: 'M3 12c3-5 9-6 13 0-4 6-10 5-13 0zM16 12l5-4v8zM7.5 11h.01',
  rmth: 'M12 6c-2-2-5-2-8-1v13c3-1 6-1 8 1 2-2 5-2 8-1V5c-3-1-6-1-8 1zM12 6v13',
  reload: 'M20 11a8 8 0 1 0-2.3 6.3M20 5v6h-6',
  logout: 'M10 4H5v16h5M14 8l4 4-4 4M18 12H9',
};
function icon(name) {
  const NS = 'http://www.w3.org/2000/svg';
  const svg = document.createElementNS(NS, 'svg');
  for (const [k, v] of Object.entries({ viewBox: '0 0 24 24', fill: 'none', stroke: 'currentColor', 'stroke-width': 1.8, 'stroke-linecap': 'round', 'stroke-linejoin': 'round', 'aria-hidden': 'true' })) svg.setAttribute(k, v);
  const path = document.createElementNS(NS, 'path');
  path.setAttribute('d', ICONS[name]);
  svg.append(path);
  return svg;
}
const iconButton = (name, label, onclick) => {
  const b = button('', onclick, 'icon');
  b.append(icon(name));
  b.title = label;
  b.ariaLabel = label;
  return b;
};

/// Barres d'une seule série. Toucher une barre donne sa valeur ; le tableau dessous donne tout.
function chart(name, points) {
  const NS = 'http://www.w3.org/2000/svg';
  const svgEl = (tag, attrs) => {
    const n = document.createElementNS(NS, tag);
    for (const [k, v] of Object.entries(attrs)) n.setAttribute(k, v);
    return n;
  };
  const max = Math.max(1, ...points.map((p) => p.value));
  const w = 600 / points.length;
  const svg = svgEl('svg', { class: 'plot', viewBox: '0 0 600 110', preserveAspectRatio: 'none', role: 'img', 'aria-label': name });
  const read = soft(`Maximum : ${max === 1 && points.every((p) => !p.value) ? 0 : max}. Touche une barre.`);
  svg.append(svgEl('line', { x1: 0, x2: 600, y1: 109.5, y2: 109.5 }));
  points.forEach((p, i) => {
    const h = (p.value / max) * 104;
    if (h) {
      const x = i * w + 1;
      const bw = Math.max(1, w - 2);
      const r = Math.min(4, bw / 2, h);
      svg.append(svgEl('path', { d: `M${x} 109v${-h + r}q0 ${-r} ${r} ${-r}h${bw - 2 * r}q${r} 0 ${r} ${r}v${h - r}z` }));
    }
    const hit = svgEl('rect', { x: i * w, y: 0, width: w, height: 110 });
    const show = () => (read.textContent = `${p.label} : ${p.value}`);
    hit.addEventListener('pointerenter', show);
    hit.addEventListener('click', show);
    svg.append(hit);
  });
  return card(el('h3', { textContent: name }), read, svg,
    el('div', { className: 'axis' }, el('span', { textContent: points[0].label }), el('span', { textContent: points.at(-1).label })),
    el('details', {}, el('summary', { className: 'soft', textContent: 'Tableau' }),
      table(['Quand', 'Joueurs'], points.filter((p) => p.value).reverse().map((p) => [p.label, p.value]))));
}

// Jours et heures : le serveur compte en « numéro d'heure » et « numéro de jour » (à l'heure du téléphone).
const tz = () => -new Date().getTimezoneOffset();
const today = () => Math.floor((Date.now() + tz() * 60_000) / DAY);
const lastDays = (rows, n = 30) => Array.from({ length: n }, (_, i) => {
  const d = today() - n + 1 + i;
  return { label: new Date(d * DAY).toLocaleDateString('fr-FR', { day: 'numeric', month: 'short', timeZone: 'UTC' }), value: rows.find((r) => r.d === d)?.n ?? 0 };
});
const lastHours = (rows) => Array.from({ length: 48 }, (_, i) => {
  const h = Math.floor(Date.now() / HOUR) - 47 + i;
  return { label: new Date(h * HOUR).toLocaleString('fr-FR', { weekday: 'short', hour: '2-digit' }), value: rows.find((r) => r.h === h)?.n ?? 0 };
});

// --- Connexion : un seul compte Google pour tout ---

const random = () => [...crypto.getRandomValues(new Uint8Array(32))].map((b) => b.toString(16).padStart(2, '0')).join('');
const sha256 = async (text) => [...new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(text)))].map((b) => b.toString(16).padStart(2, '0')).join('');

async function goToGoogle() {
  const secret = random();
  const state = `dash-${random().slice(0, 30)}`;
  store.set('asked', { secret, state });
  const url = new URL('https://accounts.google.com/o/oauth2/v2/auth');
  // « email » : RMTH reconnaît son administrateur à son adresse. Le jeu, lui, n'en reçoit et n'en garde aucune.
  url.search = new URLSearchParams({
    client_id: GOOGLE_CLIENT_ID, redirect_uri: GOOGLE_RETURN, response_type: 'id_token', scope: 'openid email',
    prompt: 'select_account', hl: 'fr', nonce: await sha256(secret), state,
  });
  location.assign(url.href);
}

async function fetchJson(url, options = {}) {
  const r = await fetch(url, options);
  const body = await r.json().catch(() => null);
  if (!r.ok) throw Object.assign(new Error(body?.error_description ?? body?.msg ?? body?.message ?? body?.error ?? `Erreur ${r.status}`), { status: r.status });
  return body;
}

const supabaseAuth = async (grant, body) => {
  const j = await fetchJson(`${SUPABASE}/auth/v1/token?grant_type=${grant}`, {
    method: 'POST', headers: { apikey: SUPABASE_KEY, 'content-type': 'application/json' }, body: JSON.stringify(body),
  });
  store.set('rmth', { access: j.access_token, refresh: j.refresh_token, until: Date.now() + (j.expires_in - 60) * 1000 });
};

let loginError = '';

/// Retour de Google, après le « # » : on ouvre les deux accès, chacun vérifié par son propre serveur.
async function comeBack() {
  const answer = new URLSearchParams(location.hash.slice(1));
  const asked = store.get('asked');
  if (location.hash) history.replaceState(null, '', location.pathname);
  const token = answer.get('id_token');
  if (!token) return;
  if (!asked || answer.get('state') !== asked.state) {
    loginError = 'La connexion n\'a pas abouti. Réessaie.';
    return;
  }
  store.set('asked', null);
  const [fe] = await Promise.allSettled([
    fetchJson('/api/login', { method: 'POST', body: JSON.stringify({ idToken: token, secret: asked.secret }) }).then((j) => store.set('fe', j.token)),
    supabaseAuth('id_token', { provider: 'google', id_token: token, nonce: asked.secret }).then(async () => {
      if ((await rpc('is_app_admin')) !== true) {
        store.set('rmth', null);
        throw new Error('pas administrateur');
      }
    }).catch((e) => {
      store.set('rmthError', e.message);
      throw e;
    }),
  ]).then((results) => {
    if (results[1].status === 'fulfilled') store.set('rmthError', null);
    return results;
  });
  if (fe.status === 'rejected') {
    loginError = fe.reason.message;
    toast(loginError);
  }
}

// --- Accès aux données ---

async function fe(path, body) {
  const token = store.get('fe');
  if (!token) throw new Error('Connecte-toi avec ton compte Google.');
  try {
    return await fetchJson(`/api/${path}`, { method: body ? 'POST' : 'GET', headers: { authorization: `Bearer ${token}` }, body: body && JSON.stringify(body) });
  } catch (e) {
    if (e.status === 401) store.set('fe', null);
    throw e;
  }
}

async function rpc(name, params = {}) {
  let s = store.get('rmth');
  if (!s) throw new Error(store.get('rmthError') ? `Accès RMTH refusé : ${store.get('rmthError')}` : 'Connecte-toi avec ton compte Google.');
  if (Date.now() > s.until) {
    try {
      await supabaseAuth('refresh_token', { refresh_token: s.refresh });
    } catch (e) {
      if (e.status >= 400 && e.status < 500) store.set('rmth', null);
      throw e;
    }
    s = store.get('rmth');
  }
  return fetchJson(`${SUPABASE}/rest/v1/rpc/${name}`, {
    method: 'POST', headers: { apikey: SUPABASE_KEY, authorization: `Bearer ${s.access}`, 'content-type': 'application/json' }, body: JSON.stringify(params),
  });
}

/// Une action sur un bouton : faite, on recharge ; ratée, on dit pourquoi.
const act = (work, done = 'C\'est fait.') => async () => {
  try {
    const said = await work();
    if (said === false) return;
    toast(typeof said === 'string' ? said : done);
    await show(current, true);
  } catch (e) {
    toast(e.message);
  }
};

// --- Fishing Evolved ---

const BOARD_NAMES = {
  rank_gold: 'Or total', rank_depth: 'Profondeur (m)', rank_dive: 'Meilleure plongée', rank_species: 'Espèces et variantes',
  rank_size: 'Plus gros poisson', rank_combo: 'Combo', ascension: 'Ascensions', rank_level: 'Niveau', rank_boss: 'Boss vaincus', rank_worlds: 'Mondes',
};
const STATUS = { new: 'Nouvelle', todo: 'À faire', done: 'Réglée' };

function feRequests(d) {
  return empty(d.requests.map((r) => anchor(`req-${r.id}`, card(
    el('b', { textContent: `${STATUS[r.status]} · ${r.name ?? 'Joueur sans compte'}` }),
    soft(`${dateTime(r.at)} · build ${r.version || '?'} · ${r.device}`),
    el('p', { textContent: r.message }),
    el('div', { className: 'row' },
      Object.entries(STATUS).filter(([k]) => k !== r.status).map(([k, label]) => button(label, act(() => fe('fishing/request', { id: r.id, status: k })))),
      button('Supprimer', act(async () => confirm('Supprimer ce message ?') && fe('fishing/request', { id: r.id, status: 'delete' })), 'bad')),
  ))), 'Aucune demande. Elles arrivent par le bouton « Nous écrire » du jeu.');
}

const hideFromBoards = (p) => act(async () => confirm(`Retirer ${p.name} des classements ? Sa partie reste.`) && fe('fishing/player', { id: p.id, action: 'hide' }));

function feFlags(d) {
  return empty(d.flags.map((f) => anchor(`flag-${f.id}-${f.kind}`, card(
    el('b', { textContent: f.name }), el('p', { textContent: f.text }),
    el('div', { className: 'row' },
      button('C\'est normal', act(() => fe('fishing/flag', { id: f.id, kind: f.kind, value: f.value }))),
      button('Voir la fiche', () => goTo('fishing', `p-${f.id}`)),
      button('Retirer du classement', hideFromBoards(f), 'bad'))))), 'Aucune suspicion.');
}

const GIFTS = [['gold', 'Or'], ['scales', 'Écailles'], ['pearls', 'Perles'], ['nacre', 'Nacre noire']];
const giftText = (g) => [...GIFTS.filter(([k]) => g[k] > 0).map(([k, label]) => `${number.format(g[k])} ${label.toLowerCase()}`), g.message && `« ${g.message} »`].filter(Boolean).join(' · ');

/// Choisir un pseudo, lui offrir des ressources et/ou un message qui s'affiche en grand chez lui.
function feGift(d) {
  const who = el('select', {}, el('option', { value: '', textContent: `Tout le monde (${d.players.length} joueurs)` }),
    d.players.map((p) => el('option', { value: p.id, textContent: p.name })));
  who.selectedIndex = Math.min(1, d.players.length); // jamais « tout le monde » sans l'avoir choisi
  const inputs = GIFTS.map(([key, label]) => [key, el('input', { type: 'number', min: 0, step: 1, inputMode: 'numeric', placeholder: label })]);
  const message = el('textarea', { rows: 2, maxLength: 300, placeholder: 'Message en grand sur son écran (facultatif)' });
  const send = act(async () => {
    const gift = { ...(who.value ? { id: who.value } : { everyone: true }), message: message.value.trim(), ...Object.fromEntries(inputs.map(([k, i]) => [k, Math.floor(Number(i.value) || 0)])) };
    const to = who.value ? who.selectedOptions[0].textContent : `TOUT LE MONDE (${d.players.length} joueurs)`;
    if (!giftText(gift)) return toast('Rien à envoyer.'), false;
    if (!confirm(`Envoyer à ${to} : ${giftText(gift)} ?`)) return false;
    await fe('fishing/gift', gift);
  }, 'Envoyé.');
  return [
    card(el('div', { className: 'form' }, who, inputs.map(([, i]) => i), message, button('Envoyer', send, 'main'))),
    ...d.gifts.map((g) => card(el('b', { textContent: g.name }), soft(`${giftText(g)} · ${g.claimed_at ? `reçu ${dateTime(g.claimed_at)}` : 'en attente'}`),
      g.claimed_at ? null : button('Annuler', act(() => fe('fishing/gift', { cancel: g.id })), 'bad'))),
    soft('Reçu quand le joueur est sur l\'accueil du jeu, à jour et connecté à son compte.'),
  ];
}

function fePlayers(d) {
  return empty(d.players.map((p) => anchor(`p-${p.id}`, card(
    el('details', {},
      el('summary', {}, el('b', { textContent: p.name }), ` · niveau ${p.level ?? '?'}${p.hidden ? ' · hors classement' : ''}`, soft(`Vu ${dateTime(p.seen_at)} · ${p.device ?? '?'}`)),
      table(['', ''], [
        ['Inscrit', dateTime(p.created_at)],
        ['Or', p.gold === null ? '?' : number.format(p.gold)],
        ['Ascensions', p.ascensions ?? '?'],
        ['Équipage', p.crew ?? 'aucun'],
        ['Compte Google', p.google ? 'relié' : 'non'],
        ['Dernière sauvegarde', dateTime(p.saved_at)],
      ]),
      el('div', { className: 'row' },
        button('Changer le pseudo', act(async () => {
          const name = prompt('Nouveau pseudo', p.name)?.trim();
          return Boolean(name) && fe('fishing/player', { id: p.id, action: 'rename', name });
        })),
        button(p.hidden ? 'Remettre au classement' : 'Retirer du classement', act(async () =>
          (p.hidden || confirm(`Retirer ${p.name} des classements ? Sa partie reste.`)) && fe('fishing/player', { id: p.id, action: p.hidden ? 'show' : 'hide' })), p.hidden ? '' : 'bad')),
    )))), 'Aucun joueur.');
}

function feBoards(d) {
  return Object.entries(BOARD_NAMES).map(([key, name]) => card(el('details', {},
    el('summary', {}, el('b', { textContent: name })),
    table(['', 'Joueur', 'Record'], d.scores.filter((s) => s.board === key).map((s, i) =>
      [i + 1, s.hidden ? `${s.name} (retiré)` : s.name, number.format(s.value)])))));
}

const fishing = {
  id: 'fishing',
  name: 'Fishing Evolved',
  load: () => fe(`fishing?tz=${tz()}`),
  summary(d) {
    const newWeek = d.created.filter((r) => r.d > today() - 7).reduce((a, r) => a + r.n, 0);
    const dayOf = (t) => Math.floor((t + tz() * 60_000) / DAY);
    const line = (p) => [p.name, `Niveau ${p.level ?? '?'} · ${p.device ?? '?'} · vu ${dateTime(p.seen_at)}`, `p-${p.id}`];
    const among = (ids) => d.players.filter((p) => ids.includes(p.id));
    const list = (name, players) => () => sheet(name, players.map(line), 'fishing');
    const requests = (name, status) => {
      const found = d.requests.filter((r) => r.status === status);
      return [found.length, name, () => sheet(name[0].toUpperCase() + name.slice(1), found.map((r) => [r.name ?? 'Joueur sans compte', r.message, `req-${r.id}`]), 'fishing')];
    };
    return {
      tiles: [
        [d.online.length, 'connectés', list('Connectés', among(d.online))],
        [d.today.length, 'actifs aujourd\'hui', list('Actifs aujourd\'hui', among(d.today))],
        [d.players.length, 'joueurs', list('Joueurs', d.players)],
        [newWeek, 'nouveaux en 7 jours', list('Nouveaux en 7 jours', d.players.filter((p) => dayOf(p.created_at) > today() - 7))],
        requests('demandes nouvelles', 'new'),
        requests('à faire', 'todo'),
      ],
      daily: lastDays(d.days),
    };
  },
  alerts(d) {
    return [
      ...d.flags.map((f) => ({ bad: true, title: `Suspicion de triche : ${f.name}`, text: f.text, key: `flag-${f.id}-${f.kind}` })),
      ...d.requests.filter((r) => r.status === 'new').map((r) => ({ title: `Message de ${r.name ?? 'un joueur sans compte'}`, text: r.message, at: r.at, key: `req-${r.id}` })),
    ];
  },
  render(d) {
    return [
      tiles(this.summary(d).tiles),
      ...(d.flags.length ? [title('Suspicions de triche'), ...feFlags(d)] : []),
      chart('Connectés par heure (48 h)', lastHours(d.hours)),
      chart('Joueurs actifs par jour (30 j)', lastDays(d.days)),
      chart('Nouveaux joueurs par jour (30 j)', lastDays(d.created)),
      title('Demandes'), ...feRequests(d),
      title('Cadeaux et messages'), ...feGift(d),
      title('Joueurs'), ...fePlayers(d),
      title('Classements'), ...feBoards(d),
      soft('Seuls les joueurs avec un compte sont visibles. Présence comptée depuis l\'installation du tableau de bord.'),
    ];
  },
};

// --- RMTH ---

async function translate(text, from, to) {
  if (!text) return '';
  try {
    const j = await fetchJson(`https://api.mymemory.translated.net/get?${new URLSearchParams({ q: text, langpair: `${from}|${to}` })}`);
    const out = j.responseData?.translatedText?.trim() ?? '';
    return out.toUpperCase().includes('MYMEMORY WARNING') ? '' : out;
  } catch {
    return '';
  }
}

const decide = (s, accept) => act(async () => {
  const params = { p_id: s.id, p_accept: accept };
  if (accept) {
    // Les deux versions, française et anglaise ; celle qui manque est traduite, à relire.
    let fr = s.lang === 'en' && !s.text_en ? '' : s.text;
    let en = s.lang === 'en' && !s.text_en ? s.text : s.text_en ?? '';
    if (!fr) fr = await translate(en, 'en', 'fr');
    if (!en) en = await translate(fr, 'fr', 'en');
    const text = prompt('Question en français', fr)?.trim();
    if (!text) return false;
    const textEn = prompt('Question en anglais (à relire)', en);
    if (textEn === null) return false;
    Object.assign(params, { p_text: text, p_text_en: textEn.trim() });
  } else if (!confirm('Refuser cette question ?')) return false;
  await rpc('admin_decide_suggestion', params);
});

const BAN_ANSWERS = { inconnu: 'Aucun compte avec cet e-mail ou ce code.', admin: 'On ne peut pas bannir un administrateur.', deja: 'Ce compte est déjà banni.' };
const mo = (bytes) => `${Math.round(bytes / 1048576)} Mo`;
const ALERTS = {
  answers: 'pages enregistrées', comments: 'petits mots', reactions: 'réactions', join: 'codes de famille essayés', invite: 'invitations',
  media: 'photos ou voix', custom_questions: 'questions posées', family_code: 'codes de famille demandés', create_family: 'familles créées',
  media_quota: 'Mo de photos et de voix', media_day: 'Mo de photos et de voix', drafts: 'brouillons', family_preview: 'codes de famille regardés',
};
// Au-delà de 1 To, c'est le compte de l'administrateur : pas de limite.
const space = (u) => (u.limit_bytes >= 1024 ** 4 ? `${mo(u.used_bytes)} · sans limite` : `${mo(u.used_bytes)} / ${mo(u.limit_bytes)}`);

const openReports = (d) => d.reports.filter((r) => r.status === 'open');
const markRead = (id) => store.set('rmthRead', [...(store.get('rmthRead') ?? []), id]);

const rmth = {
  id: 'rmth',
  name: 'RMTH',
  week: false,
  async load() {
    const names = ['admin_feedback', 'admin_reports', 'admin_question_suggestions', 'admin_alerts', 'admin_banned', 'admin_usage', 'admin_crashes', 'admin_storage'];
    const [dash, week, all, ...rest] = await Promise.all([
      rpc('admin_dashboard', { p_tz: Intl.DateTimeFormat().resolvedOptions().timeZone }),
      rpc('admin_leaderboard', { p_week: true }), rpc('admin_leaderboard', { p_week: false }),
      ...names.map((n) => rpc(n)),
    ]);
    const [feedback, reports, suggestions, alerts, banned, usage, crashes, storage] = rest;
    return { ...dash, week, all, feedback, reports, suggestions, alerts, banned, usage, crashes, storage: storage[0] ?? {} };
  },
  summary(d) {
    const since = (t, from) => Date.parse(t) >= from;
    const hour = Math.floor(Date.now() / HOUR) * HOUR;
    const midnight = new Date().setHours(0, 0, 0, 0);
    const line = (u) => [u.who, `${u.anonymous ? 'Démo · ' : ''}${u.answers} pages · vu ${dateTime(u.last_seen_at)}`, `u-${u.reader_code}`];
    const list = (name, users) => [users.length, name.toLowerCase(), () => sheet(name, users.map(line), 'rmth')];
    const ideas = d.feedback.map((f) => [f.who, f.title || f.message, `fb-${f.id}`]);
    const todo = [
      ...openReports(d).map((r) => [`Signalement de ${r.reporter ?? '?'}`, r.comment_text ?? r.reported_text ?? '', `rep-${r.id}`]),
      ...d.suggestions.filter((s) => s.status === 'pending').map((s) => [`Question de ${s.who ?? '?'}`, s.text, `sug-${s.id}`]),
    ];
    return {
      tiles: [
        list('Actifs cette heure', d.users.filter((u) => since(u.last_seen_at, hour))),
        list('Actifs aujourd\'hui', d.users.filter((u) => since(u.last_seen_at, midnight))),
        list('Comptes', d.users),
        list('Nouveaux en 7 jours', d.users.filter((u) => since(u.created_at, Date.now() - 7 * DAY))),
        [ideas.length, 'idées et soucis', () => sheet('Idées et soucis', ideas, 'rmth')],
        [todo.length, 'à traiter', () => sheet('À traiter', todo, 'rmth')],
      ],
      daily: lastDays(d.days),
    };
  },
  alerts(d) {
    const read = store.get('rmthRead') ?? [];
    return [
      ...d.alerts.filter((a) => !a.handled_at).map((a) => ({ bad: true, title: `Alerte de sécurité : ${a.who ?? 'compte supprimé'}`, text: `${ALERTS[a.action] ?? a.action} : ${a.hits}`, at: Date.parse(a.created_at), key: `sec-${a.id}` })),
      ...openReports(d).map((r) => ({ bad: true, title: `Signalement de ${r.reporter ?? '?'}`, text: r.comment_text ?? r.reported_text ?? '', at: Date.parse(r.created_at), key: `rep-${r.id}` })),
      ...d.feedback.filter((f) => !read.includes(f.id)).map((f) => ({ title: `Idée ou souci de ${f.who}`, text: f.title || f.message, at: Date.parse(f.created_at), key: `fb-${f.id}` })),
      ...d.suggestions.filter((s) => s.status === 'pending').map((s) => ({ title: `Question proposée par ${s.who ?? '?'}`, text: s.text, at: Date.parse(s.created_at), key: `sug-${s.id}` })),
      ...(d.crashes.length ? [{ title: `${d.crashes.length} plantage${d.crashes.length > 1 ? 's' : ''}`, text: d.crashes[0].error.slice(0, 120), key: 'crashes' }] : []),
    ];
  },
  render(d) {
    const open = openReports(d);
    const read = store.get('rmthRead') ?? [];
    const by = (status) => d.suggestions.filter((s) => s.status === status);
    const suggestion = (s) => anchor(`sug-${s.id}`, card(
      el('p', { textContent: s.text }), s.text_en && s.text_en !== s.text ? soft(s.text_en) : null, soft(`${s.who ?? ''} · ${dateTime(s.created_at)}`),
      s.status === 'published' ? null : el('div', { className: 'row' },
        button(s.status === 'pending' ? 'Accepter' : 'Modifier', decide(s, true)),
        button(s.status === 'pending' ? 'Refuser' : 'Retirer', decide(s, false), 'bad'))));
    const board = this.week ? d.week : d.all;
    return [
      tiles(this.summary(d).tiles),
      chart('Actifs par heure (48 h)', lastHours(d.hours)),
      chart('Comptes actifs par jour (30 j)', lastDays(d.days)),

      title('Idées et soucis'),
      ...empty(d.feedback.map((f) => anchor(`fb-${f.id}`, card(
        el('b', { textContent: f.title || 'Sans titre' }), soft(`${f.who} · ${dateTime(f.created_at)} · ${f.app_version} · ${f.device}`), el('p', { textContent: f.message }),
        el('div', { className: 'row' },
          read.includes(f.id) ? null : button('Marquer comme lu', act(async () => markRead(f.id), 'Lu.')),
          button('Effacer', act(async () => confirm('Effacer ce message ?') && rpc('admin_delete_feedback', { p_id: f.id })), 'bad'))))), 'Aucun message.'),

      title('Signalements'),
      ...empty(open.map((r) => anchor(`rep-${r.id}`, card(
        el('p', { textContent: r.comment_text ?? r.reported_text ?? '(mot déjà effacé)' }),
        soft(`Écrit par ${r.comment_author ?? '?'} · signalé par ${r.reporter ?? '?'} · ${dateTime(r.created_at)}${r.reason ? ` · ${r.reason}` : ''}`),
        el('div', { className: 'row' },
          button('Ignorer', act(() => rpc('admin_handle_report', { p_report_id: r.id, p_remove: false }))),
          button('Retirer le mot', act(async () => confirm('Retirer ce mot ?') && rpc('admin_handle_report', { p_report_id: r.id, p_remove: true })), 'bad'))))), 'Aucun signalement en attente.'),
      el('details', {}, el('summary', { textContent: 'Déjà traités' }), d.reports.filter((r) => r.status !== 'open').slice(0, 20).map((r) => card(
        el('p', { textContent: r.comment_text ?? r.reported_text ?? '(mot déjà effacé)' }),
        soft(`${r.status === 'removed' ? 'Mot retiré' : 'Ignoré'} · écrit par ${r.comment_author ?? '?'} · signalé par ${r.reporter ?? '?'} · ${dateTime(r.created_at)}${r.reason ? ` · ${r.reason}` : ''}`)))),

      title('Questions proposées'), ...empty(by('pending').map(suggestion), 'Aucune question en attente.'),
      el('h3', { textContent: `File de la semaine (${by('accepted').length})` }), ...by('accepted').map(suggestion),
      el('details', {}, el('summary', { textContent: 'Déjà publiées' }), by('published').slice(0, 10).map(suggestion)),

      title('Comptes'),
      ...d.users.map((u) => anchor(`u-${u.reader_code}`, card(el('details', {},
        el('summary', {}, el('b', { textContent: u.who }), u.anonymous ? ' · démo' : '', soft(`Vu ${dateTime(u.last_seen_at)}`)),
        table(['', ''], [['Inscrit', dateTime(u.created_at)], ['Code lecteur', u.reader_code], ['Pages écrites', u.answers], ['Familles', u.families]]))))),
      el('h3', { textContent: 'Alertes de sécurité' }),
      ...empty(d.alerts.slice(0, 20).map((a) => anchor(`sec-${a.id}`, card(
        el('b', { textContent: a.who ?? 'Compte supprimé' }), soft(`${ALERTS[a.action] ?? a.action} : ${a.hits} · ${dateTime(a.created_at)}`),
        soft(a.blocked_until && Date.parse(a.blocked_until) > Date.now() ? 'Compte suspendu (lecture seule) pour 24 heures.' : 'Plus suspendu.'),
        a.blocked_until && Date.parse(a.blocked_until) > Date.now() ? button('Débloquer', act(() => rpc('admin_unblock', { p_user_id: a.user_id }))) : null,
        // La même fonction classe l'alerte et lève la suspension s'il en reste une.
        !a.handled_at && !(Date.parse(a.blocked_until) > Date.now()) ? button('C\'est vu', act(() => rpc('admin_unblock', { p_user_id: a.user_id }))) : null))), 'Aucune alerte.'),
      el('h3', { textContent: 'Comptes bannis' }),
      ...empty(d.banned.map((b) => card(el('b', { textContent: b.label }), soft(`Depuis le ${dateTime(b.created_at)}`), button('Débannir', act(() => rpc('admin_unban', { p_id: b.id }))))), 'Aucun compte banni.'),
      button('Bannir un compte', act(async () => {
        const target = prompt('E-mail ou code lecteur du compte à bannir')?.trim();
        if (!target || !confirm(`Bannir « ${target} » ? Ce compte n'aura plus accès à rien.`)) return false;
        return BAN_ANSWERS[await rpc('admin_ban', { p_target: target })] ?? 'Compte banni.';
      }), 'bad'),

      title('Classement'),
      el('div', { className: 'row' }, [false, true].map((week) =>
        button(week ? 'Cette semaine' : 'Depuis toujours', () => { this.week = week; show(current); }, this.week === week ? 'on' : ''))),
      card(table(['', 'Écrivain', 'Pages'], board.map((e, i) => [i + 1, e.who, e.answers]))),

      title('Technique'),
      anchor('crashes', el('div')),
      card(soft(`Photos et voix : ${mo(d.storage.used_bytes ?? 0)} sur 1 024 Mo · base : ${mo(d.storage.db_bytes ?? 0)} sur 500 Mo`),
        (d.storage.used_bytes ?? 0) >= 0.8 * 1024 ** 3 || (d.storage.db_bytes ?? 0) >= 0.8 * 500 * 1024 ** 2 ? el('b', { textContent: 'Attention : plus de 80 % de l\'offre gratuite est utilisée.' }) : null,
        el('details', {}, el('summary', { textContent: 'Place par compte' }), table(['Compte', 'Place'], d.usage.map((u) => [u.who ?? 'Sans nom', space(u)])))),
      ...empty(d.crashes.map((c) => card(el('details', {},
        el('summary', {}, c.error.slice(0, 120), soft(`${dateTime(c.created_at)} · ${c.app_version} · ${c.device}`)), el('p', { textContent: c.stack })))), 'Aucun plantage.'),
      d.crashes.length ? button('Vider les plantages', act(async () => confirm('Vider la liste des plantages ?') && rpc('admin_clear_crashes')), 'bad') : null,
    ];
  },
};

// --- Pages ---

const APPS = [fishing, rmth];
let current = 'home';
const data = {};

async function show(id, reload = false) {
  if (current !== id) window.scrollTo(0, 0);
  current = id;
  document.body.dataset.app = id;
  document.getElementById('heading').textContent = APPS.find((a) => a.id === id)?.name ?? 'Mes applis';
  for (const b of document.querySelectorAll('nav button')) b.classList.toggle('on', b.dataset.id === id);
  if (reload) for (const k of Object.keys(data)) delete data[k];
  const wanted = id === 'home' ? APPS : APPS.filter((a) => a.id === id);
  if (wanted.some((a) => !data[a.id])) view.replaceChildren(soft('Chargement…'));
  await Promise.all(wanted.map(async (a) => {
    data[a.id] ??= await a.load().then((d) => ({ d }), (e) => ({ error: e.message }));
  }));
  if (current !== id) return;
  if (!store.get('fe') && !store.get('rmth')) return signIn();
  const failed = (a) => card(el('b', { textContent: a.name }), soft(data[a.id].error), button('Se reconnecter', goToGoogle));
  const blocks = wanted.map((a) => {
    const { d, error } = data[a.id];
    if (error) return failed(a);
    if (id !== 'home') return a.render(d);
    const s = a.summary(d);
    const section = el('section', { className: 'app' }, title(a.name), tiles(s.tiles), chart('Actifs par jour (30 j)', s.daily), button(`Gérer ${a.name}`, () => show(a.id), 'wide'));
    section.dataset.app = a.id;
    return section;
  });
  view.replaceChildren(...[id === 'home' ? alertBox(wanted) : null, ...blocks.flat(2)].filter(Boolean));
}

/// En tête de l'accueil : tout ce qui attend une réponse, toutes applis confondues, les soupçons d'abord.
function alertBox(apps) {
  const all = apps.flatMap((a) => (data[a.id].d ? a.alerts(data[a.id].d).map((x) => ({ ...x, app: a })) : []))
    .sort((x, y) => Boolean(y.bad) - Boolean(x.bad) || (y.at ?? 0) - (x.at ?? 0));
  if (!all.length) return el('div', { className: 'soft calm', textContent: 'Aucune alerte en attente.' });
  return el('section', {}, title(`Alertes (${all.length})`), all.map((x) => {
    const b = entry(x.title, `${x.app.name}${x.at ? ` · ${dateTime(x.at)}` : ''} · ${x.text}`, () => goTo(x.app.id, x.key));
    b.classList.add('alert');
    if (x.bad) b.classList.add('bad');
    b.dataset.app = x.app.id;
    return b;
  }));
}

/// Le « G » de Google, dessiné ici : la page ne charge rien d'ailleurs.
function googleMark() {
  const NS = 'http://www.w3.org/2000/svg';
  const svg = document.createElementNS(NS, 'svg');
  svg.setAttribute('viewBox', '0 0 48 48');
  svg.setAttribute('aria-hidden', 'true');
  for (const [fill, d] of [
    ['#EA4335', 'M24 9.5c3.5 0 6.6 1.2 9.1 3.6l6.8-6.8C35.8 2.4 30.3 0 24 0 14.6 0 6.5 5.4 2.6 13.2l7.9 6.2C12.4 13.7 17.7 9.5 24 9.5z'],
    ['#4285F4', 'M47 24.5c0-1.6-.1-3.1-.4-4.5H24v9h12.9c-.6 3-2.3 5.5-4.8 7.2l7.7 6C44.3 38 47 31.8 47 24.5z'],
    ['#FBBC05', 'M10.5 28.6c-.5-1.400-.8-3-.8-4.600s.3-3.100.8-4.600l-7.900-6.200C.9 16.500 0 20.100 0 24s.9 7.500 2.600 10.800z'],
    ['#34A853', 'M24 48c6.500 0 11.900-2.100 15.800-5.800l-7.700-6c-2.100 1.500-4.900 2.300-8.100 2.300-6.300 0-11.600-4.200-13.500-9.900l-7.900 6.200C6.500 42.600 14.600 48 24 48z'],
  ]) {
    const path = document.createElementNS(NS, 'path');
    path.setAttribute('fill', fill);
    path.setAttribute('d', d);
    svg.append(path);
  }
  return svg;
}

function signIn() {
  document.body.classList.add('login');
  document.getElementById('tabs').hidden = true;
  document.getElementById('tools').hidden = true;
  const google = button('', goToGoogle, 'google');
  google.replaceChildren(googleMark(), 'Continuer avec Google');
  view.replaceChildren(el('section', { className: 'welcome' },
    el('div', { className: 'logo', ariaHidden: 'true' }, el('i'), el('i'), el('i')),
    el('h1', { textContent: 'Mes applis' }),
    el('p', { textContent: 'Fishing Evolved et RMTH, au même endroit.' }),
    loginError ? el('p', { className: 'error', role: 'alert', textContent: loginError }) : null,
    google,
    el('div', { className: 'soft', textContent: 'Page privée, réservée à son propriétaire.' })));
}

// Lien d'un e-mail d'alerte (?voir=appli:alerte), gardé le temps de se connecter.
const wantedLink = new URLSearchParams(location.search).get('voir');
if (wantedLink) {
  store.set('voir', wantedLink);
  history.replaceState(null, '', location.pathname + location.hash);
}
await comeBack().catch((e) => toast(e.message));
if (store.get('fe') || store.get('rmth')) {
  const tabs = document.getElementById('tabs');
  tabs.append(...[{ id: 'home', name: 'Général' }, ...APPS].map((a) => {
    const b = button('', () => show(a.id));
    b.append(icon(a.id), a.name);
    b.dataset.id = a.id;
    b.dataset.app = a.id;
    return b;
  }));
  tabs.hidden = false;
  const tools = document.getElementById('tools');
  tools.className = 'icons';
  tools.append(
    iconButton('reload', 'Actualiser', () => show(current, true)),
    iconButton('logout', 'Se déconnecter', async () => {
      if (!confirm('Se déconnecter ?')) return;
      await fe('logout', {}).catch(() => {});
      // L'accès RMTH est aussi fermé chez Supabase, pas seulement oublié ici.
      const access = store.get('rmth')?.access;
      if (access) await fetch(`${SUPABASE}/auth/v1/logout?scope=local`, { method: 'POST', headers: { apikey: SUPABASE_KEY, authorization: `Bearer ${access}` } }).catch(() => {});
      for (const k of ['fe', 'rmth', 'rmthError']) store.set(k, null);
      location.reload();
    }));
  tools.hidden = false;
  const [app, key] = (store.get('voir') ?? '').split(':');
  store.set('voir', null);
  if (APPS.some((a) => a.id === app)) await goTo(app, key);
  else await show('home');
} else signIn();
