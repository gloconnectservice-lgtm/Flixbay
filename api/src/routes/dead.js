import { getSettings, getSources } from '../db.js';
import { requireAdmin } from '../auth.js';
import { CONNECTORS } from '../sources/connectors.js';
import { assertAllowedUrl } from '../sources/safe.js';

// Désactive les chaînes clairement mortes ; l'administrateur peut les réactiver.
const load = async () => (await getSettings().findOne({ _id: 'deadTv' })) || {};
const save = (set) => getSettings().updateOne({ _id: 'deadTv' }, { $set: set }, { upsert: true });

export const deadUrls = async () => new Set(((await load()).items || []).map((c) => c.url));

async function isDead(url, source) {
  try {
    await assertAllowedUrl(url, source);
    const res = await fetch(url, { redirect: 'manual', signal: AbortSignal.timeout(8000) });
    await res.body?.cancel();
    return res.status === 404 || res.status === 410;
  } catch (e) {
    // Une simple lenteur ne suffit pas à désactiver une chaîne
    return ['ENOTFOUND', 'ECONNREFUSED'].includes(e.cause?.code);
  }
}

// Analyse complète chaque mercredi (heure du Bénin, UTC+1)
async function sweep() {
  const today = new Date(Date.now() + 3600000);
  if (today.getUTCDay() !== 3) return;
  const day = today.toISOString().slice(0, 10);
  if ((await load()).doneDay === day) return;
  const sources = await getSources().find({ enabled: true, type: 'live_tv' }).toArray();
  const all = new Map();
  for (const source of sources) {
    const hits = await CONNECTORS.live_tv.search(source, '').catch(() => []);
    for (const h of hits) {
      if (/^https?:/.test(h.streamUrl || '')) all.set(h.streamUrl, { url: h.streamUrl, name: h.title, source });
    }
  }
  // 25 tests à la fois ; un second essai confirme chaque échec
  const failing = async (list) => {
    const out = [];
    for (let i = 0; i < list.length; i += 25) {
      await Promise.all(list.slice(i, i + 25).map(async (c) => {
        if (await isDead(c.url, c.source)) out.push(c);
      }));
    }
    return out;
  };
  const found = await failing(await failing([...all.values()]));
  const { items = [], keep = [] } = await load();
  const known = new Set([...items.map((c) => c.url), ...keep]);
  const added = found.filter((c) => !known.has(c.url)).map(({ url, name }) => ({ url, name }));
  await save({ items: [...items, ...added], doneDay: day });
}

export default async function dead(app) {
  let busy = false;
  const timer = setInterval(async () => {
    if (busy) return;
    busy = true;
    try { await sweep(); } catch (e) { app.log.warn(e.message); }
    busy = false;
  }, 10 * 60 * 1000);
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
