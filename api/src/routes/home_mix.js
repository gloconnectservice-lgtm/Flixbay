import * as tmdb from '../services/tmdb.js';
import { getSources, cached } from '../db.js';
import { CONNECTORS } from '../sources/connectors.js';
import { browseKind } from '../sources/search.js';
import { withTimeout } from '../sources/safe.js';
import { loadAll as loadYoutube } from './youtube_feed.js';

// Accueil « mélange » : bandeau défilant + rangées YouTube, musique (Jamendo), radios et TV.
// Les fiches TMDB du bandeau sont des informations, pas des contenus lisibles.
// Mémorisé 30 minutes : l'application se réactualise au même rythme.
const TTL = 30 * 60;
const val = (r) => (r.status === 'fulfilled' && Array.isArray(r.value) ? r.value : []);

// Mélange léger pour que les rangées changent à chaque actualisation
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

async function musicHits() {
  const src = (await getSources().find({ enabled: true, type: 'jamendo' }).limit(1).toArray())[0] || {
    name: 'Jamendo', type: 'jamendo', value: '', license: ''
  };
  return CONNECTORS.jamendo.search(src, '');
}

const radioTv = (kind) => async () => {
  const r = await cached(`browse:v1:${kind}:`, 300, () => browseKind([kind], ''));
  return r.hits || [];
};

async function buildMix(eco) {
  const [tm, yt, mu, ra, tv] = await Promise.allSettled([
    withTimeout(tmdb.bannerOf('/trending/all/day', eco), 8000),
    withTimeout(cached('ytfeed:v1', 30 * 60, loadYoutube), 25000),
    withTimeout(musicHits(), 9000),
    withTimeout(radioTv('radio')(), 12000),
    withTimeout(radioTv('tv')(), 12000)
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
  return { generatedAt: new Date().toISOString(), banner, youtube, music, radio, tv: tvItems };
}

export default async function homeMix(app) {
  // /api/home/mix   (?refresh=1 force le rechargement)
  app.get('/api/home/mix', async (req, reply) => {
    reply.header('Cache-Control', 'no-store');
    const eco = req.query.eco === '1';
    return cached(`homemix:v1:${eco}`, TTL, () => buildMix(eco), req.query.refresh === '1');
  });
}
