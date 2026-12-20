const BASE = 'https://api.themoviedb.org/3';
const IMG = 'https://image.tmdb.org/t/p';

// Nettoie la valeur collée dans Render : espaces, retours à la ligne,
// guillemets et préfixe "Bearer" éventuels sont retirés.
function readToken() {
  return (process.env.TMDB_TOKEN || '')
    .replace(/^\s*["']?/, '')
    .replace(/["']?\s*$/, '')
    .replace(/^Bearer\s+/i, '')
    .replace(/\s+/g, '');
}

async function tmdb(path, params = {}) {
  const token = readToken();
  if (!token) throw new Error('TMDB_TOKEN est vide ou absent dans Render');

  const url = new URL(BASE + path);
  url.searchParams.set('language', 'fr-FR');
  for (const [k, v] of Object.entries(params)) url.searchParams.set(k, v);

  // Jeton long (commence par eyJ) = "Read Access Token" -> en-tête Bearer.
  // Clé courte = "API Key" -> paramètre api_key.
  const headers = {};
  if (token.startsWith('eyJ')) headers.Authorization = `Bearer ${token}`;
  else url.searchParams.set('api_key', token);

  const res = await fetch(url, { headers });
  if (!res.ok) {
    let detail = '';
    try { detail = (await res.json()).status_message || ''; } catch {}
    throw new Error(
      `TMDB ${res.status} ${detail} (longueur du jeton: ${token.length}, type: ${
        token.startsWith('eyJ') ? 'Read Access Token' : 'API Key'
      })`
    );
  }
  return res.json();
}

// Tailles d'affiche selon le mode éco-data (w185 ≈ 10 Ko, w500 ≈ 40 Ko)
const poster = (p, eco) => (p ? `${IMG}/${eco ? 'w185' : 'w342'}${p}` : null);
const backdrop = (p, eco) => (p ? `${IMG}/${eco ? 'w300' : 'w780'}${p}` : null);

// On ne renvoie que l'essentiel pour économiser la data
const slim = (type, eco) => (m) => ({
  id: `tmdb:${type}:${m.id}`,
  type,
  title: m.title || m.name,
  year: (m.release_date || m.first_air_date || '').slice(0, 4),
  date: m.release_date || m.first_air_date || '',
  rating: Math.round((m.vote_average || 0) * 10) / 10,
  poster: poster(m.poster_path, eco)
});

export async function trending(type, eco) {
  const d = await tmdb(`/trending/${type}/week`);
  return d.results.slice(0, 20).map(slim(type, eco));
}

export async function search(q, eco) {
  const d = await tmdb('/search/multi', { query: q, include_adult: 'false' });
  return d.results
    .filter((r) => r.media_type === 'movie' || r.media_type === 'tv')
    .slice(0, 20)
    .map((r) => slim(r.media_type, eco)(r));
}

export async function detail(type, id, eco) {
  const d = await tmdb(`/${type}/${id}`, { append_to_response: 'videos' });
  const trailer = d.videos?.results?.find((v) => v.site === 'YouTube' && v.type === 'Trailer');
  return {
    ...slim(type, eco)(d),
    overview: d.overview,
    genres: (d.genres || []).map((g) => g.name),
    runtime: d.runtime || d.episode_run_time?.[0] || null,
    seasons: d.number_of_seasons || null,
    backdrop: backdrop(d.backdrop_path, eco),
    trailerKey: trailer?.key || null
  };
}

// Liste générique TMDB (nouveautés, à l'affiche, découverte...). type = null : films et séries mélangés.
export async function listOf(path, type, eco, page = 1, extra = {}) {
  const d = await tmdb(path, { page: String(page), ...extra });
  return d.results
    .filter((r) => type || r.media_type === 'movie' || r.media_type === 'tv')
    .slice(0, 20)
    .map((r) => slim(type || r.media_type, eco)(r));
}

// Visuels larges (paysage) pour le bandeau défilant de l'accueil
export async function bannerOf(path, eco, page = 1) {
  const d = await tmdb(path, { page: String(page) });
  return d.results
    .filter((r) => (r.media_type === 'movie' || r.media_type === 'tv') && r.backdrop_path)
    .slice(0, 12)
    .map((r) => ({
      id: `tmdb:${r.media_type}:${r.id}`,
      type: r.media_type,
      title: r.title || r.name,
      year: (r.release_date || r.first_air_date || '').slice(0, 4),
      image: backdrop(r.backdrop_path, eco)
    }));
}
