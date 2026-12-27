import { ObjectId } from 'mongodb';
import { getSources, cached } from '../db.js';
import { requireAdmin } from '../auth.js';
import { CONNECTORS, typeInfo } from '../sources/connectors.js';
import { assertPublicHttps, httpError, withTimeout } from '../sources/safe.js';
import { searchAll, browseKind } from '../sources/search.js';
import { publicConfig, normalizeConfig, probe } from '../sources/custom_api.js';
import { trafficStatus } from '../traffic.js';
import { planOfRequest, lockHit, needOfKind, allows } from '../entitlements.js';

const view = (d) => ({
  id: String(d._id),
  name: d.name,
  type: d.type,
  value: d.value || '',
  license: d.license,
  proofUrl: d.proofUrl,
  downloadable: !!d.downloadable,
  allowHttp: !!d.allowHttp,
  allowFtp: !!d.allowFtp,
  allowRtmp: !!d.allowRtmp,
  allowRtsp: !!d.allowRtsp,
  allowedExtensions: Array.isArray(d.allowedExtensions) ? d.allowedExtensions : [],
  enabled: d.enabled !== false,
  lastTest: d.lastTest || null,
  config: publicConfig(d.config)
});

// « mp4, .MP3 webm » -> ['mp4', 'mp3', 'webm']
const cleanExts = (v) =>
  [...new Set(
    (Array.isArray(v) ? v : String(v || '').split(/[,\s;]+/))
      .map((e) => String(e).trim().toLowerCase().replace(/^\./, ''))
      .filter((e) => /^[a-z0-9]{1,8}$/.test(e))
  )].slice(0, 30);

const FLAGS = ['allowHttp', 'allowFtp', 'allowRtmp', 'allowRtsp'];

const oid = (s) => {
  try {
    return new ObjectId(String(s));
  } catch {
    throw httpError(400, 'Identifiant invalide');
  }
};

