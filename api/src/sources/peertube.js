import { cached } from '../db.js';
import { safeFetchText, httpError } from './safe.js';

// ---------- PeerTube (vidéos libres, via le moteur de recherche SepiaSearch) ----------
// API publique, sans clé. Toutes les licences sont acceptées : Creative Commons (commerciales ou
// non commerciales), CC0 et aussi les vidéos dont l'auteur n'a indiqué aucune licence
// (note « Licence non indiquée » : les droits restent alors à l'auteur).
// Attention : si l'appli devient commerciale (abonnement, publicité, achats), les licences
// « NC » (non commercial) ne seront plus permises.
// Lecture : flux HLS (m3u8) ou fichier MP4 fourni par l'instance PeerTube d'origine.
// Téléchargement : un fichier MP4 d'au plus 720 p, quand l'instance en propose un.
const isHttps = (u) => typeof u === 'string' && u.startsWith('https://');
const norm = (s) => String(s || '').toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, '');
const yearOf = (d) => (/^(\d{4})/.exec(String(d || '')) || [])[1] || '';

async function json(url, timeoutMs) {
  return JSON.parse(await safeFetchText(String(url), { timeoutMs, maxBytes: 1_500_000 }));
}

const safeName = (t, res) => `${String(t || 'video').replace(/[^\p{L}\p{N}._-]+/gu, '_').slice(0, 80)}-${res || 'x'}p.mp4`;

// Lien de lecture (HLS en priorité, sinon MP4) et fichier téléchargeable (MP4 d'au plus 720 p).
export async function playable(video) {
  try {
    const origin = new URL(video.url).origin;
    const d = await json(`${origin}/api/v1/videos/${encodeURIComponent(video.uuid)}`, 3000);
    const hls = d.streamingPlaylists?.find((p) => isHttps(p.playlistUrl));
    const all = [...(d.files || []), ...(hls?.files || [])]
      .map((f) => ({ url: [f.fileDownloadUrl, f.fileUrl].find(isHttps), res: f.resolution?.id || 0, size: Number(f.size) || 0 }))
      .filter((f) => f.url && f.res <= 720)
      .sort((a, b) => b.res - a.res);
    const mp4 = all[0] || null;
    const stream = hls?.playlistUrl || mp4?.url || null;
    return stream ? { stream, file: mp4 } : null;
  } catch {
    return null;
  }
}

export const peertube = {
  meta: {
    auto: true, label: 'PeerTube (vidéos libres)', valueLabel: 'Langue (facultatif)',
    valueHint: 'ex. fr', valueRequired: false, env: [], streamOnly: false
  },
  async validate(v) {
    const l = String(v || '').trim().toLowerCase();
    if (l && !/^[a-z]{2,3}$/.test(l)) throw httpError(400, 'Code de langue invalide (ex. fr)');
    return l;
  },
  async search(source, q) {
    const term = String(q || '').trim();
    if (term.length < 2) return [];
    return cached(`pt:${source.value || '-'}:${norm(term)}`, 1800, async () => {
      const u = new URL('https://sepiasearch.org/api/v1/search/videos');
      u.searchParams.set('search', term);
      u.searchParams.set('count', '15');
      u.searchParams.set('nsfw', 'false');
      u.searchParams.set('isLive', 'false');
      if (source.value) u.searchParams.append('languageOneOf', source.value);
      const j = await json(u, 3500);
      const hits = (j.data || [])
        .filter((v) => v?.uuid && isHttps(v.url))
        .slice(0, 8);
      const links = await Promise.all(hits.map(playable));
      const out = [];
      hits.forEach((v, i) => {
        const p = links[i];
        if (!p) return;
        const title = String(v.name || '').slice(0, 200);
        out.push({
          ref: v.uuid,
          kind: 'video',
          title,
          year: yearOf(v.publishedAt),
          poster: isHttps(v.thumbnailUrl) ? v.thumbnailUrl : null,
          note: [v.channel?.displayName || v.account?.displayName, v.licence?.label || 'Licence non indiquée'].filter(Boolean).join(' · '),
          downloadable: !!p.file,
          files: p.file ? [{ name: safeName(title, p.file.res), size: p.file.size, url: p.file.url }] : [],
          streamUrl: p.stream
        });
      });
      return out;
    });
  }
};
