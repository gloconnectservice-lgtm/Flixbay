import { cached } from '../db.js';
import { safeFetchText, httpError } from '../sources/safe.js';

// Fil Dailymotion « façon TikTok » : liste de vidéos qui peuvent être lues dans une autre appli.
// API publique de Dailymotion (sans clé). Chaque page est gardée 10 minutes.
const FIELDS = 'id,title,thumbnail_360_url,owner.screenname,duration,allow_embed,explicit';
const isHttps = (u) => typeof u === 'string' && u.startsWith('https://');
const norm = (s) => String(s || '').toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, '');

async function fetchPage(page, lang, q) {
  // 1re tentative : vidéos courtes en tendance ; 2e tentative (si Dailymotion refuse un réglage) : les plus récentes.
  const attempts = [
    { sort: 'trending', shorter_than: '5' },
    { sort: 'recent' }
  ];
  let lastError;
  for (const extra of attempts) {
    try {
      const u = new URL('https://api.dailymotion.com/videos');
      u.searchParams.set('fields', FIELDS);
      u.searchParams.set('limit', '12');
      u.searchParams.set('page', String(page));
      u.searchParams.set('languages', lang);
      if (q) u.searchParams.set('search', q);
      for (const [k, v] of Object.entries(extra)) u.searchParams.set(k, v);
      const j = JSON.parse(await safeFetchText(u.toString(), { timeoutMs: 6000, maxBytes: 1_000_000 }));
      const items = (j.list || [])
        .filter((v) => /^[a-z0-9]+$/i.test(String(v?.id || '')) && v.title && v.allow_embed !== false && v.explicit !== true)
        .map((v) => ({
          id: v.id,
          title: String(v.title).slice(0, 200),
          channel: String(v['owner.screenname'] || 'Dailymotion').slice(0, 60),
          poster: isHttps(v.thumbnail_360_url) ? v.thumbnail_360_url : null
        }));
      if (items.length) return { page, hasMore: j.has_more !== false, items };
    } catch (e) {
      lastError = e;
    }
  }
  if (lastError) throw httpError(502, 'Dailymotion ne répond pas pour le moment');
  return { page, hasMore: false, items: [] };
}

export { fetchPage };

export default async function dailymotionFeed(app) {
  // /api/dm/feed?page=1&lang=fr&q=musique
  app.get('/api/dm/feed', { config: { rateLimit: { max: 60, timeWindow: '1 minute' } } }, async (req) => {
    const page = Math.min(Math.max(parseInt(req.query.page, 10) || 1, 1), 30);
    const lang = /^[a-z]{2,3}$/i.test(String(req.query.lang || '')) ? String(req.query.lang).toLowerCase() : 'fr';
    const q = String(req.query.q || '').trim().slice(0, 60);
    return cached(`dmfeed:${lang}:${page}:${norm(q)}`, 600, () => fetchPage(page, lang, q));
  });
}
