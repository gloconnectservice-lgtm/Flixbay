import { getSettings } from '../db.js';
import { requireAdmin } from '../auth.js';
import { httpError } from '../sources/safe.js';

// Publicités vidéo courtes gérées par l'administrateur.
const load = async () => (await getSettings().findOne({ _id: 'ads' }))?.ads || [];
const save = (ads) => getSettings().updateOne({ _id: 'ads' }, { $set: { ads } }, { upsert: true });

export default async function ads(app) {
  app.get('/api/ads', async () => ({ ads: await load() }));

  app.post('/api/admin/ads', { preHandler: requireAdmin }, async (req) => {
    const name = String(req.body?.name || '').trim().slice(0, 60);
    const url = String(req.body?.url || '').trim();
    if (!name || !/^https:\/\/\S{1,480}$/.test(url)) throw httpError(400, 'Nom et lien https requis');
    const list = [...(await load()), { id: Date.now().toString(36), name, url }];
    await save(list);
    return { ads: list };
  });

  app.delete('/api/admin/ads/:id', { preHandler: requireAdmin }, async (req) => {
    const list = (await load()).filter((a) => a.id !== req.params.id);
    await save(list);
    return { ads: list };
  });
}
