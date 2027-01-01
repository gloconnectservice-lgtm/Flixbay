import { cached } from '../db.js';

// Vidéos courtes Pixabay, gardées 24 h comme le demande leur licence d'API.
export default async function shorts(app) {
  app.get('/api/shorts', async () => {
    const key = process.env.PIXABAY_API_KEY;
    if (!key) return { items: [] };
    const items = await cached('shorts:v1', 86400, async () => {
      const out = [];
      for (const category of ['nature', 'people', 'animals', 'food', 'sports', 'travel']) {
        const res = await fetch(`https://pixabay.com/api/videos/?key=${key}&category=${category}&safesearch=true&per_page=30`);
        if (!res.ok) continue;
        for (const h of (await res.json()).hits) {
          const v = h.videos.small.url ? h.videos.small : h.videos.tiny;
          if (h.duration <= 60) out.push({ id: h.id, url: v.url, image: v.thumbnail, author: h.user, title: h.tags });
        }
      }
      if (!out.length) throw new Error('Pixabay indisponible');
      return out.sort(() => Math.random() - 0.5);
    });
    return { items };
  });
}
