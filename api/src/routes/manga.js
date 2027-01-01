import { cached, getSettings } from '../db.js';
import { requireAdmin } from '../auth.js';

// Unique point de sortie vers MangaDex : 4 requêtes par seconde au plus.
const API = 'https://api.mangadex.org';
const UA = { 'User-Agent': `FlixBay/1.0 (${process.env.MAIL_SENDER || 'contact'})` };
let next = 0;

async function get(url, tries = 3) {
  const wait = Math.max(0, next - Date.now());
  next = Date.now() + wait + 250;
  await new Promise((r) => setTimeout(r, wait));
  const res = await fetch(url, { headers: UA });
  if ((res.status === 429 || res.status === 451) && tries > 1) {
    next = Date.now() + 1000 * (Number(res.headers.get('retry-after')) || 5);
    return get(url, tries - 1);
  }
  if (!res.ok) throw new Error(`MangaDex ${res.status}`);
  return res;
}
const json = async (path) => (await get(API + path)).json();
// Ouverture manuelle, ou automatique à la date « openAt » fixée au lancement
const isOpen = async () => {
  const s = await getSettings().findOne({ _id: 'manga' });
  return Boolean(s?.open || (s?.openAt && Date.now() >= new Date(s.openAt).getTime()));
};
const card = (m) => ({
  id: m.id,
  title: m.attributes.title.fr || m.attributes.title.en || Object.values(m.attributes.title)[0],
  cover: m.relationships.find((r) => r.type === 'cover_art')?.attributes?.fileName || ''
});

export default async function manga(app) {
  // Fermé au public tant que l'administrateur n'a pas ouvert la rubrique
  const gate = async (req, reply) => { if (!(await isOpen())) return requireAdmin(req, reply); };

  app.get('/api/manga-open', async () => ({ open: await isOpen() }));
  app.post('/api/admin/manga-open', { preHandler: requireAdmin }, async (req) => {
    await getSettings().updateOne({ _id: 'manga' }, { $set: { open: req.body?.open === true } }, { upsert: true });
    return { open: await isOpen() };
  });

  app.get('/api/manga', { preHandler: gate }, async (req) => {
    const title = String(req.query.title || '').trim().slice(0, 80);
    const query = title ? `title=${encodeURIComponent(title)}` : 'order[followedCount]=desc';
    return { items: await cached(`md:list:${title}`, title ? 600 : 3600, async () =>
      (await json(`/manga?${query}&limit=30&contentRating[]=safe&includes[]=cover_art&availableTranslatedLanguage[]=fr`)).data.map(card)) };
  });

  app.get('/api/manga/:id/chapters', { preHandler: gate }, async (req) => {
    const id = encodeURIComponent(req.params.id);
    return { items: await cached(`md:ch:${id}`, 300, async () =>
      (await json(`/manga/${id}/feed?translatedLanguage[]=fr&order[chapter]=asc&limit=100`)).data.map((c) => ({
        id: c.id, number: c.attributes.chapter || '?', external: c.attributes.externalUrl || null
      }))) };
  });

  app.get('/api/chapter/:id/pages', { preHandler: gate }, async (req) => {
    const h = await json(`/at-home/server/${encodeURIComponent(req.params.id)}`);
    const urls = (dir, files) => files.map((f) => `${h.baseUrl}/${dir}/${h.chapter.hash}/${f}`);
    return { light: urls('data-saver', h.chapter.dataSaver), full: urls('data', h.chapter.data) };
  });

  app.get('/api/cover/:id/:file', async (req, reply) => {
    const path = `${encodeURIComponent(req.params.id)}/${encodeURIComponent(req.params.file)}.256.jpg`;
    const res = await get(`https://uploads.mangadex.org/covers/${path}`);
    reply.header('content-type', 'image/jpeg').header('cache-control', 'public, max-age=86400');
    return reply.send(Buffer.from(await res.arrayBuffer()));
  });
}
