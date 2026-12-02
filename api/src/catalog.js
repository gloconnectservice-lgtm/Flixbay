import * as tmdb from '../services/tmdb.js';
import * as ani from '../services/anilist.js';
import { cached } from '../db.js';

const H = 3600;

export default async function routes(app) {
  // ?eco=1 active le mode éco-data (petites images)
  const eco = (req) => req.query.eco === '1';

  app.get('/health', async () => ({ ok: true }));

  // Accueil : tendances films, séries, mangas
  app.get('/api/home', async (req) => {
    const e = eco(req);
    const [movies, series, manga] = await Promise.all([
      cached(`home:movie:${e}`, 6 * H, () => tmdb.trending('movie', e)),
      cached(`home:tv:${e}`, 6 * H, () => tmdb.trending('tv', e)),
      cached('home:manga', 6 * H, () => ani.trendingManga())
    ]);
    return { movies, series, manga };
  });

  // Recherche unifiée
  app.get('/api/search', {
    schema: { querystring: { type: 'object', required: ['q'], properties: { q: { type: 'string', minLength: 2, maxLength: 80 } } } }
  }, async (req) => {
    const q = req.query.q.trim().toLowerCase();
    const e = eco(req);
    const [video, manga] = await Promise.all([
      cached(`s:v:${e}:${q}`, 12 * H, () => tmdb.search(q, e)),
      cached(`s:m:${q}`, 12 * H, () => ani.searchManga(q))
    ]);
    return { results: [...video, ...manga] };
  });

  // Fiche détail : id = tmdb:movie:123 | tmdb:tv:456 | anilist:789
  app.get('/api/title/:id', async (req, reply) => {
    const parts = req.params.id.split(':');
    const e = eco(req);
    if (parts[0] === 'tmdb' && ['movie', 'tv'].includes(parts[1]) && /^\d+$/.test(parts[2])) {
      return cached(`d:${req.params.id}:${e}`, 24 * H, () => tmdb.detail(parts[1], parts[2], e));
    }
    if (parts[0] === 'anilist' && /^\d+$/.test(parts[1])) {
      return cached(`d:${req.params.id}`, 24 * H, () => ani.mangaDetail(parts[1]));
    }
    return reply.code(400).send({ error: 'id invalide' });
  });

  // Calendrier des sorties
  app.get('/api/calendar', async () => ({
    anime: await cached('calendar:anime', H, () => ani.airingSchedule())
  }));
}
