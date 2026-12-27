import { planOfRequest, allows } from '../entitlements.js';
import * as tmdb from '../services/tmdb.js';
import { getSources, cached } from '../db.js';
import { CONNECTORS } from '../sources/connectors.js';
import { finalize } from '../sources/search.js';
import { withTimeout } from '../sources/safe.js';
import { loadAll as loadYoutube } from './youtube_feed.js';
import { fetchPage as musicPage } from './music_feed.js';
import { fetchPage as filmsPage } from './peertube_feed.js';

// Accueil « mélange » : bandeau défilant + rangées YouTube, musique (Jamendo), radios et TV.
// Les fiches TMDB du bandeau sont des informations, pas des contenus lisibles.
//
// Conçu pour ne jamais bloquer : le fil YouTube (lent à construire) est préparé en arrière-plan
// et lu s'il est prêt ; un résultat incomplet n'est mémorisé que 30 secondes ; une seule
// construction à la fois (plusieurs appels simultanés partagent la même).
const FULL_TTL = 30 * 60 * 1000; // résultat complet : 30 minutes
const PARTIAL_TTL = 30 * 1000; // résultat incomplet : on réessaie vite
const YT_KEY = 'ytfeed:v1';
const YT_TTL = 30 * 60;

const val = (r) => (r.status === 'fulfilled' && Array.isArray(r.value) ? r.value : []);

const shuffle = (a) => {
  const x = [...a];
  for (let i = x.length - 1; i > 0; i--) {
    const j = Math.floor(Math.random() * (i + 1));
    [x[i], x[j]] = [x[j], x[i]];
  }
  return x;
};

// Alterne les listes (tmdb, youtube, musique...) pour un bandeau varié
function interleave(lists, max) {
  const out = [];
  for (let i = 0; out.length < max; i++) {
    let added = false;
    for (const l of lists) {
      if (l[i] && out.length < max) {
        out.push(l[i]);
        added = true;
      }
    }
    if (!added) break;
  }
  return out;
}

// --- YouTube : lecture du fil s'il est prêt (même frais ou ancien), préparation en arrière-plan sinon
let ytWarming = false;
function warmYoutube() {
  if (ytWarming) return;
  ytWarming = true;
  cached(YT_KEY, YT_TTL, loadYoutube)
    .catch(() => {})
    .finally(() => {
      ytWarming = false;
    });
}
const peekYoutube = async () => {
  try {
    // Le « fetcher » échoue exprès : on récupère le cache s'il existe, sans rien reconstruire ici.
    return await cached(YT_KEY, YT_TTL, () => {
      throw new Error('pas encore prêt');
    });
  } catch {
    return [];
  }
};

// --- Musique libre (Jamendo) : 24 titres d'une page au hasard (même mémoire que la section Musique)
async function musicHits() {
  const page = 1 + Math.floor(Math.random() * 4);
  const r = await cached(`musicfeed::${page}:`, 600, () => musicPage(page, '', ''));
  return r.items;
}

// --- Films PeerTube : on lit la liste si elle est prête, sinon on la prépare en arrière-plan
const PT_KEY = 'ptfeed:fr:1';
const PT_TTL = 900;
let ptWarming = false;
function warmPeertube() {
  if (ptWarming) return;
  ptWarming = true;
  cached(PT_KEY, PT_TTL, () => filmsPage(1, 'fr'))
    .catch(() => {})
    .finally(() => {
      ptWarming = false;
    });
}
const peekPeertube = async () => {
  try {
    const r = await cached(PT_KEY, PT_TTL, () => {
      throw new Error('pas encore prêt');
    });
    return r.items || [];
  } catch {
    return [];
  }
};

// --- Radios et TV en direct : seulement les sources de ce type (quelques-unes, au hasard)
async function liveHits(type, kind) {
  const all = await getSources().find({ enabled: true, type }).toArray();
  const picks = shuffle(all).slice(0, 4);
  const res = await Promise.allSettled(
    picks.map((s) =>
      withTimeout(CONNECTORS[type].search(s, ''), 8000).then((l) =>
        l.map((h) => finalize(s, h)).filter((h) => h.kind === kind)
      )
    )
  );
  return res.flatMap((r) => (r.status === 'fulfilled' ? r.value : []));
}

