import { cached } from '../db.js';
import { safeFetchText, httpError } from '../sources/safe.js';
import { playable } from '../sources/peertube.js';

// Fil PeerTube : seulement des films (catégorie « Films » de PeerTube, 25 minutes au moins).
// Les vidéos de comédie, de divertissement, etc. ne passent pas. Lecture dans l'appli (HLS ou MP4)
// et fichier MP4 à télécharger quand l'instance en propose un. API publique, sans clé.
const FILMS = 2; // catégorie PeerTube « Films »
const isHttps = (u) => typeof u === 'string' && u.startsWith('https://');
const PAGE = 10;

async function fetchPage(page, lang) {
  const attempts = [{}, { search: 'film' }]; // certains index refusent une recherche vide
  let raw = null;
  let lastError;
  for (const extra of attempts) {
    try {
      const u = new URL('https://sepiasearch.org/api/v1/search/videos');
      u.searchParams.set('categoryOneOf', String(FILMS));
      u.searchParams.set('durationMin', '1500');
      u.searchParams.set('nsfw', 'false');
      u.searchParams.set('isLive', 'false');
      u.searchParams.set('sort', '-publishedAt');
      u.searchParams.set('count', '16');
      u.searchParams.set('start', String((page - 1) * 16));
      if (lang) u.searchParams.append('languageOneOf', lang);
      for (const [k, v] of Object.entries(extra)) u.searchParams.set(k, v);
      const j = JSON.parse(await safeFetchText(u.toString(), { timeoutMs: 6000, maxBytes: 1_500_000 }));
      if (Array.isArray(j.data) && j.data.length) {
        raw = j.data;
        break;
      }
      raw = [];
    } catch (e) {
      lastError = e;
    }
  }
  if (raw === null) throw httpError(502, lastError ? 'PeerTube ne répond pas pour le moment' : 'Aucune vidéo');
  const films = raw.filter((v) => v?.uuid && isHttps(v.url) && (v.category?.id === undefined || v.category.id === FILMS));
  const links = await Promise.all(films.map(playable));
  const items = [];
  films.forEach((v, i) => {
    const p = links[i];
    if (!p) return;
    items.push({
      id: v.uuid,
      title: String(v.name || '').slice(0, 200),
      channel: String(v.channel?.displayName || v.account?.displayName || 'PeerTube').slice(0, 60),
      poster: isHttps(v.thumbnailUrl) ? v.thumbnailUrl : null,
      stream: p.stream,
      download: p.file
        ? { name: `${String(v.name || 'film').replace(/[^\p{L}\p{N}._-]+/gu, '_').slice(0, 80)}-${p.file.res || 'x'}p.mp4`, size: p.file.size, url: p.file.url }
        : null,
      license: String(v.licence?.label || 'Licence non indiquée'),
      minutes: Math.round(Number(v.duration || 0) / 60)
    });
  });
  return { page, hasMore: raw.length >= 16, items: items.slice(0, PAGE + 4) };
}

export { fetchPage };

export default async function peertubeFeed(app) {
  // /api/pt/feed?page=1&lang=fr
  app.get('/api/pt/feed', { config: { rateLimit: { max: 40, timeWindow: '1 minute' } } }, async (req) => {
    const page = Math.min(Math.max(parseInt(req.query.page, 10) || 1, 1), 30);
    const lang = /^[a-z]{2,3}$/i.test(String(req.query.lang || '')) ? String(req.query.lang).toLowerCase() : 'fr';
    return cached(`ptfeed:${lang}:${page}`, 900, () => fetchPage(page, lang));
  });
}
