import { timingSafeEqual } from 'node:crypto';
import { searchAll } from '../sources/search.js';
import { cached } from '../db.js';

// Route « flux » de Flix API, faite pour être interrogée par un autre serveur Flixbay.
// Elle lance la recherche unifiée (toutes les sources activées) et ne garde que les résultats
// qui ont un VRAI lien de lecture en https. Les fiches de catalogue sans flux sont écartées.
// Le format de réponse { items: [...] } est lu tel quel par le type de source
// « API de catalogue (JSON) » de l'administration.
//
// Protection facultative : si la variable STREAMS_KEY existe sur Render, la route exige ?key=...
// Valeur à saisir côté serveur principal :
//   https://<flix-api>.onrender.com/api/streams?q={q}&key=VOTRE_CLE

const isHttps = (u) => typeof u === 'string' && u.startsWith('https://');

const sameKey = (a, b) => {
  const x = Buffer.from(String(a || ''));
  const y = Buffer.from(String(b));
  return x.length === y.length && timingSafeEqual(x, y);
};

export function toStreamItem(h) {
  const files = (Array.isArray(h.files) ? h.files : [])
    .filter((f) => f && isHttps(f.url))
    .map((f) => ({ name: String(f.name || 'fichier').slice(0, 120), size: Number(f.size) || 0, url: f.url }));
  const stream = isHttps(h.streamUrl) ? h.streamUrl : files[0]?.url || null;
  if (!stream) return null; // pas de vrai flux : on n'envoie pas
  const canDownload = Boolean(h.downloadable) && files.length > 0;
  return {
    id: h.id,
    title: h.title,
    year: h.year || '',
    poster: isHttps(h.poster) ? h.poster : null,
    kind: h.kind === 'audio' || h.kind === 'radio' ? 'audio' : h.kind === 'podcast' ? 'podcast' : 'video',
    stream_url: stream,
    files: canDownload ? files : [],
    downloadable: canDownload,
    license: h.note || ''
  };
}

export default async function streams(app) {
  app.get('/api/streams', {
    schema: {
      querystring: {
        type: 'object',
        required: ['q'],
        properties: { q: { type: 'string', minLength: 2, maxLength: 80 }, key: { type: 'string', maxLength: 200 } }
      }
    }
  }, async (req, reply) => {
    const expected = process.env.STREAMS_KEY;
    if (expected && !sameKey(req.query.key, expected)) return reply.code(401).send({ error: 'Clé invalide' });
    const q = req.query.q.trim().toLowerCase();
    const items = await cached(`streams:v1:${q}`, 300, async () => {
      const { hits } = await searchAll(q, false);
      return hits.map(toStreamItem).filter(Boolean).slice(0, 40);
    });
    return { items };
  });
}
