import { getSettings } from '../db.js';
import { requireAdmin } from '../auth.js';
import { httpError } from '../sources/safe.js';

// Section Navigateur : liens et logos gérés par l'administrateur.
const load = async () => (await getSettings().findOne({ _id: 'browser' }))?.links || [];
const save = (links) => getSettings().updateOne({ _id: 'browser' }, { $set: { links } }, { upsert: true });
const https = (v) => typeof v === 'string' && /^https:\/\/\S+$/.test(v) && v.length < 500;

export default async function browser(app) {
  app.get('/api/browser', async () => ({ links: await load() }));

  app.post('/api/admin/browser', { preHandler: requireAdmin }, async (req) => {
    const { name, url, logo } = req.body || {};
    const title = String(name || '').trim().slice(0, 40);
    if (!title || !https(url) || (logo && !https(logo))) throw httpError(400, 'Nom et liens https requis');
    const links = await load();
    links.push({ id: Date.now().toString(36), name: title, url, logo: logo || '' });
    await save(links);
    return { links };
  });

  // Place le site en tête : il devient le site principal
  app.post('/api/admin/browser/:id/main', { preHandler: requireAdmin }, async (req) => {
    const links = await load();
    links.sort((a, b) => (b.id === req.params.id) - (a.id === req.params.id));
    await save(links);
    return { links };
  });

  app.delete('/api/admin/browser/:id', { preHandler: requireAdmin }, async (req) => {
    const links = (await load()).filter((l) => l.id !== req.params.id);
    await save(links);
    return { links };
  });
}
