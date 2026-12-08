const SEARCH = 'https://archive.org/advancedsearch.php';
const META = 'https://archive.org/metadata';

// Licences acceptées : Creative Commons sans clause "pas d'usage commercial"
// (BY, BY-SA, BY-ND) et domaine public (CC0, Public Domain Mark).
const OK_LICENSE = /creativecommons\.org\/(licenses\/(by|by-sa|by-nd)\/|publicdomain\/)/i;

// Formats vidéo acceptés (élargis : pas seulement mp4)
const VIDEO_EXT = /\.(mp4|webm|mkv|avi|mov|m4v|ogv|wmv|flv|ts)$/i;

const first = (v) => (Array.isArray(v) ? v[0] : v);

function licenseLabel(url = '') {
  if (/publicdomain\/zero/i.test(url)) return 'CC0 (domaine public)';
  if (/publicdomain/i.test(url)) return 'Domaine public';
  const m = url.match(/licenses\/([a-z-]+)\/([\d.]+)/i);
  return m ? `CC ${m[1].toUpperCase()} ${m[2]}` : 'Licence inconnue';
}

async function searchRaw(query, rows) {
  const url = new URL(SEARCH);
  url.searchParams.set('q', query);
  for (const f of ['identifier', 'title', 'year', 'licenseurl', 'creator', 'downloads']) {
    url.searchParams.append('fl[]', f);
  }
  url.searchParams.append('sort[]', 'downloads desc');
  url.searchParams.set('rows', String(rows));
  url.searchParams.set('page', '1');
  url.searchParams.set('output', 'json');
  const res = await fetch(url);
  if (!res.ok) throw new Error(`Archive ${res.status}`);
  const j = await res.json();
  return j.response?.docs || [];
}

const slim = (d) => ({
  id: `archive:${d.identifier}`,
  type: 'movie',
  title: first(d.title) || d.identifier,
  year: String(first(d.year) || ''),
  rating: 0,
  poster: `https://archive.org/services/img/${d.identifier}`,
  note: licenseLabel(first(d.licenseurl) || ''),
  pop: Number(first(d.downloads)) || 0 // popularité : nombre de téléchargements
});

// Recherche de films libres de droits. Chaque résultat est vérifié :
// sans licence autorisée explicite, il n'est PAS affiché.
export async function searchFree(q, collection = '') {
  const clean = (q || '').replace(/[^\p{L}\p{N}\s]/gu, ' ').trim();
  const base = `${clean ? `(${clean}) AND ` : ''}mediatype:movies${collection ? ` AND collection:(${collection})` : ''}`;
  let docs = await searchRaw(`${base} AND licenseurl:(*creativecommons*)`, 60);
  if (!docs.length) docs = await searchRaw(base, 100);
  return docs
    .filter((d) => OK_LICENSE.test(first(d.licenseurl) || ''))
    .slice(0, 24)
    .map(slim);
}

export async function archiveDetail(identifier) {
  const res = await fetch(`${META}/${encodeURIComponent(identifier)}`);
  if (!res.ok) throw new Error(`Archive ${res.status}`);
  const j = await res.json();
  const md = j.metadata || {};
  const licenseUrl = first(md.licenseurl) || '';
  if (!OK_LICENSE.test(licenseUrl)) {
    throw Object.assign(new Error('Licence non autorisée'), { statusCode: 403 });
  }

  const all = (j.files || [])
    .filter((f) => VIDEO_EXT.test(f.name) && Number(f.size) > 5 * 1024 * 1024)
    .map((f) => ({
      name: f.name,
      size: Number(f.size),
      url: `https://archive.org/download/${encodeURIComponent(identifier)}/${f.name
        .split('/')
        .map(encodeURIComponent)
        .join('/')}`
    }))
    .sort((a, b) => a.size - b.size);

  // Au plus 3 choix : léger, moyen, lourd
  const pick = [all[0], all[Math.floor(all.length / 2)], all[all.length - 1]];
  const files = pick.filter((f, i) => f && pick.findIndex((g) => g && g.name === f.name) === i);

  const desc = Array.isArray(md.description) ? md.description.join(' ') : md.description || '';
  return {
    id: `archive:${identifier}`,
    type: 'movie',
    title: first(md.title) || identifier,
    year: String(first(md.year) || (first(md.date) || '').slice(0, 4)),
    rating: 0,
    poster: `https://archive.org/services/img/${identifier}`,
    overview: desc.replace(/<[^>]+>/g, ' ').replace(/\s+/g, ' ').trim().slice(0, 1200),
    genres: [],
    backdrop: null,
    trailerKey: null,
    license: licenseLabel(licenseUrl),
    licenseUrl,
    creator: String(first(md.creator) || ''),
    files
  };
}

// Sélections affichées en premier dans l'onglet « Gratuits ».
// Les films les plus téléchargés d'abord (tri par popularité), licences libres uniquement.
const FREE_SECTIONS = [
  { key: 'une', title: 'À la une', subject: '' },
  { key: 'action', title: 'Action et aventure', subject: 'action OR adventure' },
  { key: 'scifi', title: 'Science-fiction', subject: '"science fiction" OR sci-fi' },
  { key: 'suspense', title: 'Horreur et suspense', subject: 'horror OR thriller OR mystery' },
  { key: 'comedie', title: 'Comédie', subject: 'comedy' },
  { key: 'animation', title: 'Animation', subject: 'animation OR cartoon' },
  { key: 'nature', title: 'Nature et animaux', subject: 'wildlife OR nature OR animals OR ocean' },
  { key: 'espace', title: 'Espace et sciences', subject: 'space OR astronomy OR science' },
  { key: 'docu', title: 'Documentaires', subject: 'documentary' },
  { key: 'histoire', title: 'Histoire', subject: 'history OR historical' },
  { key: 'muets', title: 'Classiques du cinéma muet', subject: '"silent film"' }
];

async function sectionItems(sec) {
  const base = `mediatype:movies${sec.subject ? ` AND subject:(${sec.subject})` : ''}`;
  let docs = await searchRaw(`${base} AND licenseurl:(*creativecommons*)`, 60);
  if (!docs.length) docs = await searchRaw(base, 100);
  return docs.filter((d) => OK_LICENSE.test(first(d.licenseurl) || '')).slice(0, 10).map(slim);
}

export async function freeHome() {
  const res = await Promise.allSettled(
    FREE_SECTIONS.map(async (s) => ({ key: s.key, title: s.title, items: await sectionItems(s) }))
  );
  return {
    sections: res.filter((r) => r.status === 'fulfilled' && r.value.items.length).map((r) => r.value)
  };
}
