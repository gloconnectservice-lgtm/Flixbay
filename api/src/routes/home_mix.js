import * as tmdb from '../services/tmdb.js';
import { getSources, cached } from '../db.js';
import { CONNECTORS } from '../sources/connectors.js';
import { finalize } from '../sources/search.js';
import { withTimeout } from '../sources/safe.js';
import { loadAll as loadYoutube } from './youtube_feed.js';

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

// --- Musique libre (Jamendo)
async function musicHits() {
  const src = (await getSources().find({ enabled: true, type: 'jamendo' }).limit(1).toArray())[0] || {
    name: 'Jamendo', type: 'jamendo', value: '', license: ''
  };
  return CONNECTORS.jamendo.search(src, '');
}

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
  const [tm, yt, mu, ra, tv] = await Promise.allSettled([
    withTimeout(tmdb.bannerOf('/trending/all/day', eco), 8000),
    peekYoutube(),
    withTimeout(musicHits(), 9000),
    withTimeout(liveHits('radio', 'radio'), 10000),
    withTimeout(liveHits('live_tv', 'tv'), 10000)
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
  const music = shuffle(val(mu)).slice(0, 12).filter((h) => h.streamUrl).map((h) => ({
    kind: 'music', id: `m:${h.ref}`, title: h.title, subtitle: h.note || 'Musique libre',
    image: h.poster || null, ref: h.streamUrl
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
  if (!banner.length && !youtube.length && !music.length && !radio.length && !tvItems.length) {
    throw new Error('Aucune source disponible');
  }
  const complete = youtube.length > 0 && (radio.length > 0 || tvItems.length > 0);
  return {
    complete,
    data: { generatedAt: new Date().toISOString(), banner, youtube, music, radio, tv: tvItems }
  };
}

const mem = new Map(); // clé -> { at, complete, data }
const inflight = new Map(); // clé -> promesse en cours

async function getMix(eco, force) {
  const key = `mix:${eco}`;
  const m = mem.get(key);
  if (!force && m && Date.now() - m.at < (m.complete ? FULL_TTL : PARTIAL_TTL)) return m.data;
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
    return getMix(req.query.eco === '1', req.query.refresh === '1');
  });
}
