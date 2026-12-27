import { getSettings } from './db.js';

// Budget mensuel du trafic réseau consommé par l'ANALYSE DES CHAÎNES :
// flux YouTube, playlists TV (iptv-org) et recherche de radios.
// Chaque téléchargement est compté (taille du texte reçu, donc une estimation un peu haute).
// Quand le budget du mois est atteint, plus aucune analyse n'est lancée : l'appli continue de
// fonctionner avec les dernières données mémorisées, et le compteur repart à zéro le mois suivant.
// Réglage : variable Render TRAFFIC_LIMIT_MB (1200 par défaut, soit 1,2 Go : sous 1,5 Go).
const LIMIT = Math.max(50, Number(process.env.TRAFFIC_LIMIT_MB) || 1200) * 1024 * 1024;
const MB = 1024 * 1024;

const month = () => new Date().toISOString().slice(0, 7);
let loaded = ''; // mois chargé en mémoire
let used = 0;
let by = {};
let pending = {}; // pas encore écrit dans Mongo : { youtube: octets, tv: octets, radio: octets }
let pendingMonth = '';
let timer = null;

async function load() {
  const m = month();
  if (loaded === m) return;
  const doc = await getSettings().findOne({ _id: `traffic:${m}` }).catch(() => null);
  loaded = m;
  used = doc?.bytes || 0;
  by = { ...(doc?.by || {}) };
}

async function flush() {
  timer = null;
  const p = pending;
  const m = pendingMonth;
  pending = {};
  const total = Object.values(p).reduce((a, b) => a + b, 0);
  if (!total) return;
  const inc = { bytes: total };
  for (const [k, v] of Object.entries(p)) inc[`by.${k}`] = v;
  try {
    await getSettings().updateOne({ _id: `traffic:${m}` }, { $inc: inc }, { upsert: true });
  } catch {
    // échec d'écriture : on remet les octets en attente pour la prochaine tentative
    for (const [k, v] of Object.entries(p)) pending[k] = (pending[k] || 0) + v;
    pendingMonth = m;
  }
}

/** À appeler AVANT un téléchargement d'analyse : refuse si le budget du mois est épuisé. */
export async function guard(label) {
  await load();
  if (used >= LIMIT) throw new Error(`Budget de trafic mensuel atteint (${label}) : analyse suspendue jusqu'au mois prochain`);
}

/** À appeler APRÈS un téléchargement : ajoute les octets reçus au compteur du mois. */
export function spend(label, bytes) {
  const n = Math.max(0, Math.round(Number(bytes) || 0));
  if (!n) return;
  const m = month();
  if (loaded !== m) {
    // changement de mois : on repart de zéro (le compteur précédent reste enregistré)
    loaded = m;
    used = 0;
    by = {};
  }
  used += n;
  by[label] = (by[label] || 0) + n;
  if (pendingMonth && pendingMonth !== m) flush();
  pendingMonth = m;
  pending[label] = (pending[label] || 0) + n;
  if (!timer) timer = setTimeout(flush, 5000).unref?.() || timer;
}

export async function trafficStatus() {
  await load();
  const mb = (n) => Math.round((n / MB) * 10) / 10;
  return {
    month: loaded,
    usedMB: mb(used),
    limitMB: mb(LIMIT),
    percent: Math.min(100, Math.round((used / LIMIT) * 100)),
    paused: used >= LIMIT,
    byMB: Object.fromEntries(Object.entries(by).map(([k, v]) => [k, mb(v)]))
  };
}
