import { cached } from '../db.js';
import { safeFetchText, httpError } from '../sources/safe.js';

// Section « Musique » : les titres populaires de Jamendo, avec pochette, écoute et téléchargement.
// Nécessite JAMENDO_CLIENT_ID. Seuls les morceaux dont le téléchargement est autorisé sont gardés.
// Les licences « NC » (non commercial) sont acceptées parce que Flixbay n'a plus d'abonnement :
// si l'appli redevient commerciale, passez ALLOW_NC à false.
const ALLOW_NC = true;
const PAGE = 24;
const isHttps = (u) => typeof u === 'string' && u.startsWith('https://');

function licenseLabel(url) {
  const m = /creativecommons\.org\/licenses\/([a-z-]+)\/([0-9.]+)/i.exec(String(url || ''));
  return m ? `CC ${m[1].toUpperCase()} ${m[2]}` : 'Licence libre';
}

async function fetchPage(page, tag, q) {
  const id = process.env.JAMENDO_CLIENT_ID;
  if (!id) throw httpError(400, 'Clé manquante : ajoutez JAMENDO_CLIENT_ID dans Render');
  const u = new URL('https://api.jamendo.com/v3.0/tracks/');
  u.searchParams.set('client_id', id);
  u.searchParams.set('format', 'json');
  u.searchParams.set('limit', String(PAGE));
  u.searchParams.set('offset', String((page - 1) * PAGE));
  u.searchParams.set('order', 'popularity_month');
  u.searchParams.set('audiodlallowed', 'true');
  u.searchParams.set('imagesize', '300');
  if (tag) u.searchParams.set('tags', tag);
  if (q) u.searchParams.set('search', q);
  let j;
  try {
    j = JSON.parse(await safeFetchText(u.toString(), { timeoutMs: 8000, maxBytes: 2_000_000 }));
  } catch {
    throw httpError(502, 'Jamendo ne répond pas pour le moment');
  }
  const raw = Array.isArray(j.results) ? j.results : [];
  const items = raw
    .filter((t) => isHttps(t.audio) && isHttps(t.audiodownload) && t.audiodownload_allowed === true)
    .filter((t) => ALLOW_NC || !/-nc/i.test(String(t.license_ccurl || '')))
    .map((t) => ({
      id: String(t.id),
      title: String(t.name || '').slice(0, 120),
      artist: String(t.artist_name || '').slice(0, 80),
      image: isHttps(t.image) ? t.image : null,
      audio: t.audio,
      download: t.audiodownload,
      license: licenseLabel(t.license_ccurl)
    }));
  return { page, hasMore: raw.length >= PAGE, items };
}

export { fetchPage };

export default async function musicFeed(app) {
  // /api/music/feed?page=1&tag=rock&q=...
  app.get('/api/music/feed', { config: { rateLimit: { max: 60, timeWindow: '1 minute' } } }, async (req) => {
    const page = Math.min(Math.max(parseInt(req.query.page, 10) || 1, 1), 40);
    const tag = /^[a-z]{2,20}$/i.test(String(req.query.tag || '')) ? String(req.query.tag).toLowerCase() : '';
    const q = String(req.query.q || '').trim().slice(0, 60);
    return cached(`musicfeed:${tag}:${page}:${q.toLowerCase()}`, 600, () => fetchPage(page, tag, q));
  });
}
