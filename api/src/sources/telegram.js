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
    const url = `https://t.me/s/${name}${query ? `?q=${encodeURIComponent(query)}` : ''}`;
    const html = await cached(`tgs:${name}:${query.toLowerCase()}`, 300, () => safeFetchText(url, { maxBytes: 3_000_000 }));
    const total = String(html).split('tgme_widget_message_wrap').length - 1;
    const playable = parseChannelHtml(html);
    // Diagnostic (visible dans Admin → Sources → Tester) : sans mot-clé, une page vide a toujours une cause.
    if (!query && !total) {
      throw httpError(400, 'Aperçu web indisponible : Telegram ne l’offre que pour les CANAUX publics (pas les groupes).');
    }
    if (!query && !playable.length) {
      throw httpError(400, `${total} message(s) trouvé(s) mais aucune vidéo ni aucun document.`);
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
