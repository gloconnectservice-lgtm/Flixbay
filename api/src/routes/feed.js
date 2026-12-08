import * as tmdb from '../services/tmdb.js';
import * as ani from '../services/anilist.js';
import * as archive from '../services/archive.js';
import { cached } from '../db.js';

// Durée pendant laquelle un contenu garde la pastille « Nouveau » (jours)
const NEW_DAYS = Number(process.env.NEW_BADGE_DAYS) || 30;
const TTL = 10 * 60; // 10 minutes

const isNew = (date) => {
  const t = Date.parse(date);
  if (!Number.isFinite(t)) return false;
  const age = Date.now() - t;
  return age >= -7 * 86400000 && age <= NEW_DAYS * 86400000;
};
const withNew = (it) => ({ ...it, isNew: isNew(it.date) });

// Registre des sections du fil. Ajouter un nouveau type de contenu = ajouter UNE ligne ici.
const rnd = (n) => 1 + Math.floor(Math.random() * n);
const SECTIONS = [
  { key: 'tendances', title: 'Tendances du jour', load: (eco, p) => tmdb.listOf('/trending/all/day', null, eco, p) },
  { key: 'films', title: 'Nouveaux films', load: (eco, p) => tmdb.listOf('/movie/now_playing', 'movie', eco, p) },
  { key: 'series', title: 'Séries à l’affiche', load: (eco, p) => tmdb.listOf('/tv/airing_today', 'tv', eco, p) },
  { key: 'mangas', title: 'Nouveaux mangas', load: (eco, p) => ani.newManga(p) },
  {
    key: 'decouvrir',
    title: 'À découvrir',
    load: (eco, p) =>
      tmdb.listOf('/discover/movie', 'movie', eco, p > 1 ? p : rnd(5), { sort_by: 'popularity.desc', include_adult: 'false' })
  }
];

async function buildFeed(eco) {
  const results = await Promise.allSettled(SECTIONS.map((s) => s.load(eco, 1)));
  const sections = [];
  results.forEach((r, i) => {
    if (r.status === 'fulfilled' && r.value.length) {
      sections.push({ key: SECTIONS[i].key, title: SECTIONS[i].title, items: r.value.map(withNew) });
    }
  });
  if (!sections.length) throw new Error('Aucune source disponible');
  return { sections, generatedAt: new Date().toISOString(), newDays: NEW_DAYS };
}

export default async function feed(app) {
  // Fil d'accueil. ?refresh=1 force un rechargement (tirer pour actualiser).
  app.get('/api/feed', async (req, reply) => {
    reply.header('Cache-Control', 'no-store');
    const eco = req.query.eco === '1';
    return cached(`feed:v1:${eco}`, TTL, () => buildFeed(eco), req.query.refresh === '1');
  });

  // Une section avec pagination : /api/feed/films?page=2
  app.get('/api/feed/:key', async (req, reply) => {
    const s = SECTIONS.find((x) => x.key === req.params.key);
    if (!s) return reply.code(404).send({ error: 'Section inconnue' });
    const page = Math.min(Math.max(parseInt(req.query.page, 10) || 1, 1), 20);
    const eco = req.query.eco === '1';
    const items = await cached(`feed:${s.key}:${page}:${eco}`, TTL, () => s.load(eco, page));
    return { key: s.key, title: s.title, page, items: items.map(withNew) };
  });

  // Sélections de l'onglet « Gratuits »
  app.get('/api/free/home', async () => cached('free:home:v1', 6 * 3600, () => archive.freeHome()));
}
