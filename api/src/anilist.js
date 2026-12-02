const URL_ = 'https://graphql.anilist.co';

async function gql(query, variables) {
  const res = await fetch(URL_, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', Accept: 'application/json' },
    body: JSON.stringify({ query, variables })
  });
  if (!res.ok) throw new Error(`AniList ${res.status}`);
  const j = await res.json();
  if (j.errors) throw new Error(j.errors[0].message);
  return j.data;
}

const slim = (m) => ({
  id: `anilist:${m.id}`,
  type: 'manga',
  title: m.title.romaji || m.title.english,
  year: m.startDate?.year ? String(m.startDate.year) : '',
  rating: m.averageScore ? m.averageScore / 10 : 0,
  poster: m.coverImage?.medium || null
});

const FIELDS = `id title { romaji english } startDate { year } averageScore coverImage { medium large }`;

export async function trendingManga() {
  const d = await gql(
    `query { Page(perPage: 20) { media(type: MANGA, sort: TRENDING_DESC) { ${FIELDS} } } }`
  );
  return d.Page.media.map(slim);
}

export async function searchManga(q) {
  const d = await gql(
    `query($q: String) { Page(perPage: 20) { media(type: MANGA, search: $q) { ${FIELDS} } } }`,
    { q }
  );
  return d.Page.media.map(slim);
}

export async function mangaDetail(id) {
  const d = await gql(
    `query($id: Int) { Media(id: $id, type: MANGA) { ${FIELDS} description(asHtml: false) genres chapters volumes status } }`,
    { id: Number(id) }
  );
  const m = d.Media;
  return {
    ...slim(m),
    overview: (m.description || '').replace(/<[^>]+>/g, ''),
    genres: m.genres,
    chapters: m.chapters,
    volumes: m.volumes,
    status: m.status
  };
}

// Calendrier des sorties d'animes (prochaines 7 jours)
export async function airingSchedule() {
  const now = Math.floor(Date.now() / 1000);
  const d = await gql(
    `query($a: Int, $b: Int) { Page(perPage: 30) { airingSchedules(airingAt_greater: $a, airingAt_lesser: $b, sort: TIME) {
      airingAt episode media { id title { romaji } coverImage { medium } } } } }`,
    { a: now, b: now + 7 * 86400 }
  );
  return d.Page.airingSchedules.map((s) => ({
    id: `anilist:${s.media.id}`,
    title: s.media.title.romaji,
    episode: s.episode,
    airingAt: s.airingAt,
    poster: s.media.coverImage?.medium || null
  }));
}