export default async function sources(app) {
  // ---- Recherche unifiée (publique) ----
  app.get('/api/search/all', {
    schema: { querystring: { type: 'object', required: ['q'], properties: { q: { type: 'string', minLength: 2, maxLength: 80 } } } }
  }, async (req) => {
    const q = req.query.q.trim().toLowerCase();
    const eco = req.query.eco === '1';
    const res = await cached(`sall:v1:${eco}:${q}`, 300, () => searchAll(q, eco));
    // Le résultat est mémorisé pour tous : le verrouillage selon l'abonnement se fait ici, pour chaque requête
    const plan = await planOfRequest(req);
    return { ...res, hits: (res.hits || []).map((h) => lockHit(h, plan)) };
  });

  // ---- Parcourir radio / TV / podcasts / BD (public) ----
  app.get('/api/browse', {
    schema: {
      querystring: {
        type: 'object',
        required: ['kind'],
        properties: {
          kind: { type: 'string', enum: ['radio', 'tv', 'podcast', 'comic', 'webtoon', 'adult', 'series'] },
          q: { type: 'string', maxLength: 80 }
        }
      }
    }
  }, async (req, reply) => {
    const q = String(req.query.q || '').trim().toLowerCase();
    const kind = req.query.kind;
    // Radio, TV, BD, webtoons, séries et section adulte : abonnement vérifié par le serveur
    const need = needOfKind(kind);
    if (!allows(await planOfRequest(req), need)) {
      return reply.code(402).send({ error: 'Abonnement requis', needs: need });
    }
    const kinds = kind === 'podcast' ? ['podcast', 'audio'] : [kind];
    // Section 18+ : jamais mise en cache, pour respecter la plage horaire à la minute près
    if (kind === 'adult') return browseKind(kinds, q);
    const key = `browse:v1:${kind}:${q}`;
    let empty = false;
    const r = await cached(key, 300, async () => {
      const x = await browseKind(kinds, q);
      empty = !x.hits.length;
      return x;
    });
    // Un résultat vide (sources encore en train de charger) n'est gardé que 15 secondes
    if (empty) await cached(key, 15, async () => r, true);
    return r;
  });

  // ---- Gestion des sources (administrateur uniquement) ----
  const admin = { preHandler: requireAdmin };

  app.get('/api/admin/source-types', admin, async () => ({ types: typeInfo() }));

  app.get('/api/admin/sources', admin, async () => ({
    sources: (await getSources().find().sort({ createdAt: -1 }).toArray()).map(view)
  }));

  // Trafic réseau de l'analyse des chaînes (YouTube, TV, radios) pour le mois en cours
  app.get('/api/admin/traffic', admin, async () => trafficStatus());

  // Détection automatique : essaie l'authentification, lit la réponse et propose le schéma
  app.post('/api/admin/sources/probe', admin, async (req) => {
    const b = req.body || {};
    const value = String(b.value || '').trim().slice(0, 2000);
    if (!value) throw httpError(400, 'Renseignez le lien ou l’endpoint');
    const existing = b.id ? (await getSources().findOne({ _id: oid(b.id) }))?.config || {} : {};
    const cfg = normalizeConfig({ auth: 'auto', ...(b.config || {}) }, existing);
    try {
      return await probe(value, cfg, String(b.q || 'a'));
    } catch (e) {
      throw httpError(400, String(e.message || 'Test impossible').slice(0, 160));
    }
  });

  app.post('/api/admin/sources', admin, async (req) => {
    const b = req.body || {};
    const type = String(b.type || '');
    const connector = CONNECTORS[type];
    if (!connector) throw httpError(400, 'Type de source inconnu');
    const auto = connector.meta.auto === true;
    const name = String(b.name || '').trim().slice(0, 80);
    if (name.length < 2) throw httpError(400, 'Donnez un nom à la source');
    // Types « automatiques » : la licence est vérifiée contenu par contenu, rien à justifier.
    const license = auto ? '' : String(b.license || '').trim().slice(0, 120);
    const proofUrl = auto ? '' : String(b.proofUrl || '').trim();
    if (proofUrl) await assertPublicHttps(proofUrl);
    // Licence et lien de preuve facultatifs. Téléchargement autorisé par défaut (sauf flux en lecture seule).
    const downloadable = connector.meta.streamOnly ? false : auto ? true : b.downloadable !== false;
    // Protocoles supplémentaires (https est toujours accepté) et extensions autorisées
    const flags = Object.fromEntries(FLAGS.map((f) => [f, !auto && b[f] === true]));
    const allowedExtensions = auto ? [] : cleanExts(b.allowedExtensions);
    const raw = String(b.value || '').trim().slice(0, connector.meta.config ? 2000 : 500);
    if (connector.meta.valueRequired && !raw) throw httpError(400, `${connector.meta.valueLabel} : champ obligatoire`);
    const value = await connector.validate(raw, flags);
    const config = connector.meta.config ? connector.normalizeConfig(b.config || {}) : undefined;
    if ((await getSources().countDocuments()) >= 300) throw httpError(400, 'Limite de 300 sources atteinte');
    const doc = { name, type, value, license, proofUrl, downloadable, ...flags, allowedExtensions, ...(config ? { config } : {}), enabled: true, createdAt: new Date() };
    const r = await getSources().insertOne(doc);
    return { source: view({ ...doc, _id: r.insertedId }) };
  });

  app.patch('/api/admin/sources/:id', admin, async (req) => {
    const _id = oid(req.params.id);
    const doc = await getSources().findOne({ _id });
    if (!doc) throw httpError(404, 'Source introuvable');
    const b = req.body || {};
    const set = {};
    if (typeof b.enabled === 'boolean') set.enabled = b.enabled;
    if (typeof b.name === 'string' && b.name.trim().length >= 2) set.name = b.name.trim().slice(0, 80);
    const connector = CONNECTORS[doc.type];
    if (!connector?.meta.auto) {
      if (typeof b.license === 'string') set.license = b.license.trim().slice(0, 120);
      if (typeof b.proofUrl === 'string') {
        if (b.proofUrl.trim()) await assertPublicHttps(b.proofUrl.trim());
        set.proofUrl = b.proofUrl.trim();
      }
      if (typeof b.downloadable === 'boolean') set.downloadable = b.downloadable && !connector?.meta.streamOnly;
      let flagsTouched = false;
      for (const f of FLAGS) {
        if (typeof b[f] === 'boolean') {
          set[f] = b[f];
          flagsTouched = true;
        }
      }
      if (b.allowedExtensions !== undefined) set.allowedExtensions = cleanExts(b.allowedExtensions);
      // API personnalisée : lien, clé, authentification et schéma modifiables (clé laissée vide = conservée)
      if (connector?.meta.config) {
        if (typeof b.value === 'string' && b.value.trim()) set.value = b.value.trim().slice(0, 2000);
        if (b.config && typeof b.config === 'object') set.config = connector.normalizeConfig(b.config, doc.config || {});
      }
      // Si on retire un protocole, l'adresse enregistrée doit rester valide
      if ((flagsTouched || set.value) && connector) await connector.validate(set.value || doc.value || '', { ...doc, ...set });
    }
    if (Object.keys(set).length) await getSources().updateOne({ _id }, { $set: set });
    return { source: view({ ...doc, ...set }) };
  });

  app.delete('/api/admin/sources/:id', admin, async (req) => {
    await getSources().deleteOne({ _id: oid(req.params.id) });
    return { ok: true };
  });

  // Vérifie que la source répond et renvoie des résultats
  app.post('/api/admin/sources/:id/test', admin, async (req) => {
    const _id = oid(req.params.id);
    const doc = await getSources().findOne({ _id });
    if (!doc) throw httpError(404, 'Source introuvable');
    let lastTest;
    try {
      const hits = await withTimeout(CONNECTORS[doc.type].search(doc, ''), 9000);
      lastTest = { ok: true, count: hits.length, at: new Date().toISOString() };
    } catch (e) {
      lastTest = { ok: false, message: String(e.message || 'Échec du test').slice(0, 160), at: new Date().toISOString() };
    }
    await getSources().updateOne({ _id }, { $set: { lastTest } });
    return { lastTest };
  });
}
