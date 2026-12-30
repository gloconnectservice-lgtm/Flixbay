import { getSettings, getSources, cached } from '../db.js';
import { requireAdmin } from '../auth.js';
import { httpError, withTimeout } from '../sources/safe.js';
import { CONNECTORS } from '../sources/connectors.js';
import { finalize } from '../sources/search.js';
import { planOfRequest, lockHit } from '../entitlements.js';
import { deadUrls } from './dead.js';

// Site placé derrière la barre de recherche, et recherche limitée à un type de source.
const SCOPES = {
  radio: (t) => t === 'radio' || t === 'live_radio',
  tv: (t) => t === 'live_tv',
  peertube: (t) => t === 'peertube',
  youtube: (t) => t.startsWith('youtube')
};

async function searchIn(scope, q) {
  const sources = (await getSources().find({ enabled: true }).toArray()).filter((s) => SCOPES[scope](s.type));
  const dead = scope === 'tv' ? await deadUrls() : new Set();
  const settled = await Promise.allSettled(
    sources.map((s) =>
      CONNECTORS[s.type]
        ? withTimeout(CONNECTORS[s.type].search(s, q), 8000).then((l) => l.map((h) => finalize(s, h)))
        : Promise.resolve([])
    )
  );
  const seen = new Set();
  const hits = [];
  for (const h of settled.flatMap((r) => (r.status === 'fulfilled' ? r.value : []))) {
    const key = `${h.title.toLowerCase()}|${h.year}`;
    if (seen.has(key) || dead.has(h.streamUrl)) continue;
    seen.add(key);
    const { pri, ...clean } = h;
    hits.push(clean);
  }
  return { hits: hits.slice(0, 80) };
}

export default async function searchSite(app) {
  app.get('/api/search-site', async (req, reply) => {
    const d = await getSettings().findOne({ _id: 'search_site' });
    reply.header('Cache-Control', 'no-store');
    return { site: d?.url ? { url: d.url, hide: d.hide, css: d.css } : null };
  });

  app.post('/api/admin/search-site', { preHandler: requireAdmin }, async (req) => {
    const { url, hide, css } = req.body || {};
    if (typeof url !== 'string' || !/^https:\/\/\S+$/.test(url) || url.length > 500) throw httpError(400, 'Lien https requis');
    await getSettings().updateOne(
      { _id: 'search_site' },
      { $set: { url, hide: String(hide || '').slice(0, 2000), css: String(css || '').slice(0, 5000) } },
      { upsert: true }
    );
    return { ok: true };
  });

  app.delete('/api/admin/search-site', { preHandler: requireAdmin }, async () => {
    await getSettings().deleteOne({ _id: 'search_site' });
    return { ok: true };
  });

  app.get('/api/search/in', async (req) => {
    const scope = String(req.query.scope || '');
    const q = String(req.query.q || '').trim().toLowerCase().slice(0, 80);
    if (!Object.hasOwn(SCOPES, scope) || q.length < 2) throw httpError(400, 'Recherche invalide');
    const res = await cached(`sin:v1:${scope}:${q}`, 300, () => searchIn(scope, q));
    const plan = await planOfRequest(req);
    return { hits: res.hits.map((h) => lockHit(h, plan)) };
  });
}
