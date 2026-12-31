import { getSettings } from '../db.js';
import { requireAdmin } from '../auth.js';
import { httpError } from '../sources/safe.js';

// Adresse du flux RSS ou JSON affiché par la recherche (lu directement par l'application).
const load = async () => (await getSettings().findOne({ _id: 'openFeed' }))?.url || '';

export default async function openFeed(app) {
  app.get('/api/open-feed', async () => ({ url: await load() }));

  app.post('/api/admin/open-feed', { preHandler: requireAdmin }, async (req) => {
    const url = String(req.body?.url || '').trim();
    if (url && !/^https:\/\/\S{1,480}$/.test(url)) throw httpError(400, 'Adresse https requise');
    await getSettings().updateOne({ _id: 'openFeed' }, { $set: { url } }, { upsert: true });
    return { url };
  });
}
