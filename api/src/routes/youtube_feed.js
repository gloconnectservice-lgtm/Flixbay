import { getSources, cached } from '../db.js';
import { ytLatest } from '../sources/connectors.js';
import { withTimeout } from '../sources/safe.js';

// Fil YouTube de l'accueil : les dernières vidéos de toutes les chaînes YouTube activées.
// Aucune recherche YouTube n'est utilisée : seulement le flux public (gratuit) ou, avec
// YOUTUBE_API_KEY, la liste des vidéos de chaque chaîne (1 point de quota par chaîne,
// mémorisée 30 minutes). Le fil est donc sans limite de recherche pour les utilisateurs.
const TTL = 30 * 60;
const PAGE = 20;
const PER_CHANNEL = 8;
const time = (d) => Date.parse(d) || 0;

export async function loadAll() {
  const sources = await getSources().find({ enabled: true, type: 'youtube' }).toArray();
  const lists = [];
  for (let i = 0; i < sources.length; i += 10) {
    const batch = sources.slice(i, i + 10);
    const res = await Promise.allSettled(batch.map(async (s) => ({ s, items: await withTimeout(ytLatest(s.value), 7000) })));
    for (const r of res) {
      if (r.status !== 'fulfilled' || !r.value.items.length) continue;
      // Nom de source « YouTube • Catégorie • Chaîne » ; sinon catégorie « Autres »
      const parts = String(r.value.s.name || '').split(' • ');
      const videos = [...r.value.items].sort((a, b) => time(b.date) - time(a.date)).slice(0, PER_CHANNEL);
      lists.push({
        cat: parts.length >= 3 ? parts[1] : 'Autres',
        channel: parts[parts.length - 1] || 'YouTube',
        newest: time(videos[0]?.date),
        videos
      });
    }
  }
  // Mélange « à la YouTube » : une vidéo de chaque chaîne, puis la suivante de chaque chaîne…
  lists.sort((a, b) => b.newest - a.newest);
  const out = [];
  const seen = new Set();
  for (let r = 0; r < PER_CHANNEL; r++) {
    for (const l of lists) {
      const v = l.videos[r];
      if (!v || seen.has(v.id)) continue;
      seen.add(v.id);
      out.push({ id: v.id, title: v.title, channel: l.channel, cat: l.cat, poster: v.poster || null, date: v.date });
    }
  }
  if (!out.length) throw new Error('Aucune chaîne disponible');
  return out;
}

export default async function youtubeFeed(app) {
  // /api/yt/feed?page=1&cat=Cinéma   (?refresh=1 force le rechargement)
  app.get('/api/yt/feed', async (req, reply) => {
    reply.header('Cache-Control', 'no-store');
    const all = await cached('ytfeed:v1', TTL, loadAll, req.query.refresh === '1');
    const cat = String(req.query.cat || '');
    const list = cat ? all.filter((v) => v.cat === cat) : all;
    const page = Math.min(Math.max(parseInt(req.query.page, 10) || 1, 1), 40);
    return {
      cats: [...new Set(all.map((v) => v.cat))],
      page,
      hasMore: page * PAGE < list.length,
      items: list.slice((page - 1) * PAGE, page * PAGE)
    };
  });
}
