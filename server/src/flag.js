/// Le fanion d'équipage. Deux formes dans la colonne crews.flag : l'ancien assemblage [forme, symbole, fond, devant],
/// ou un dessin { d, by } : d, le dessin en base64 (format dans lib/game/flag_painter.dart), by, qui l'a dessiné.

/// Mêmes valeurs que flagInks, flagBrushes et flagMaxBytes dans lib/game/flag_painter.dart.
const INKS = ['#FFFDF7', '#26323F', '#9AA5AD', '#D33A2F', '#FF7A59', '#FFD166', '#3DAA5C', '#20C3B5', '#2F7BF0', '#1C3A70', '#7B4FC9', '#E84A8A', '#F4C7A1', '#8B5A34'];
const BRUSHES = [3, 7, 14, 30];
const MAX_TEXT = 8000;

export const isDrawing = (f) => typeof f === 'string' && f.length > 0 && f.length <= MAX_TEXT && /^[A-Za-z0-9+/]+={0,2}$/.test(f);

/// Ce que le jeu reçoit de la colonne : la liste, ou le dessin seul.
export function flagOf(stored) {
  if (!stored) return null;
  const f = JSON.parse(stored);
  return Array.isArray(f) ? f : f.d;
}

/// Un numéro qui ne change qu'avec le contenu (FNV-1a).
export function flagHash(text) {
  let h = 0x811c9dc5;
  for (let i = 0; i < text.length; i++) h = Math.imul(h ^ text.charCodeAt(i), 0x01000193);
  return h >>> 0;
}

/// Le dessin en image, pour le voir depuis un signalement. Seuls des nombres du dessin entrent dans le texte.
export function flagSvg(drawing) {
  const b = Uint8Array.from(atob(drawing), (c) => c.charCodeAt(0));
  let out = '';
  for (let i = 0; i + 4 <= b.length;) {
    const n = b[i + 2] + (b[i + 3] << 8), end = i + 4 + 2 * n;
    if (end > b.length) break;
    if (n > 0) {
      let d = `M${b[i + 4]} ${b[i + 5]}`;
      for (let j = i + 4; j < end; j += 2) d += `L${b[j]} ${b[j + 1]}`;
      out += `<path d="${d}" stroke="${INKS[b[i] % INKS.length]}" stroke-width="${BRUSHES[b[i + 1] % BRUSHES.length]}"/>`;
    }
    i = end;
  }
  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 240 160" width="720" height="480" fill="none" stroke-linecap="round" stroke-linejoin="round"><rect width="240" height="160" fill="${INKS[0]}"/>${out}</svg>`;
}
