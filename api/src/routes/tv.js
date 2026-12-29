import { getSources, cached } from '../db.js';
import { CONNECTORS } from '../sources/connectors.js';
import { finalize } from '../sources/search.js';
import { planOfRequest, lockHit, needOfKind, allows } from '../entitlements.js';
import { deadUrls } from './dead.js';

// Télévision classée par pays puis par catégorie (une liste = un groupe).
export default async function tv(app) {
  const guard = async (req, reply) => {
    const need = needOfKind('tv');
    if (!allows(await planOfRequest(req), need)) {
      return reply.code(402).send({ error: 'Abonnement requis', needs: need });
    }
  };

  app.get('/api/tv/groups', { preHandler: guard }, async () => {
    const sources = await getSources().find({ enabled: true, type: 'live_tv' }).toArray();
    const groups = sources
      .filter((s) => /\.m3u8?($|\?)/.test(s.value) && /\/(countries|categories)\/|playlist|\/languages\//.test(s.value))
      .map((s) => ({
        id: String(s._id),
        name: s.name.replace(/^TV\s*[•·:-]\s*/, ''),
        country: /\/countries\/([a-z]{2})\.m3u/.exec(s.value)?.[1] || null
      }))
      .sort((a, b) => a.name.localeCompare(b.name, 'fr'));
    return { groups };
  });

  app.get('/api/tv/group/:id', { preHandler: guard }, async (req) => {
    const all = await getSources().find({ enabled: true, type: 'live_tv' }).toArray();
    const source = all.find((s) => String(s._id) === req.params.id);
    if (!source) return { hits: [] };
    const list = await cached(`tvg:v1:${source._id}`, 600, () => CONNECTORS.live_tv.search(source, ''));
    const dead = await deadUrls();
    const plan = await planOfRequest(req);
    return { hits: list.filter((h) => !dead.has(h.streamUrl)).map((h) => lockHit(finalize(source, h), plan)) };
  });
}
