import { getSettings, getSources } from '../db.js';
import { requireAdmin } from '../auth.js';
import { CONNECTORS } from '../sources/connectors.js';
import { assertAllowedUrl } from '../sources/safe.js';

// Désactive les chaînes clairement mortes ; l'administrateur peut les réactiver.
const load = async () => (await getSettings().findOne({ _id: 'deadTv' })) || {};
const save = (set) => getSettings().updateOne({ _id: 'deadTv' }, { $set: set }, { upsert: true });
const fails = new Map();
let cursor = 0;
let total = 0;
let tick = 0;

export const deadUrls = async () => new Set(((await load()).items || []).map((c) => c.url));

async function isDead(url, source) {
  try {
    await assertAllowedUrl(url, source);
    const res = await fetch(url, { redirect: 'manual', signal: AbortSignal.timeout(10000) });
    await res.body?.cancel();
    return res.status === 404 || res.status === 410;
  } catch (e) {
    const code = e.cause?.code || e.name;
    return ['ENOTFOUND', 'ECONNREFUSED', 'TimeoutError'].includes(code);
  }
}

async function sweep() {
  const sources = await getSources().find({ enabled: true, type: 'live_tv' }).toArray();
  const all = new Map();
  for (const s of sources) {
    const hits = await CONNECTORS.live_tv.search(s, '').catch(() => []);
    for (const h of hits) if (/^https?:/.test(h.streamUrl || '')) all.set(h.streamUrl, { name: h.title, source: s });
  }
  const list = [...all];
  if (!list.length) return;
  total = list.length;
  const batch = list.slice(cursor % list.length, (cursor % list.length) + 20);
  cursor += 20;
  const found = [];
  await Promise.all(batch.map(async ([url, { name, source }]) => {
    if (!(await isDead(url, source))) return fails.delete(url);
    fails.set(url, (fails.get(url) || 0) + 1);
    // Deux échecs à deux passages différents avant de désactiver
    if (fails.get(url) >= 2) found.push({ url, name });
  }));
  // Les chaînes en échec une fois sont retestées tout de suite au passage suivant
  if (batch.some(([url]) => fails.get(url) === 1)) cursor -= 20;
  if (!found.length) return;
  const { items = [], keep = [] } = await load();
  const known = new Set([...items.map((c) => c.url), ...keep]);
  await save({ items: [...items, ...found.filter((c) => !known.has(c.url))] });
}

export default async function dead(app) {
  let busy = false;
  const timer = setInterval(async () => {
    // Premier passage toutes les 2 min, puis toutes les 10 min pour économiser le trafic
    if (busy || (total && cursor >= total && ++tick % 5)) return;
    busy = true;
    try { await sweep(); } catch (e) { app.log.warn(e.message); }
    busy = false;
  }, 2 * 60 * 1000);
  timer.unref();
  app.addHook('onClose', async () => clearInterval(timer));

  app.get('/api/admin/dead-tv', { preHandler: requireAdmin }, async () => ({ items: (await load()).items || [] }));

  // Réactivation : la chaîne ne sera plus désactivée automatiquement
  app.post('/api/admin/dead-tv/enable', { preHandler: requireAdmin }, async (req) => {
    const url = String(req.body?.url || '');
    const { items = [], keep = [] } = await load();
    const left = items.filter((c) => c.url !== url);
    await save({ items: left, keep: [...new Set([...keep, url])] });
    return { items: left };
  });
}
