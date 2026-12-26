// Intro Snibaw sur l'écran de chargement du site : la même que lib/ui/intro.dart (mêmes images, mêmes temps),
// jouée pendant que le jeu se télécharge. Quand le jeu a affiché la même image finale, ce calque est retiré.
// Le son est demandé dès l'arrivée sur la page, avec les réglages du jeu. Web Audio et non une balise audio : la copie
// hors ligne (sw.js) rend le fichier entier, ce que Safari refuse à une balise.
const sonIntro = (() => {
  try {
    const reglage = (cle, defaut) => { const v = localStorage.getItem(`flutter.${cle}`); return v === null ? defaut : JSON.parse(v); };
    const volume = Math.max(0, Math.min(1, reglage('reglage_volume_sons', 1)));
    if (!reglage('reglage_son', true) || !volume) return null;
    const ctx = new (window.AudioContext || window.webkitAudioContext)();
    const son = fetch('assets/assets/sounds/intro.flac')
      .then((r) => (r.ok ? r.arrayBuffer() : Promise.reject()))
      .then((octets) => new Promise((ok, non) => ctx.decodeAudioData(octets, ok, non)))
      .catch(() => null);
    return { ctx, volume, son };
  } catch { return null; }
})();

function introSnibaw() {
  const FIN = 3.2, S = 0.86, OX = 360 - 642 * S, OY = 560 - 632 * S, ENCRE = '#24112F', ROSE = '#CE3AA1';
  const cadre = document.getElementById('intro'), toile = cadre.querySelector('canvas'), g = toile.getContext('2d');
  const CALQUES = {
    top: [470, 416], bot: [522, 517], swoosh: [392, 652], star: [743, 381], s: [340, 771],
    n: [454, 796], i: [551, 768], b: [586, 772], a: [683, 797], w: [771, 796],
  };
  const img = {};
  for (const nom in CALQUES) {
    img[nom] = new Image();
    img[nom].src = `assets/assets/ui/intro/${nom}.webp`;
  }

  let debut = null, temps = 0, saute = false, finie = false, affiche = false, source = null, finir;
  const fin = new Promise((ok) => { finir = ok; });
  // Dialogue avec le jeu (lib/ui/web_intro_web.dart).
  const intro = (window.introEtat = {
    fin,
    pret: false, // Le jeu a fini de charger : un appui passe l'intro.
    relais() { affiche = true; retirer(); }, // Le jeu montre la même image : le calque peut partir.
  });
  function retirer() { if (finie && affiche) cadre.remove(); }

  const cl = (x) => Math.max(0, Math.min(1, x)), part = (t, de, duree) => cl((t - de) / duree);
  const sort = (x) => 1 - (1 - x) ** 3, rebond = (x) => 1 + 2.7 * (x - 1) ** 3 + 1.7 * (x - 1) ** 2;

  function calque(nom, { dx = 0, dy = 0, sx = 1, tour = 0, a = 1, ax = 0.5, ay = 0.5 }) {
    const i = img[nom];
    if (a <= 0 || sx <= 0 || !i.complete || !i.naturalWidth) return;
    const [x, y] = CALQUES[nom], px = x + i.naturalWidth * ax, py = y + i.naturalHeight * ay;
    g.save(); g.globalAlpha = cl(a); g.translate(px + dx, py + dy); g.rotate(tour); g.scale(sx, sx);
    g.drawImage(i, x - px, y - py); g.restore();
  }
  function logo(t) {
    const u = rebond(part(t, 0.05, 0.6)), v = rebond(part(t, 0.15, 0.6));
    calque('top', { dx: 520 * (1 - u), dy: -260 * (1 - u), tour: 0.5 * (1 - u), a: part(t, 0.05, 0.2) });
    calque('bot', { dx: -520 * (1 - v), dy: 260 * (1 - v), tour: 0.5 * (1 - v), a: part(t, 0.15, 0.2) });
    const w = sort(part(t, 0.48, 0.4));
    calque('swoosh', { dx: -190 * (1 - w), dy: 130 * (1 - w), sx: 0.3 + 0.7 * w, a: w, ax: 0, ay: 1 });
    const e = part(t, 0.9, 0.55), battement = 1 + 0.12 * Math.sin(part(t, 2.2, 0.6) * Math.PI);
    calque('star', { sx: (e > 0 ? rebond(e) : 0) * battement, tour: -3.14 * (1 - sort(e)), a: part(t, 0.9, 0.1) });
    ['s', 'n', 'i', 'b', 'a', 'w'].forEach((nom, i) => {
      const q = part(t, 1.18 + i * 0.09, 0.38);
      calque(nom, { dy: 40 * (1 - sort(q)), sx: q > 0 ? 0.4 + 0.6 * rebond(q) : 0, a: q * 3, ay: 1 });
    });
  }
  function etincelles(t, de, x, y, n, portee) {
    const u = part(t, de, 0.7);
    if (u <= 0 || u >= 1) return;
    g.fillStyle = ROSE;
    for (let i = 0; i < n; i++) {
      const angle = (i / n) * 6.283 + i * 1.7, r = sort(u) * portee * (0.6 + ((i * 37) % 10) / 22);
      const s = (1 - u) * (9 + (i % 3) * 4);
      g.save(); g.translate(x + Math.cos(angle) * r, y + Math.sin(angle) * r); g.rotate(angle);
      g.beginPath(); g.moveTo(0, -s);
      for (let k = 1; k <= 4; k++) {
        const a = (k * Math.PI) / 2, m = a - Math.PI / 4;
        g.quadraticCurveTo(Math.sin(m) * s * 0.18, -Math.cos(m) * s * 0.18, Math.sin(a) * s, -Math.cos(a) * s);
      }
      g.fill(); g.restore();
    }
  }
  function lien(t) {
    const u = sort(part(t, 1.95, 0.5));
    if (u <= 0) return;
    g.save(); g.globalAlpha = u * 0.85; g.textAlign = 'center';
    g.font = '700 38px IntroRoboto, system-ui, sans-serif';
    if ('letterSpacing' in g) g.letterSpacing = `${3 + 10 * (1 - u)}px`;
    g.fillStyle = ENCRE; g.fillText('snibaw.com', 360, 1050 + 18 * (1 - u));
    const w = 90 * sort(part(t, 2.1, 0.5));
    g.fillStyle = ROSE; g.fillRect(360 - w / 2, 1072, w, 4); g.restore();
  }

  function image(maintenant) {
    if (!cadre.isConnected) return;
    debut ??= maintenant;
    const t = (temps = saute ? FIN : Math.max(0, Math.min(FIN, (maintenant - debut) / 1000)));
    if (t >= FIN && !finie) { finie = true; finir(); retirer(); }
    if (!cadre.isConnected) return;
    const dpr = devicePixelRatio || 1, l = cadre.clientWidth, h = cadre.clientHeight;
    if (toile.width !== Math.round(l * dpr) || toile.height !== Math.round(h * dpr)) {
      toile.width = Math.round(l * dpr); toile.height = Math.round(h * dpr);
    }
    g.setTransform(dpr, 0, 0, dpr, 0, 0); g.clearRect(0, 0, l, h);
    const fit = Math.min(l / 720, h / 1280), haut = (h - 1280 * fit) / 2;
    g.save(); g.translate((l - 720 * fit) / 2, haut); g.scale(fit, fit);
    g.save(); g.translate(OX, OY); g.scale(S, S); logo(t); g.restore();
    etincelles(t, 0.55, 360, 540, 10, 300);
    etincelles(t, 0.95, OX + 817 * S, OY + 457 * S, 9, 150);
    lien(t);
    g.restore();
    // Le rond qui tourne, entre « Snibaw » et le lien, à la même place que dans le jeu.
    if (finie && !document.getElementById('message').textContent) {
      const a = (maintenant / 1000) * 5;
      g.strokeStyle = ROSE; g.lineWidth = 3;
      g.beginPath(); g.arc(l / 2, haut + 900 * fit, 11.5, a, a + 4.2); g.stroke();
    }
    requestAnimationFrame(image);
  }

  // Le son part à l'endroit où en est l'image. Le navigateur peut l'interdire tant que la page n'a pas été touchée.
  const joue = () => sonIntro.ctx.state === 'running';
  function lancerSon(tampon) {
    if (!tampon || source || saute || finie || !joue() || temps >= tampon.duration) return;
    const gain = sonIntro.ctx.createGain();
    gain.gain.value = sonIntro.volume;
    gain.connect(sonIntro.ctx.destination);
    source = sonIntro.ctx.createBufferSource();
    source.buffer = tampon;
    source.connect(gain);
    source.onended = () => sonIntro.ctx.close().catch(() => {});
    source.start(0, temps);
  }

  cadre.addEventListener('pointerup', () => {
    if (finie) return;
    // Son interdit jusqu'ici : ce premier appui le fait partir, il ne passe pas encore l'intro.
    if (sonIntro && !source && !joue()) {
      sonIntro.ctx.resume().then(() => sonIntro.son.then(lancerSon)).catch(() => {});
      return;
    }
    if (!intro.pret) return;
    saute = true;
    source?.stop();
  });

  // Image et son partent ensemble : on attend que le son soit prêt, sans dépasser une seconde.
  const patiente = (ms) => new Promise((ok) => setTimeout(ok, ms));
  const pret = sonIntro
    ? Promise.race([Promise.all([sonIntro.son, Promise.race([sonIntro.ctx.resume(), patiente(200)])]), patiente(1000)])
    : Promise.resolve();
  pret.catch(() => {}).then(() => {
    requestAnimationFrame(image);
    // Arrivé en retard, il prend l'intro en route.
    sonIntro?.son.then(lancerSon);
  });
}
