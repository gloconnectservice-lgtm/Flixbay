const BASE = 'https://api.themoviedb.org/3';
const IMG = 'https://image.tmdb.org/t/p';

async function tmdb(path, params = {}) {
  const url = new URL(BASE + path);
  url.searchParams.set('language', 'fr-FR');
  for (const [k, v] of Object.entries(params)) url.searchParams.set(k, v);
  const res = await fetch(url, {
    headers: { Authorization: `Bearer ${process.env.TMDB_TOKEN}` }
  });
  if (!res.ok) throw new Error(`TMDB ${res.status}`);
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
