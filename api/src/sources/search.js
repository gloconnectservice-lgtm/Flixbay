import { deadUrls } from '../routes/dead.js';
import * as tmdb from '../services/tmdb.js';
import * as ani from '../services/anilist.js';
import { getSources } from '../db.js';
import { CONNECTORS, norm } from './connectors.js';
import { withTimeout } from './safe.js';

const catalogHit = (it) => ({
  id: it.id, kind: 'catalog', type: it.type, title: it.title, year: it.year || '',
  poster: it.poster || null, note: '', downloadable: false, files: [], pages: [], streamUrl: null,
  youtubeId: null, detailId: null
});

// Met un résultat de connecteur au format public. Le nom de la source n'est jamais renvoyé.
// Le téléchargement n'est offert que si la source l'autorise ET que le contenu a un fichier.
const extOf = (f) => {
  const n = String(f?.name || '').toLowerCase();
  return n.includes('.') ? n.split('.').pop() : '';
};

// Types de sources dont le contenu est du domaine public / Creative Commons : toujours gratuit côté abonnement.
const FREE_TYPES = new Set(['internet_archive', 'wikimedia_commons']);

export function finalize(source, h) {
  // Extensions autorisées pour cette source (liste vide = toutes)
  const exts = Array.isArray(source.allowedExtensions) ? source.allowedExtensions : [];
  const files = (Array.isArray(h.files) ? h.files : []).filter((f) => !exts.length || exts.includes(extOf(f)));
  const pages = (Array.isArray(h.pages) ? h.pages : []).filter((u) => typeof u === 'string').slice(0, 300);
  return {
    id: `s:${source._id}:${h.ref}`,
    kind: h.kind,
    type: null,
    title: h.title,
    year: h.year || '',
    poster: h.poster || null,
    note: h.note || source.license || '',
    downloadable: Boolean(source.downloadable && h.downloadable && (files.length || pages.length || h.detailId)),
    files,
    pages,
    free: FREE_TYPES.has(source.type),
    streamUrl: h.streamUrl || null,
    youtubeId: h.youtubeId || null,
    detailId: h.detailId || null,
    externalUrl: typeof h.externalUrl === 'string' && h.externalUrl.startsWith('https://') ? h.externalUrl : null,
    pop: Number(h.pop) || 0,
    pri: source.type === 'moviebox' ? 0 : 1 // priorité d'affichage (interne) : MovieBox d'abord
  };
}

const rank = (h) =>
  h.downloadable ? 0 : h.streamUrl || h.externalUrl || h.files.length || h.pages?.length || h.youtubeId || h.detailId ? 1 : 2;

// Recherche unique : catalogue + toutes les sources activées, en parallèle.
export async function searchAll(q, eco) {
  const sources = await getSources().find({ enabled: true }).toArray();
  const jobs = [
    withTimeout(tmdb.search(q, eco), 6000).then((l) => l.map(catalogHit)),
    withTimeout(ani.searchManga(q), 6000).then((l) => l.map(catalogHit)),
    ...sources.filter((s) => s.type !== 'adult_tv').map((s) => {
      const c = CONNECTORS[s.type];
      if (!c) return Promise.resolve([]);
      return withTimeout(c.search(s, q), 7000).then((l) => l.map((h) => finalize(s, h)));
    })
  ];
  const settled = await Promise.allSettled(jobs);
  const all = settled.flatMap((r) => (r.status === 'fulfilled' ? r.value : []));

  // Résultats MovieBox d'abord, puis : téléchargeables, lisibles, fiches du catalogue,
  // et les plus populaires d'abord (nombre de téléchargements)
  all.sort((a, b) => (a.pri ?? 1) - (b.pri ?? 1) || rank(a) - rank(b) || (b.pop || 0) - (a.pop || 0));

  const seen = new Set();
  const hits = [];
  for (const h of all) {
    const key = h.kind === 'catalog' ? h.id : `${h.kind}|${norm(h.title)}|${h.year}`;
    if (seen.has(key)) continue;
    seen.add(key);
    const { pri, ...clean } = h; // champ interne : non envoyé à l'application
    hits.push(clean);
  }
  return { hits: hits.slice(0, 80) };
}

// Parcourir un type de contenu (radio, tv, podcast, comic, webtoon) sans mot-clé :
// interroge uniquement les sources activées par l'administrateur.
// Types de sources qui ne contiennent jamais de podcasts : inutile de les interroger (ils ralentissent tout).
const NOT_PODCAST = new Set([
  'live_tv', 'live_radio', 'radio', 'adult_tv', 'youtube', 'youtube_search', 'youtube_scraper',
  'dailymotion', 'peertube', 'series_feed', 'internet_archive_comics'
]);

export async function browseKind(kinds, q = '') {
  const podcast = kinds.includes('podcast');
  const all0 = await getSources().find({ enabled: true }).toArray();
  const sources = podcast ? all0.filter((s) => !NOT_PODCAST.has(s.type)) : all0;
  const dead = kinds.includes('tv') ? await deadUrls() : new Set();
  const jobs = sources.map((s) => {
    const c = CONNECTORS[s.type];
    if (!c) return Promise.resolve([]);
    if (s.type === 'moviebox' && !kinds.includes('audio')) return Promise.resolve([]);
    // Podcasts : flux volumineux, premier chargement plus lent (ensuite gardé en mémoire)
    return withTimeout(c.search(s, q), podcast ? 20000 : 7000).then((l) =>
      l.filter((h) => !dead.has(h.streamUrl)).map((h) => finalize(s, h)).filter((h) => kinds.includes(h.kind))
    );
  });
  const settled = await Promise.allSettled(jobs);
  if (podcast) {
    // Pour comprendre une liste vide : les sources qui échouent sont écrites dans les journaux de Render
    settled.forEach((r, i) => {
      if (r.status === 'rejected') console.warn(`[podcasts] ${sources[i].name} : ${r.reason?.message || r.reason}`);
    });
  }
  const all = settled.flatMap((r) => (r.status === 'fulfilled' ? r.value : []));
  all.sort((a, b) => rank(a) - rank(b) || (b.pop || 0) - (a.pop || 0));
  const seen = new Set();
  const hits = [];
  for (const h of all) {
    const key = `${h.kind}|${norm(h.title)}|${h.year}`;
    if (seen.has(key)) continue;
    seen.add(key);
    const { pri, ...clean } = h;
    hits.push(clean);
  }
  return { hits: hits.slice(0, 120) };
}
