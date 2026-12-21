import { cached } from '../db.js';
import { safeFetchText, httpError } from './safe.js';

// ---------- Dailymotion (recherche publique, sans clé) ----------
// Cherche des vidéos avec l'API publique de Dailymotion. Un résultat s'ouvre dans
// l'application Dailymotion ou le navigateur (lien externe) : aucune vidéo n'est copiée
// ni téléchargée. Si Dailymotion exige un jour une clé d'API, la source affichera une erreur.
const isHttps = (u) => typeof u === 'string' && u.startsWith('https://');
const norm = (s) => String(s || '').toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, '');

export const dailymotion = {
  meta: {
    auto: true, label: 'Dailymotion (ouvre l\u2019application Dailymotion)', valueLabel: 'Langue (facultatif)',
    valueHint: 'ex. fr', valueRequired: false, env: [], streamOnly: true
  },
  async validate(v) {
    const l = String(v || '').trim().toLowerCase();
    if (l && !/^[a-z]{2,3}$/.test(l)) throw httpError(400, 'Code de langue invalide (ex. fr)');
    return l;
  },
  async search(source, q) {
    const term = String(q || '').trim();
    if (term.length < 2) return [];
    return cached(`dm:${source.value || '-'}:${norm(term)}`, 1800, async () => {
      const u = new URL('https://api.dailymotion.com/videos');
      u.searchParams.set('search', term);
      u.searchParams.set('limit', '12');
      u.searchParams.set('sort', 'relevance');
      u.searchParams.set('fields', 'id,title,thumbnail_360_url,owner.screenname,created_time,duration');
      if (source.value) u.searchParams.set('languages', source.value);
      let j;
      try {
        j = JSON.parse(await safeFetchText(u.toString(), { timeoutMs: 5000, maxBytes: 1_000_000 }));
      } catch {
        throw httpError(502, 'Dailymotion ne répond pas (une clé d\u2019API est peut-être nécessaire)');
      }
      return (j.list || [])
        .filter((v) => /^[a-z0-9]+$/i.test(String(v?.id || '')) && v.title)
        .slice(0, 10)
        .map((v) => ({
          ref: v.id,
          kind: 'video',
          title: String(v.title).slice(0, 200),
          year: v.created_time ? String(new Date(Number(v.created_time) * 1000).getUTCFullYear()) : '',
          poster: isHttps(v.thumbnail_360_url) ? v.thumbnail_360_url : null,
          note: v['owner.screenname'] ? `Dailymotion · ${String(v['owner.screenname']).slice(0, 60)}` : 'Dailymotion',
          downloadable: false,
          externalUrl: `https://www.dailymotion.com/video/${v.id}`
        }));
    });
  }
};
