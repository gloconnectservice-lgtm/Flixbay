import { cached } from '../db.js';
import { httpError, safeFetchText } from './safe.js';

// Source « Telegram » SANS bot : lit l'aperçu web public d'un canal ou groupe PUBLIC
// (https://t.me/s/NOM). Aucune clé, aucune variable Render.
// Limites : le canal doit être public ; seuls les messages dont la vidéo est visible
// dans l'aperçu web sont proposés (Telegram n'y expose pas toujours les gros fichiers).

const NAME = /^[A-Za-z][A-Za-z0-9_]{3,31}$/;

// Accepte : @nom, nom, https://t.me/nom, https://t.me/s/nom
export function channelName(v) {
  let s = String(v || '').trim();
  if (/t\.me\/(\+|joinchat)/i.test(s) || /^-?\d{5,}$/.test(s)) {
    throw httpError(400, 'Groupe privé : impossible sans bot. Utilisez le lien public du canal (t.me/nom).');
  }
  s = s.replace(/^https?:\/\//i, '').replace(/^t\.me\/(s\/)?/i, '').replace(/^@/, '').split(/[/?#]/)[0];
  if (!NAME.test(s)) throw httpError(400, 'Lien invalide : saisissez par exemple https://t.me/moncanal ou @moncanal');
  return s;
}

const decode = (s) =>
  String(s || '')
    .replace(/<br\s*\/?>/gi, ' ')
    .replace(/<[^>]+>/g, '')
    .replace(/&amp;/g, '&').replace(/&lt;/g, '<').replace(/&gt;/g, '>')
    .replace(/&quot;/g, '"').replace(/&#0?39;/g, "'").replace(/&nbsp;/g, ' ')
    .replace(/\s+/g, ' ').trim();
const attrUrl = (u) => (u ? String(u).replace(/&amp;/g, '&') : null);
const https = (u) => (typeof u === 'string' && u.startsWith('https://') ? u : null);
// t.me/s/NOM ignore tout paramètre ?q= : il faut filtrer nous-mêmes les résultats par mot-clé,
// comme le font déjà les autres connecteurs (voir matches() dans connectors.js).
const normLoose = (s) => String(s || '').toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, '');
const matchesQuery = (q, ...fields) => {
  const words = normLoose(q).split(/\s+/).filter(Boolean);
  if (!words.length) return true;
  const hay = normLoose(fields.join(' '));
  return words.every((w) => hay.includes(w));
};

// Lit la page HTML de l'aperçu et renvoie les messages (du plus récent au plus ancien).
// - video / audio : lien direct visible dans l'aperçu (lecture + téléchargement dans l'appli)
// - sinon, si le message contient une vidéo ou un document : on le garde quand même
//   (external = true) : il s'ouvrira dans Telegram, où le téléchargement fonctionne.
export function parseChannelHtml(html) {
  const parts = String(html).split('tgme_widget_message_wrap').slice(1);
  const out = [];
  for (const part of parts) {
    const post = (part.match(/data-post="([^"]+)"/) || [])[1];
    if (!post) continue;
    const video = https(attrUrl((part.match(/<video[^>]*\ssrc="([^"]+)"/) || [])[1]));
    const audio = https(attrUrl((part.match(/<audio[^>]*\ssrc="([^"]+)"/) || [])[1]));
    const thumb = https(attrUrl((part.match(/tgme_widget_message_(?:video_thumb|roundvideo_thumb)[^>]*background-image:url\('([^']+)'\)/) || [])[1]));
    const text = decode((part.match(/tgme_widget_message_text[^>]*>([\s\S]*?)<\/div>/) || [])[1]);
    const docTitle = decode((part.match(/tgme_widget_message_document_title[^>]*>([\s\S]*?)<\/div>/) || [])[1]);
    const date = (part.match(/<time[^>]*datetime="([^"]+)"/) || [])[1] || '';
    const hasMedia = /tgme_widget_message_(?:video_player|roundvideo_player|document_wrap|video_wrap|audio_player)/.test(part);
    if (!video && !audio && !hasMedia) continue;
    out.push({ post, video, audio, thumb, text, docTitle, date, external: !video && !audio });
  }
  return out.reverse();
}


// Recherche sur TOUT l'historique du canal : on suit la pagination de l'aperçu public
// (?before=<id du plus ancien message vu>), page après page, jusqu'à avoir 20 résultats,
// atteindre le début du canal, MAX_PAGES pages ou BUDGET_MS millisecondes
// (le serveur coupe un connecteur à 7 s : mieux vaut rendre un résultat partiel que rien).
// On envoie aussi ?q= : si Telegram le prend en compte, la recherche se fait sur tout le canal
// côté Telegram ; sinon, nos filtres par mot-clé s'appliquent aux pages parcourues.
const MAX_PAGES = 15;
const BUDGET_MS = 5500;
const postNums = (html) => [...String(html).matchAll(/data-post="[^"/]+\/(\d+)"/g)].map((m) => Number(m[1]));

async function searchWholeChannel(name, query) {
  const found = [];
  const seen = new Set();
  const t0 = Date.now();
  let before = null;
  for (let page = 0; page < MAX_PAGES && Date.now() - t0 < BUDGET_MS; page++) {
    const url = `https://t.me/s/${name}?q=${encodeURIComponent(query)}${before ? `&before=${before}` : ''}`;
    let html;
    try {
      html = await safeFetchText(url, { maxBytes: 3_000_000 });
    } catch (e) {
      if (page === 0) throw e; // la première page doit répondre, les suivantes sont un bonus
      break;
    }
    const nums = postNums(html);
    if (!nums.length) break;
    for (const m of parseChannelHtml(html)) {
      if (!seen.has(m.post) && matchesQuery(query, m.text, m.docTitle)) {
        seen.add(m.post);
        found.push(m);
      }
    }
    const oldest = Math.min(...nums);
    if (found.length >= 20 || oldest <= 1 || oldest === before) break;
    before = oldest;
  }
  return found;
}

export const telegram = {
  meta: {
    auto: false,
    label: 'Telegram (canal public à moi)',
    valueLabel: 'Lien du canal public',
    valueHint: 'https://t.me/moncanal',
    valueRequired: true,
    env: [],
    streamOnly: false
  },
  async validate(v) {
    return channelName(v);
  },
  async search(source, q) {
    const name = channelName(source.value);
    const query = String(q || '').trim().slice(0, 100);
    let playable;
    if (query) {
      // Mot-clé : on fouille tout le canal (voir searchWholeChannel)
      playable = await cached(`tgs2:${name}:${query.toLowerCase()}`, 300, () => searchWholeChannel(name, query));
    } else {
      // Sans mot-clé (bouton « Tester » de l'admin) : dernière page + diagnostic
      const url = `https://t.me/s/${name}`;
      const html = await cached(`tgs:${name}:`, 300, () => safeFetchText(url, { maxBytes: 3_000_000 }));
      const total = String(html).split('tgme_widget_message_wrap').length - 1;
      playable = parseChannelHtml(html);
      if (!total) {
        throw httpError(400, 'Aperçu web indisponible : Telegram ne l’offre que pour les CANAUX publics (pas les groupes).');
      }
      if (!playable.length) {
        throw httpError(400, `${total} message(s) trouvé(s) mais aucune vidéo ni aucun document.`);
      }
    }
    return playable
      .filter((m) => matchesQuery(query, m.text, m.docTitle))
      .slice(0, 20)
      .map((m) => {
        const file = m.video || m.audio;
        const num = m.post.split('/').pop();
        const base = {
          ref: m.post,
          kind: m.audio ? 'audio' : 'video',
          title: (m.text || m.docTitle || `Vidéo ${num}`).slice(0, 120),
          year: m.date ? String(new Date(m.date).getFullYear()) : '',
          poster: m.thumb,
          pop: 0
        };
        if (m.external) {
          // Pas de lien direct dans l'aperçu : le film s'affiche et s'ouvre dans Telegram.
          return { ...base, note: 'Ouvrir dans Telegram pour lire ou télécharger', downloadable: false, externalUrl: `https://t.me/${m.post}` };
        }
        return {
          ...base,
          note: source.license || 'Contenu de l’administrateur',
          downloadable: true,
          files: [{ name: `${name}_${num}.${m.video ? 'mp4' : 'mp3'}`, size: 0, url: file }],
          streamUrl: file
        };
      });
  }
};
