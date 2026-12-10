import { getSettings } from '../db.js';
import { requireAdmin } from '../auth.js';
import { httpError } from '../sources/safe.js';

// Réglages du moteur MovieBox intégré à l'application (MovieBoxEngine).
// Le moteur s'exécute sur le téléphone : le serveur ne fait que stocker ces réglages,
// modifiables depuis l'espace administrateur.
const ID = 'moviebox_engine';
const DEFAULTS = {
  enabled: false,
  baseUrl: '',
  searchPath: '/search?q={q}',
  secretKey: '',
  viaGet: true, // requêtes GET (recherche, fiches)  -> MovieBoxEngine.instance.get
  viaPost: false, // requêtes POST                       -> MovieBoxEngine.instance.post
  viaFlows: true // flux de lecture                     -> MovieBoxEngine.instance.getFlows
};

const view = (d) => {
  const out = { ...DEFAULTS };
  for (const k of Object.keys(DEFAULTS)) if (d && d[k] !== undefined) out[k] = d[k];
  return out;
};

const bool = (v, fallback) => (typeof v === 'boolean' ? v : fallback);

export default async function engine(app) {
  const admin = { preHandler: requireAdmin };

  app.get('/api/admin/engine', admin, async () => ({
    config: view(await getSettings().findOne({ _id: ID }))
  }));

  app.put('/api/admin/engine', admin, async (req) => {
    const b = req.body || {};
    const current = view(await getSettings().findOne({ _id: ID }));
    const next = { ...current };

    if (b.baseUrl !== undefined) {
      const raw = String(b.baseUrl || '').trim().replace(/\/+$/, '').slice(0, 200);
      if (raw) {
        let u;
        try {
          u = new URL(raw);
        } catch {
          throw httpError(400, 'Adresse invalide');
        }
        if (u.protocol !== 'https:') throw httpError(400, 'L’adresse doit commencer par https://');
      }
      next.baseUrl = raw;
    }
    if (b.searchPath !== undefined) {
      const p = String(b.searchPath || '').trim().slice(0, 200);
      if (p && !p.startsWith('/')) throw httpError(400, 'Le chemin de recherche doit commencer par /');
      if (/\s/.test(p)) throw httpError(400, 'Le chemin ne doit pas contenir d’espace');
      next.searchPath = p || DEFAULTS.searchPath;
    }
    // Clé secrète : absente = inchangée ; vide = effacée
    if (b.secretKey !== undefined) next.secretKey = String(b.secretKey || '').trim().slice(0, 300);
    next.viaGet = bool(b.viaGet, next.viaGet);
    next.viaPost = bool(b.viaPost, next.viaPost);
    next.viaFlows = bool(b.viaFlows, next.viaFlows);
    next.enabled = bool(b.enabled, next.enabled);
    if (next.enabled && !next.baseUrl) throw httpError(400, 'Renseignez l’adresse avant d’activer le moteur');

    await getSettings().updateOne({ _id: ID }, { $set: next }, { upsert: true });
    return { config: next };
  });
}
