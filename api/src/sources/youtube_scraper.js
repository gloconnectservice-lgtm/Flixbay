import { cached } from '../db.js';
import { assertPublicHttps, httpError } from './safe.js';

// Connecteur « Scraper YouTube (passerelle) » pour Flixbay.
// Interroge VOTRE scraper (Flask + youtube_video_scraper_api, déployé à part sur Render) :
// l'adresse de la passerelle est saisie dans l'administration comme « valeur » de la source.
// Route attendue côté passerelle : GET {valeur}/scrape?query=...  (confirmée dans app.py)
//
// ATTENTION : le format exact du JSON renvoyé par scraper.scrape(query) (contenu de la librairie
// youtube_video_scraper_api) n'a pas été lu. normalize() accepte plusieurs noms de champs courants ;
// à ajuster si la forme réelle diffère une fois testée en conditions réelles.

const pick = (o, ...keys) => keys.map((k) => o?.[k]).find((v) => v != null && v !== '');
const isHttps = (u) => typeof u === 'string' && u.startsWith('https://');
const list = (j) => [j?.items, j?.results, j?.videos, j?.data, j].find(Array.isArray) || [];

function normalize(it, n) {
  const videoId = pick(it, 'id', 'videoId', 'video_id');
  const stream = pick(it, 'streamUrl', 'stream_url', 'url', 'link');
  return {
    ref: String(videoId ?? pick(it, 'ref') ?? n),
    kind: 'youtube',
    title: String(pick(it, 'title', 'name') || '').slice(0, 200),
    year: String(pick(it, 'year', 'publishedYear') || ''),
    poster: [pick(it, 'poster', 'thumbnail', 'thumb')].find(isHttps) || null,
    note: String(pick(it, 'channel', 'author') || '').slice(0, 100),
    downloadable: false,
    // youtubeId permet au lecteur intégré de l'app de lire la vidéo (voir youtube_box.dart)
    youtubeId: videoId || null,
    streamUrl: isHttps(stream) ? stream : null
  };
}

async function fetchGateway(url) {
  await assertPublicHttps(url);
  const res = await fetch(url, {
    headers: { Accept: 'application/json', 'User-Agent': 'Flixbay/1.0' },
    signal: AbortSignal.timeout(8000)
  });
  if (!res.ok) throw httpError(502, `La passerelle répond avec l'erreur ${res.status}`);
  return res.json();
}

export const youtubeScraper = {
  meta: {
    auto: false,
    label: 'Scraper YouTube (passerelle)',
    valueLabel: 'Adresse de la passerelle (https)',
    valueHint: 'https://llm-api-9b6d.onrender.com',
    valueRequired: true,
    env: [],
    streamOnly: true
  },
  async validate(v) {
    await assertPublicHttps(v);
    return String(v).replace(/\/+$/, '');
  },
  async search(source, q) {
    if (!q) return []; // ce connecteur exige un mot-clé, pas de parcours « à vide »
    const url = `${source.value}/scrape?query=${encodeURIComponent(q)}`;
    const j = await cached(`yts:${source.value}:${q}`, 600, () => fetchGateway(url));
    return list(j)
      .slice(0, 20)
      .map(normalize)
      .filter((h) => h.title && h.youtubeId);
  }
};
