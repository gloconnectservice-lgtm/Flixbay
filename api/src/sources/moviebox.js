import { cached } from '../db.js';
import { assertPublicHttps, httpError } from './safe.js';

// Connecteur MovieBox (sous accord) pour Flixbay.
// Il interroge VOTRE passerelle (moviebox_api_server.py, déployée à part) : l'adresse est saisie
// dans l'administration comme « valeur » de la source. Flixbay ne parle jamais directement à MovieBox.
// Chemin de recherche modifiable : MOVIEBOX_SEARCH_PATH (défaut /search?q=...)
//
// ATTENTION : le format de réponse de la passerelle n'a pas été lu (consigne). Le code accepte
// plusieurs noms de champs courants ; à ajuster dans normalize() si votre passerelle diffère.

const pick = (o, ...keys) => keys.map((k) => o?.[k]).find((v) => v != null && v !== '');
const isHttps = (u) => typeof u === 'string' && u.startsWith('https://');
const list = (j) => [j?.items, j?.results, j?.data, j].find(Array.isArray) || [];

function normalize(it, n) {
  const stream = pick(it, 'stream_url', 'streamUrl', 'stream', 'url');
  const dl = pick(it, 'download_url', 'downloadUrl', 'download');
  const files = isHttps(dl)
    ? [{ name: String(pick(it, 'filename', 'file_name') || `${pick(it, 'title', 'name') || 'video'}.mp4`).slice(0, 120), size: Number(it.size) || 0, url: dl }]
    : [];
  return {
    ref: String(pick(it, 'id', 'subject_id', 'slug') ?? n),
    kind: it.type === 'audio' ? 'audio' : 'video',
    title: String(pick(it, 'title', 'name') || '').slice(0, 200),
    year: String(pick(it, 'year', 'release_year') || '').slice(0, 4),
    poster: [pick(it, 'poster', 'cover', 'image', 'thumbnail')].find(isHttps) || null,
    note: String(pick(it, 'license') || 'MovieBox').slice(0, 100),
    downloadable: files.length > 0,
    files,
    streamUrl: isHttps(stream) ? stream : files[0]?.url || null
  };
}

// Appel à la passerelle. Les redirections restent suivies (max 3), mais chaque adresse
// est revérifiée (https + publique) pour qu'une redirection ne mène pas vers un réseau interne.
async function fetchGateway(startUrl) {
  let url = startUrl;
  for (let hop = 0; hop < 4; hop++) {
    await assertPublicHttps(url);
    const res = await fetch(url, {
      headers: { Accept: 'application/json', 'User-Agent': 'Flixbay/1.0' },
      redirect: 'manual',
      signal: AbortSignal.timeout(6000)
    });
    const next = res.headers.get('location');
    if (res.status >= 300 && res.status < 400 && next) {
      url = new URL(next, url).toString();
      continue;
    }
    if (!res.ok) throw httpError(502, `La passerelle répond avec l’erreur ${res.status}`);
    return res.json();
  }
  throw httpError(502, 'La passerelle redirige trop de fois');
}

export const moviebox = {
  meta: {
    auto: false,
    label: 'MovieBox API Server (passerelle)',
    valueLabel: 'Adresse de la passerelle (https)',
    valueHint: 'https://moviebox-api.votre-domaine.com',
    valueRequired: true,
    env: [],
    streamOnly: false
  },
  async validate(v) {
    await assertPublicHttps(v);
    return String(v).replace(/\/+$/, '');
  },
  async search(source, q) {
    const path = process.env.MOVIEBOX_SEARCH_PATH || '/search';
    const url = `${source.value}${path}?q=${encodeURIComponent(q)}`;
    await assertPublicHttps(url);
    const j = await cached(`mb:${source.value}:${q}`, 600, () => fetchGateway(url));
    return list(j).slice(0, 20).map(normalize).filter((h) => h.title);
  }
};