async function buildMix(eco) {
  warmYoutube();
  warmPeertube();
  const [tm, yt, mu, ra, tv, pt] = await Promise.allSettled([
    // Mémorisé 3 h : avant, TMDB était rappelé à chaque reconstruction de l'accueil
    withTimeout(cached(`tmdbbanner:${eco}`, 3 * 3600, () => tmdb.bannerOf('/trending/all/day', eco)), 8000),
    peekYoutube(),
    withTimeout(musicHits(), 9000),
    withTimeout(liveHits('radio', 'radio'), 10000),
    withTimeout(liveHits('live_tv', 'tv'), 10000),
    peekPeertube()
  ]);

  const tmdbItems = val(tm).map((m) => ({
    kind: 'tmdb', id: m.id, title: m.title,
    subtitle: `Fiche • ${m.type === 'tv' ? 'Série' : 'Film'}${m.year ? ' ' + m.year : ''}`,
    image: m.image, ref: m.id
  }));
  const youtube = shuffle(val(yt)).slice(0, 14).map((v) => ({
    kind: 'youtube', id: v.id, title: v.title, subtitle: v.channel || 'YouTube',
    image: v.poster || `https://i.ytimg.com/vi/${v.id}/hqdefault.jpg`, ref: v.id
  }));
  const music = shuffle(val(mu)).slice(0, 18).filter((t) => t.audio).map((t) => ({
    kind: 'music', id: `m:${t.id}`, title: `${t.title} — ${t.artist}`.slice(0, 120), subtitle: t.license || 'Musique libre',
    image: t.image || null, ref: t.audio
  }));
  // Films PeerTube (catégorie « Films » seulement) : un toucher lance la lecture dans l'appli
  const peertube = shuffle(val(pt)).slice(0, 12).filter((f) => f.stream).map((f) => ({
    kind: 'pt', id: `pt:${f.id}`, title: f.title, subtitle: `${f.channel} · ${f.minutes} min`,
    image: f.poster || null, ref: f.stream
  }));
  const radio = shuffle(val(ra)).slice(0, 12).filter((h) => h.streamUrl).map((h) => ({
    kind: 'radio', id: h.id, title: h.title, subtitle: h.note || 'En direct', image: h.poster || null, ref: h.streamUrl
  }));
  const tvItems = shuffle(val(tv)).slice(0, 12).filter((h) => h.streamUrl).map((h) => ({
    kind: 'tv', id: h.id, title: h.title, subtitle: 'En direct', image: h.poster || null, ref: h.streamUrl
  }));

  const banner = interleave(
    [tmdbItems, youtube, music].map((l) => l.filter((x) => x.image)),
    12
  );
  if (!banner.length && !youtube.length && !music.length && !radio.length && !tvItems.length && !peertube.length) {
    throw new Error('Aucune source disponible');
  }
  const complete = youtube.length > 0 && (radio.length > 0 || tvItems.length > 0);
  return {
    complete,
    data: { generatedAt: new Date().toISOString(), banner, youtube, music, radio, tv: tvItems, peertube }
  };
}

const mem = new Map(); // clé -> { at, complete, data }
const inflight = new Map(); // clé -> promesse en cours

async function getMix(eco, force) {
  const key = `mix:${eco}`;
  const m = mem.get(key);
  const age = m ? Date.now() - m.at : Infinity;
  // Rechargement forcé ignoré si l'accueil complet a moins de 5 minutes
  const keep = !force || (m?.complete && age < 5 * 60 * 1000);
  if (m && keep && age < (m.complete ? FULL_TTL : PARTIAL_TTL)) return m.data;
  if (inflight.has(key)) return inflight.get(key);
  const p = buildMix(eco)
    .then((r) => {
      mem.set(key, { at: Date.now(), complete: r.complete, data: r.data });
      return r.data;
    })
    .catch((e) => {
      if (m) return m.data; // en cas d'échec, on garde la dernière version
      throw e;
    })
    .finally(() => inflight.delete(key));
  inflight.set(key, p);
  return p;
}

export default async function homeMix(app) {
  // /api/home/mix   (?refresh=1 force le rechargement)
  app.get('/api/home/mix', async (req, reply) => {
    reply.header('Cache-Control', 'no-store');
    const data = await getMix(req.query.eco === '1', req.query.refresh === '1');
    // Les liens de lecture des radios (Standard) et chaînes TV (Premium) ne sont donnés qu'aux comptes qui y ont droit
    const plan = await planOfRequest(req);
    const strip = (items, need) => (allows(plan, need) ? items : items.map((i) => ({ ...i, ref: null })));
    return { ...data, radio: strip(data.radio || [], 'standard'), tv: strip(data.tv || [], 'premium') };
  });
}
