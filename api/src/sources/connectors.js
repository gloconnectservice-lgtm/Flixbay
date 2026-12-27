import { XMLParser } from 'fast-xml-parser';
import { searchFree } from '../services/archive.js';
import { cached } from '../db.js';
import { assertPublicHttps, assertAllowedUrl, allowedSchemes, safeFetchText, httpError } from './safe.js';
import { moviebox } from './moviebox.js';
import { telegram } from './telegram.js';
import { youtubeScraper } from './youtube_scraper.js';
import { peertube } from './peertube.js';
import { dailymotion } from './dailymotion.js';
import { customApi } from './custom_api.js';
import { guard, spend } from '../traffic.js';

// Chaque connecteur a la même forme :
//   meta     : description pour le formulaire d'administration
//   validate : vérifie la valeur saisie (lien, identifiant)
//   search   : renvoie des résultats au format commun
//              { ref, kind, title, year, poster, note, downloadable, files[], streamUrl, youtubeId, detailId }
// Ajouter un nouveau type de source = ajouter un objet ici.

const UA = 'Flixbay/1.0 (contact: gloconnectservice@gmail.com)';
const arr = (v) => (v == null ? [] : Array.isArray(v) ? v : [v]);
const txt = (v) => (v == null ? '' : typeof v === 'object' ? String(v['#text'] ?? '') : String(v));
const norm = (s) => String(s || '').toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, '');
const isHttps = (u) => typeof u === 'string' && u.startsWith('https://');
// Protocole autorisé pour cette source (https toujours ; http, ftp, rtmp, rtsp si cochés par l'administrateur)
const urlOk = (src, u) => {
  try {
    return allowedSchemes(src).has(new URL(String(u)).protocol.replace(':', ''));
  } catch {
    return false;
  }
};
// Adresse téléchargeable par l'application : http(s) uniquement.
// Le gestionnaire de téléchargements (app/lib/core/downloads.dart) ne sait pas
// gérer le FTP : un fichier FTP marqué "téléchargeable" échouerait à coup sûr.
// RTMP et RTSP restent des flux : lecture seule, jamais téléchargeables.
const fileOk = (src, u) => urlOk(src, u) && /^https?:/i.test(String(u));
// Bandes dessinées / webtoons : fichiers .cbz (archive d'images) ou liste de pages (images)
const COMIC_FILE = /\.cbz(?:[?#].*)?$/i;
const pagesOf = (src, v) =>
  arr(v)
    .map((p) => (typeof p === 'string' ? p : p?.url))
    .filter((u) => typeof u === 'string' && /^https?:\/\//i.test(u) && urlOk(src, u))
    .slice(0, 300);
const pickKind = (k, pages, files) =>
  ['video', 'audio', 'podcast', 'comic', 'webtoon'].includes(k)
    ? k
    : pages.length || files.some((f) => COMIC_FILE.test(f.name || f.url || ''))
      ? 'comic'
      : 'video';
const yearOf = (d) => {
  const t = Date.parse(d);
  return Number.isFinite(t) ? String(new Date(t).getFullYear()) : '';
};
const matches = (q, ...fields) => {
  const words = norm(q).split(/\s+/).filter(Boolean);
  if (!words.length) return true;
  const hay = norm(fields.join(' '));
  return words.every((w) => hay.includes(w));
};
const ccLabel = (url) => {
  const m = String(url || '').match(/licenses\/([a-z-]+)\/([\d.]+)/i);
  if (m) return `CC ${m[1].toUpperCase()} ${m[2]}`;
  return /publicdomain/i.test(url || '') ? 'Domaine public' : '';
};
const fileName = (url, fallback) => {
  try {
    const n = decodeURIComponent(new URL(url).pathname.split('/').pop() || '');
    return n ? n.slice(0, 120) : fallback;
  } catch {
    return fallback;
  }
};
async function getJson(url) {
  const res = await fetch(url, {
    headers: { 'User-Agent': UA, Accept: 'application/json' },
    signal: AbortSignal.timeout(6000)
  });
  if (!res.ok) throw new Error(`La source répond avec l’erreur ${res.status}`);
  return res.json();
}

// ---------- Internet Archive (licences libres uniquement) ----------
const internetArchive = {
  meta: { auto: true, label: 'Internet Archive', valueLabel: 'Collection (facultatif)', valueHint: 'ex. feature_films', valueRequired: false, env: [], streamOnly: false },
  async validate(v) {
    if (v && !/^[A-Za-z0-9._-]{1,100}$/.test(v)) throw httpError(400, 'Identifiant de collection invalide');
    return v || '';
  },
  async search(source, q) {
    const items = await searchFree(q, source.value || '');
    return items.map((it) => ({
      ref: it.id, kind: 'video', title: it.title, year: it.year, poster: it.poster,
      note: it.note, downloadable: true, detailId: it.id, pop: it.pop
    }));
  }
};

// ---------- Wikimedia Commons (vidéos libres) ----------
const commons = {
  meta: { auto: true, label: 'Wikimedia Commons', valueLabel: 'Catégorie (facultatif)', valueHint: 'ex. Short films', valueRequired: false, env: [], streamOnly: false },
  async validate(v) {
    const c = String(v || '').replace(/^Category:/i, '').trim();
    if (c && !/^[\p{L}\p{N} _,'()-]{1,120}$/u.test(c)) throw httpError(400, 'Nom de catégorie invalide');
    return c;
  },
  async search(source, q) {
    const term = [q, source.value ? `incategory:"${source.value}"` : '', 'filetype:video'].filter(Boolean).join(' ');
    const u = new URL('https://commons.wikimedia.org/w/api.php');
    const params = {
      action: 'query', format: 'json', generator: 'search', gsrsearch: term, gsrnamespace: '6',
      gsrlimit: '20', prop: 'imageinfo', iiprop: 'url|size|mime|extmetadata', iiurlwidth: '320',
      iiextmetadatafilter: 'LicenseShortName'
    };
    for (const [k, v] of Object.entries(params)) u.searchParams.set(k, v);
    const j = await getJson(u);
    const pages = Object.values(j.query?.pages || {}).sort((a, b) => (a.index || 0) - (b.index || 0));
    const out = [];
    for (const pg of pages) {
      const ii = pg.imageinfo?.[0];
      if (!ii || !/^video\/(webm|mp4)/.test(ii.mime || '') || !isHttps(ii.url)) continue;
      const license = ii.extmetadata?.LicenseShortName?.value || '';
      if (/-NC/i.test(license)) continue; // usage commercial interdit : exclu
      out.push({
        ref: String(pg.pageid),
        kind: 'video',
        title: String(pg.title).replace(/^File:/, '').replace(/\.[a-z0-9]+$/i, '').replace(/_/g, ' '),
        year: '',
        poster: isHttps(ii.thumburl) ? ii.thumburl : null,
        note: license,
        downloadable: true,
        files: [{ name: fileName(ii.url, `${pg.pageid}.webm`), size: Number(ii.size) || 0, url: ii.url }],
        streamUrl: ii.url
      });
    }
    return out;
  }
};

// ---------- Flux RSS / podcasts ----------
const parser = new XMLParser({ ignoreAttributes: false, attributeNamePrefix: '@_', textNodeName: '#text',
  // Les flux Radio France dépassent la limite par défaut de 1000 entités
  processEntities: { enabled: true, maxTotalExpansions: 200000, maxExpandedLength: 5000000 } });

async function loadRss(url) {
  return cached(`rss:${url}`, 900, async () => {
    const xml = await safeFetchText(url, { maxBytes: 5_000_000 });
    const ch = parser.parse(xml)?.rss?.channel;
    if (!ch) throw httpError(400, 'Flux RSS non reconnu');
    const chImg = ch['itunes:image']?.['@_href'] || ch.image?.url || null;
    return arr(ch.item)
      .slice(0, 100)
      .map((it) => {
        const enc = arr(it.enclosure)[0];
        return {
          title: txt(it.title).slice(0, 200),
          desc: txt(it.description).replace(/<[^>]+>/g, ' ').slice(0, 300),
          year: yearOf(txt(it.pubDate)),
          poster: it['itunes:image']?.['@_href'] || chImg,
          url: enc?.['@_url'] || null,
          type: String(enc?.['@_type'] || ''),
          size: Number(enc?.['@_length']) || 0
        };
      })
      .filter((i) => i.title);
  });
}

const rss = {
  meta: { auto: false, label: 'Flux RSS / podcast', valueLabel: 'Adresse du flux (https)', valueHint: 'https://exemple.com/flux.xml', valueRequired: true, env: [], streamOnly: false },
  async validate(v) {
    await assertPublicHttps(v);
    return v;
  },
  async search(source, q) {
    const items = await loadRss(source.value);
    return items
      .filter((i) => matches(q, i.title, i.desc))
      .slice(0, 20)
      .map((i, n) => {
        const ok = fileOk(source, i.url);
        return {
          ref: `${n}-${i.title.slice(0, 24)}`,
          kind: i.type.startsWith('video') ? 'video' : 'podcast',
          title: i.title, year: i.year,
          poster: isHttps(i.poster) ? i.poster : null,
          note: source.license, downloadable: ok,
          files: ok ? [{ name: fileName(i.url, 'episode.mp3'), size: i.size, url: i.url }] : [],
          streamUrl: urlOk(source, i.url) ? i.url : null
        };
      });
  }
};

// ---------- Section Feuilletons : flux RSS vidéo ou audio, affichés dans leur propre section ----------
const seriesFeed = {
  meta: { ...rss.meta, label: 'Feuilletons (flux RSS vidéo / audio)' },
  validate: rss.validate,
  async search(source, q) {
    return (await rss.search(source, q)).map((h) => ({ ...h, kind: 'series' }));
  }
};

// ---------- Catalogue partenaire (JSON au format Flixbay) ----------
const partner = {
  meta: { auto: false, label: 'Catalogue partenaire (JSON)', valueLabel: 'Adresse du catalogue (https)', valueHint: 'https://partenaire.com/flixbay.json', valueRequired: true, env: [], streamOnly: false },
  async validate(v) {
    await assertPublicHttps(v);
    return v;
  },
  async search(source, q) {
    const data = await cached(`partner:${source.value}`, 900, async () =>
      JSON.parse(await safeFetchText(source.value, { maxBytes: 3_000_000 }))
    );
    return arr(data.items)
      .slice(0, 300)
      .filter((it) => it && matches(q, it.title, it.description))
      .slice(0, 20)
      .map((it, n) => {
        const files = arr(it.files)
          .filter((f) => f && fileOk(source, f.url))
          .map((f) => ({ name: String(f.name || 'fichier').slice(0, 120), size: Number(f.size) || 0, url: f.url }));
        const pages = pagesOf(source, it.pages);
        return {
          ref: String(it.id ?? n),
          kind: pickKind(it.kind, pages, files),
          title: String(it.title || '').slice(0, 200),
          year: String(it.year || ''),
          poster: isHttps(it.poster) ? it.poster : null,
          note: String(it.license || source.license || '').slice(0, 100),
          downloadable: it.downloadable === true && (files.length > 0 || pages.length > 0),
          files,
          pages,
          streamUrl: urlOk(source, it.stream_url) ? it.stream_url : pages.length ? null : files[0]?.url || null
        };
      });
  }
};

// ---------- Radios en direct (lecture seule) ----------
const radio = {
  meta: { auto: true, label: 'Radios en direct', valueLabel: 'Code pays (facultatif)', valueHint: 'ex. BJ, SN, CI', valueRequired: false, env: [], streamOnly: true },
  async validate(v) {
    const c = String(v || '').trim().toUpperCase();
    if (c && !/^[A-Z]{2}$/.test(c)) throw httpError(400, 'Code pays sur 2 lettres');
    return c;
  },
  async search(source, q) {
    const u = new URL('https://de1.api.radio-browser.info/json/stations/search');
    if (q) u.searchParams.set('name', q);
    if (source.value) u.searchParams.set('countrycode', source.value);
    u.searchParams.set('limit', '30');
    u.searchParams.set('hidebroken', 'true');
    u.searchParams.set('order', 'clickcount');
    u.searchParams.set('reverse', 'true');
    // Mémorisé 12 h : avant, chaque accueil relançait 4 recherches de radios sans aucun cache.
    const list = await cached(`rb:${u.search}`, 12 * 3600, async () => {
      await guard('radios');
      const j = await getJson(u);
      spend('radio', JSON.stringify(j).length);
      return j;
    });
    return arr(list)
      .filter((s) => isHttps(s.url_resolved))
      .slice(0, 15)
      .map((s) => ({
        ref: String(s.stationuuid),
        kind: 'radio',
        title: String(s.name || '').trim().slice(0, 120),
        year: '',
        // Certaines stations ont pour logo l'icône de Facebook : on l'ignore (l'appli met une icône de radio).
        poster: isHttps(s.favicon) && !/facebook|fbcdn|fbsbx|fb\.com/i.test(s.favicon) ? s.favicon : null,
        note: [s.country, s.codec ? `${s.codec} ${s.bitrate || ''}k` : ''].filter(Boolean).join(' • '),
        downloadable: false,
        streamUrl: s.url_resolved
      }));
  }
};

// ---------- Jamendo (musique, clé requise) ----------
const jamendo = {
  meta: { auto: true, label: 'Jamendo (musique)', valueLabel: '', valueHint: '', valueRequired: false, env: ['JAMENDO_CLIENT_ID'], streamOnly: false },
  async validate() {
    return '';
  },
  async search(source, q) {
    const id = process.env.JAMENDO_CLIENT_ID;
    if (!id) throw httpError(400, 'Clé manquante : ajoutez JAMENDO_CLIENT_ID dans Render');
    const u = new URL('https://api.jamendo.com/v3.0/tracks/');
    u.searchParams.set('client_id', id);
    u.searchParams.set('format', 'json');
    u.searchParams.set('limit', '15');
    u.searchParams.set('order', 'popularity_total');
    u.searchParams.set('audiodlallowed', 'true');
    if (q) u.searchParams.set('search', q);
    const j = await getJson(u);
    return arr(j.results)
      .map((t) => {
        const lic = String(t.license_ccurl || '');
        if (/-nc/i.test(lic)) return null; // usage commercial interdit : exclu
        const dl = isHttps(t.audiodownload) ? t.audiodownload : null;
        return {
          ref: String(t.id),
          kind: 'audio',
          title: `${t.name} — ${t.artist_name}`.slice(0, 200),
          year: String(t.releasedate || '').slice(0, 4),
          poster: isHttps(t.image) ? t.image : null,
          note: ccLabel(lic),
          downloadable: t.audiodownload_allowed === true && !!dl,
          files: dl ? [{ name: `${t.id}.mp3`, size: 0, url: dl }] : [],
          streamUrl: isHttps(t.audio) ? t.audio : null
        };
      })
      .filter(Boolean);
  }
};

// ---------- Chaîne YouTube (lecture seule) ----------
// Accepte le lien de la chaîne (youtube.com/@nom ou /channel/UC…) ou l'identifiant UC….
// Sans clé : lit le flux public de la chaîne (15 dernières vidéos). Avec YOUTUBE_API_KEY : 50 dernières.
const YT_ID = /^UC[A-Za-z0-9_-]{22}$/;
const YT_RESERVED = /^(watch|playlist|results|feed|shorts|embed|channel|live|hashtag)$/i;
const safeDecode = (t) => {
  try {
    return decodeURIComponent(t);
  } catch {
    return t;
  }
};
// Interroge l'API officielle (1 point de quota). Renvoie l'identifiant UC… ou null.
async function ytLookup(param, value) {
  const key = process.env.YOUTUBE_API_KEY;
  if (!key) return null;
  try {
    const u = new URL('https://www.googleapis.com/youtube/v3/channels');
    u.searchParams.set('part', 'id');
    u.searchParams.set(param, value);
    u.searchParams.set('key', key);
    const id = (await getJson(u)).items?.[0]?.id;
    return id && YT_ID.test(id) ? id : null;
  } catch (e) {
    // 400 = clé invalide ; 403 = API non activée / clé restreinte / quota dépassé
    console.warn(`[youtube] API ${param}=${value} : ${e.message}`);
    return null;
  }
}
// Dernier recours : lire la page publique de la chaîne.
async function ytFromPage(path) {
  try {
    // Depuis un serveur européen, YouTube renvoie une page de consentement sans identifiant de chaîne :
    // on envoie les cookies de consentement pour obtenir la vraie page.
    const res = await fetch(`https://www.youtube.com/${encodeURI(path)}`, {
      headers: {
        'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Safari/537.36',
        'Accept-Language': 'fr-FR,fr;q=0.9,en;q=0.8',
        Cookie: 'CONSENT=YES+1; SOCS=CAI'
      },
      redirect: 'follow',
      signal: AbortSignal.timeout(8000)
    });
    const html = (await res.text()).slice(0, 3_000_000);
    const m = html.match(/"(?:channelId|externalId)":"(UC[A-Za-z0-9_-]{22})"/) || html.match(/channel_id=(UC[A-Za-z0-9_-]{22})/);
    if (m) return m[1];
  } catch (e) {
    console.warn(`[youtube] page ${path} : ${e.message}`);
  }
  throw httpError(400, 'Chaîne introuvable. Collez plutôt le lien de la forme youtube.com/channel/UC… (menu de la chaîne → Partager).');
}
async function resolveYoutubeHandle(handle) {
  return (await ytLookup('forHandle', handle)) || ytFromPage(handle);
}
// Anciens liens : youtube.com/user/NOM, youtube.com/c/NOM ou youtube.com/NOM
async function resolveYoutubeLegacy(kind, name) {
  if (kind === 'user') {
    const byUser = await ytLookup('forUsername', name);
    if (byUser) return byUser;
  }
  return (await ytLookup('forHandle', `@${name}`)) || ytFromPage(kind ? `${kind}/${name}` : name);
}
export function parseYoutubeFeed(xml) {
  const dec = (t) => String(t || '').replace(/&amp;/g, '&').replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&quot;/g, '"').replace(/&#0?39;/g, "'");
  return String(xml)
    .split('<entry>')
    .slice(1)
    .map((e) => ({
      id: (e.match(/<yt:videoId>([^<]+)<\/yt:videoId>/) || [])[1],
      title: dec((e.match(/<title>([^<]*)<\/title>/) || [])[1]).slice(0, 200),
      date: (e.match(/<published>([^<]+)<\/published>/) || [])[1] || '',
      poster: (e.match(/<media:thumbnail[^>]*\burl="([^"]+)"/) || [])[1] || null
    }))
    .filter((i) => i.id && i.title);
}
// Chaque chaîne n'est relue qu'une fois toutes les 6 h (avant : 30 min). Le fil d'accueil, lui, est
// recomposé plus souvent à partir de ces mémoires, sans aucun téléchargement.
const YT_CHANNEL_TTL = 6 * 3600;
// Dernières vidéos d'une chaîne (API officielle si YOUTUBE_API_KEY, sinon flux public).
// Si l'API échoue (clé invalide, quota, 403), on retombe sur le flux public. Mémorisées 30 minutes.
export async function ytLatest(channelId) {
  const key = process.env.YOUTUBE_API_KEY;
  return cached(`yt:${channelId}`, YT_CHANNEL_TTL, async () => {
    await guard('chaînes YouTube');
    if (key) {
      try {
        const u = new URL('https://www.googleapis.com/youtube/v3/playlistItems');
        u.searchParams.set('part', 'snippet');
        u.searchParams.set('playlistId', `UU${channelId.slice(2)}`);
        u.searchParams.set('maxResults', '15'); // avant : 50 (inutile, l'accueil n'en garde que 8)
        // Ne demander que les champs utilisés : réponse environ 10 fois plus légère
        u.searchParams.set('fields', 'items(snippet(title,publishedAt,resourceId/videoId,thumbnails/medium/url))');
        u.searchParams.set('key', key);
        const j = await getJson(u);
        spend('youtube', JSON.stringify(j).length);
        const items = arr(j.items)
          .map((i) => ({
            id: i.snippet?.resourceId?.videoId,
            title: String(i.snippet?.title || '').slice(0, 200),
            date: i.snippet?.publishedAt || '',
            poster: i.snippet?.thumbnails?.medium?.url || null
          }))
          .filter((i) => i.id);
        if (items.length) return items;
      } catch (e) {
        console.warn(`[youtube] API playlistItems ${channelId} : ${e.message} -> flux public`);
      }
    }
    const xml = await safeFetchText(`https://www.youtube.com/feeds/videos.xml?channel_id=${channelId}`, { maxBytes: 2_000_000 });
    spend('youtube', xml.length);
    return parseYoutubeFeed(xml);
  });
}
const youtube = {
  meta: { auto: true, label: 'Chaîne YouTube (lecture seule)', valueLabel: 'Lien de la chaîne', valueHint: 'https://www.youtube.com/@machaine', valueRequired: true, env: [], streamOnly: true },
  async validate(v) {
    const s = safeDecode(String(v || '').trim());
    if (YT_ID.test(s)) return s;
    const ch = s.match(/youtube\.com\/channel\/(UC[A-Za-z0-9_-]{22})/);
    if (ch) return ch[1];
    const h = s.match(/(?:youtube\.com\/)?(@[^\s/?#]{2,60})/);
    if (h) return resolveYoutubeHandle(h[1]);
    const l = s.match(/youtube\.com\/(?:(user|c)\/)?([^\s/?#@][^\s/?#]{1,60})/);
    if (l && !YT_RESERVED.test(l[2])) return resolveYoutubeLegacy(l[1] || '', l[2]);
    throw httpError(400, 'Lien invalide : collez le lien de votre chaîne (youtube.com/@nom ou youtube.com/channel/UC…).');
  },
  async search(source, q) {
    const items = await ytLatest(source.value);
    return items
      .filter((i) => matches(q, i.title))
      .slice(0, 15)
      .map((i) => ({
        ref: i.id, kind: 'youtube', title: i.title, year: yearOf(i.date),
        poster: i.poster, note: '', downloadable: false, youtubeId: i.id
      }));
  }
};

// ---------- Recherche YouTube officielle (lecture seule) ----------
// Cherche un film ou une vidéo longue par son titre avec l'API officielle de YouTube.
// Quota gratuit par défaut : environ 100 recherches par jour (à vérifier dans la console Google).
// On garde donc une marge (80 par jour), et chaque recherche est mémorisée 24 h.
const YT_MAX_SEARCHES_PER_DAY = 80;
let ytBudget = { day: '', used: 0 };
const ytDecode = (t) =>
  String(t || '').replace(/&amp;/g, '&').replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&quot;/g, '"').replace(/&#0?39;/g, "'");
const youtubeSearch = {
  meta: { auto: true, label: 'Recherche YouTube (officielle)', valueLabel: '', valueHint: '', valueRequired: false, env: ['YOUTUBE_API_KEY'], streamOnly: true },
  async validate() {
    return '';
  },
  async search(source, q) {
    const key = process.env.YOUTUBE_API_KEY;
    if (!key) throw httpError(400, 'Clé manquante : ajoutez YOUTUBE_API_KEY dans Render');
    const term = String(q || '').trim();
    if (term.length < 3) return [];
    const items = await cached(`ytsearch:${term.toLowerCase()}`, 86400, async () => {
      const day = new Date().toISOString().slice(0, 10);
      if (ytBudget.day !== day) ytBudget = { day, used: 0 };
      if (ytBudget.used >= YT_MAX_SEARCHES_PER_DAY) throw httpError(429, 'Limite de recherches YouTube atteinte pour aujourd’hui');
      ytBudget.used++;
      const u = new URL('https://www.googleapis.com/youtube/v3/search');
      u.searchParams.set('part', 'snippet');
      u.searchParams.set('type', 'video');
      u.searchParams.set('q', term);
      u.searchParams.set('maxResults', '12');
      u.searchParams.set('videoEmbeddable', 'true'); // seulement les vidéos lisibles dans une autre appli
      u.searchParams.set('videoDuration', 'long'); // plus de 20 minutes : films, épisodes, documentaires
      u.searchParams.set('safeSearch', 'moderate');
      u.searchParams.set('regionCode', 'FR');
      u.searchParams.set('relevanceLanguage', 'fr');
      u.searchParams.set('key', key);
      const j = await getJson(u);
      return arr(j.items)
        .map((i) => ({
          id: i.id?.videoId,
          title: ytDecode(i.snippet?.title).slice(0, 200),
          channel: ytDecode(i.snippet?.channelTitle).slice(0, 80),
          date: i.snippet?.publishedAt || '',
          poster: i.snippet?.thumbnails?.medium?.url || null
        }))
        .filter((i) => i.id && i.title);
    });
    return items.slice(0, 10).map((i) => ({
      ref: i.id, kind: 'youtube', title: i.title, year: yearOf(i.date),
      poster: i.poster, note: i.channel, downloadable: false, youtubeId: i.id
    }));
  }
};

// ---------- Lien direct (n'importe quel fichier, https par défaut) ----------
const AUDIO_EXT = /\.(mp3|m4a|aac|ogg|oga|opus|flac|wav)$/i;
const directLink = {
  meta: { auto: false, label: 'Lien direct (fichier)', valueLabel: 'Adresse du fichier', valueHint: 'https://exemple.com/fichier.mp4', valueRequired: true, env: [], streamOnly: false },
  async validate(v, src) {
    await assertAllowedUrl(v, src);
    return v;
  },
  async search(source, q) {
    const url = source.value;
    const name = fileName(url, 'fichier');
    const title = name.replace(/\.[a-z0-9]{1,5}$/i, '').replace(/[_+]+/g, ' ').trim() || source.name;
    if (!matches(q, title, source.name)) return [];
    const dl = fileOk(source, url);
    return [{
      ref: '0',
      kind: COMIC_FILE.test(name) ? 'comic' : AUDIO_EXT.test(name) ? 'audio' : 'video',
      title, year: '', poster: null, note: source.license || '',
      downloadable: dl,
      files: dl ? [{ name, size: 0, url }] : [],
      streamUrl: COMIC_FILE.test(name) || !urlOk(source, url) ? null : url
    }];
  }
};


// ---------- Playlists M3U (liste de chaînes TV / radios) ----------
// .m3u8 = un flux unique ; .m3u = une liste de chaînes (format utilisé par iptv-org, etc.)
const PLAYLIST_EXT = /\.m3u(?:[?#].*)?$/i;
function parseM3u(text) {
  const out = [];
  let cur = null;
  for (const raw of String(text).split(/\r?\n/)) {
    const line = raw.trim();
    if (!line) continue;
    if (line.startsWith('#EXTINF')) {
      const name = line.includes(',') ? line.slice(line.lastIndexOf(',') + 1).trim() : '';
      const attr = (k) => (line.match(new RegExp(`${k}="([^"]*)"`, 'i')) || [])[1] || '';
      cur = { name: name || attr('tvg-name'), logo: attr('tvg-logo'), group: attr('group-title') };
    } else if (cur && /^#EXTVLCOPT:/i.test(line)) {
      // Certaines chaînes exigent un « Referer » ou un « User-Agent » : on les garde pour le lecteur
      const m = /^#EXTVLCOPT:\s*http-(referrer|referer|user-agent)\s*=\s*(.+)$/i.exec(line);
      if (m) {
        if (/user-agent/i.test(m[1])) cur.ua = m[2].trim().slice(0, 300);
        else cur.ref = m[2].trim().slice(0, 500);
      }
    } else if (!line.startsWith('#') && cur) {
      out.push({ ...cur, url: line });
      cur = null;
    }
  }
  return out;
}
// L'adresse de lecture porte ces en-têtes après un « # » (jamais envoyé au site) : #ref=…&ua=…
const withHeaders = (c) => {
  const q = [];
  if (c.ref) q.push(`ref=${encodeURIComponent(c.ref)}`);
  if (c.ua) q.push(`ua=${encodeURIComponent(c.ua)}`);
  return q.length ? `${c.url}#${q.join('&')}` : c.url;
};
// Qualité annoncée dans le nom : « Africa 24 (1080p) » -> 1080 (0 si absente)
const qualityOf = (n) => Number((String(n).match(/\((\d{3,4})p\)/i) || [])[1]) || 0;
const baseName = (n) => String(n).replace(/\s*\(\d{3,4}p\)/gi, '').replace(/\s*\[[^\]]*\]/g, '').replace(/\s+/g, ' ').trim();

// Playlists M3U : relues au plus 1 fois par jour (24 h en base) et gardées 1 h en mémoire, pour ne pas
// relire une grosse liste dans MongoDB à chaque accueil. Chaque téléchargement compte dans le budget mensuel.
const PLAYLIST_TTL = 24 * 3600;
const memPlaylists = new Map();
async function playlistList(url) {
  const m = memPlaylists.get(url);
  if (m && m.until > Date.now()) return m.list;
  const list = await cached(`m3u:${url}`, PLAYLIST_TTL, async () => {
    await guard('playlists TV');
    const raw = await safeFetchText(url, { maxBytes: 8_000_000 });
    spend('tv', raw.length);
    return parseM3u(raw).slice(0, 3000);
  });
  memPlaylists.set(url, { list, until: Date.now() + 3600_000 });
  return list;
}

async function playlistHits(source, q, kind) {
  const list = await playlistList(source.value);
  // 1) on écarte les chaînes bloquées géographiquement (elles ne se lisent pas hors de leur pays)
  // 2) une même chaîne existe souvent en plusieurs qualités : on garde la meilleure jusqu'à 720p,
  //    car les flux 1080p font planter le décodeur de nombreux téléphones (erreur MediaCodec).
  const best = new Map();
  for (const c of list) {
    if (!c.name || /geo-?blocked/i.test(c.name) || !urlOk(source, c.url) || !matches(q, c.name, c.group)) continue;
    const key = baseName(c.name).toLowerCase();
    const cur = best.get(key);
    const qa = qualityOf(c.name);
    const better = !cur || (qa <= 720 ? cur.q > 720 || qa > cur.q : cur.q > 720 && qa < cur.q);
    if (better) best.set(key, { ...c, q: qa });
  }
  // Les chaînes de novelas / feuilletons / séries vont dans la section Feuilletons (seulement depuis la TV)
  const sectionOf = (c) =>
    kind === 'tv' && (/novela|feuilleton|soap/i.test(c.name) || /series/i.test(c.group || '')) ? 'series' : kind;
  return [...best.values()]
    .slice(0, 100)
    .map((c, n) => ({
      ref: `${n}-${baseName(c.name).slice(0, 30)}`,
      kind: sectionOf(c),
      title: baseName(c.name).slice(0, 120),
      year: '',
      poster: c.logo && urlOk(source, c.logo) ? c.logo : null,
      note: c.group || source.license || '',
      downloadable: false,
      streamUrl: withHeaders(c)
    }));
}

// ---------- Chaîne de télé / radio ajoutée à la main (flux en direct, lecture seule) ----------
const liveStream = (label, kind, hint) => ({
  meta: { auto: false, label, valueLabel: 'Adresse du flux', valueHint: hint, valueRequired: true, env: [], streamOnly: true },
  async validate(v, src) {
    await assertAllowedUrl(v, src);
    return v;
  },
  async search(source, q) {
    if (!urlOk(source, source.value)) return [];
    // Une playlist .m3u (ex. iptv-org) contient PLUSIEURS chaînes : on les lit une par une.
    if (PLAYLIST_EXT.test(source.value)) return playlistHits(source, q, kind);
    if (!matches(q, source.name)) return [];
    return [{
      ref: '0', kind, title: source.name, year: '', poster: null,
      note: source.license || '', downloadable: false, streamUrl: source.value
    }];
  }
});
const liveTv = liveStream('Chaîne de télévision (flux)', 'tv', 'https://exemple.com/live/chaine.m3u8');
const liveRadio = liveStream('Radio (flux manuel)', 'radio', 'https://exemple.com/radio.mp3');

// ---------- Section 18+ : chaînes adultes, accessibles seulement de 23 h à 8 h ----------
// Le fuseau est celui du Bénin par défaut (variable facultative ADULT_TZ pour en changer).
const ADULT_TZ = process.env.ADULT_TZ || 'Africa/Porto-Novo';
export function adultWindowOpen(now = new Date()) {
  const h = Number(new Intl.DateTimeFormat('en-GB', { hour: 'numeric', hourCycle: 'h23', timeZone: ADULT_TZ }).format(now));
  return h >= 23 || h < 8;
}
const adultBase = liveStream('Chaîne adulte 18+ (flux ou playlist, 23 h–8 h)', 'adult', 'https://exemple.com/playlist.m3u');
const adultTv = {
  meta: adultBase.meta,
  validate: adultBase.validate,
  // En dehors de la plage horaire, le serveur ne renvoie rien : la restriction ne dépend pas de l'appli.
  async search(source, q) {
    return adultWindowOpen() ? adultBase.search(source, q) : [];
  }
};

// ---------- API de catalogue (le site fait la recherche, l'appli affiche les résultats) ----------
// Valeur : adresse https de l'API. Si elle contient {q}, le texte tapé par l'utilisateur y est inséré
// (ex. https://exemple.com/api/search?q={q}). Sans {q}, la liste est lue puis filtrée par l'appli.
// La réponse doit être du JSON : une liste, ou un objet contenant la liste (items, results, data…).
const first = (o, ...keys) => {
  for (const k of keys) if (o && o[k] != null && o[k] !== '') return o[k];
  return undefined;
};
const catalogApi = {
  meta: { auto: false, label: 'API de catalogue (JSON)', valueLabel: 'Adresse de l’API (https, {q} = recherche)', valueHint: 'https://exemple.com/api/search?q={q}', valueRequired: true, env: [], streamOnly: false },
  async validate(v) {
    const host = String(v).replace(/^https:\/\//i, '').split(/[/?#]/)[0];
    if (host.includes('{')) throw httpError(400, '{q} doit se trouver dans le chemin ou les paramètres, pas dans le nom du site');
    await assertPublicHttps(String(v).replace(/\{q\}/g, 'test'));
    return v;
  },
  async search(source, q) {
    const hasQ = source.value.includes('{q}');
    const url = source.value.replace(/\{q\}/g, encodeURIComponent(String(q || '').trim().slice(0, 100)));
    const data = await cached(`api:${url}`, 300, async () =>
      JSON.parse(await safeFetchText(url, { maxBytes: 3_000_000 }))
    );
    const list = Array.isArray(data)
      ? data
      : arr(first(data || {}, 'items', 'results', 'data', 'entries', 'videos', 'movies', 'list'));
    return list
      .slice(0, 300)
      .filter((it) => it && typeof it === 'object')
      .map((it) => ({ it, title: txt(first(it, 'title', 'name')).trim().slice(0, 200) }))
      .filter(({ it, title }) => title && (hasQ || matches(q, title, first(it, 'description') || '')))
      .slice(0, 20)
      .map(({ it, title }, n) => {
        // Fichiers : liste « files » ([{name,size,url}]) ou une seule adresse de téléchargement
        const single = first(it, 'download_url', 'file_url', 'downloadUrl');
        const files = [...arr(it.files), ...(single ? [{ url: single }] : [])]
          .filter((f) => f && fileOk(source, f.url))
          .map((f) => ({ name: String(f.name || fileName(f.url, 'fichier')).slice(0, 120), size: Number(f.size) || 0, url: f.url }));
        const stream = first(it, 'stream_url', 'streamUrl', 'video_url');
        const poster = first(it, 'poster', 'image', 'thumbnail', 'cover');
        const pages = pagesOf(source, first(it, 'pages', 'images'));
        return {
          ref: String(first(it, 'id', 'slug') ?? n).slice(0, 80),
          kind: pickKind(String(first(it, 'kind', 'type') || ''), pages, files),
          title,
          year: String(first(it, 'year') || yearOf(first(it, 'release_date', 'date', 'published') || '')).slice(0, 4),
          poster: isHttps(poster) ? poster : null,
          note: String(first(it, 'license', 'licence') || source.license || '').slice(0, 100),
          downloadable: it.downloadable !== false && (files.length > 0 || pages.length > 0), // autorisé par défaut
          files,
          pages,
          streamUrl: urlOk(source, stream) ? stream : pages.length ? null : files[0]?.url || null
        };
      });
  }
};

// ---------- Page web : extraction des vidéos / audios déclarés dans la page ----------
// Lit uniquement ce que la page expose ouvertement : balises <video>/<audio>/<source>,
// balises Open Graph (og:video), données JSON-LD (VideoObject) et liens vers des fichiers média.
// Ne contourne rien : pas de lecteur protégé, pas de jeton, pas de DRM. Respecte robots.txt.
const decodeEnt = (s) =>
  String(s || '').replace(/&amp;/g, '&').replace(/&quot;/g, '"').replace(/&#0?39;|&apos;/g, "'")
    .replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&nbsp;/g, ' ');
const attr = (tag, name) => {
  const m = String(tag).match(new RegExp(`\\b${name}\\s*=\\s*(?:"([^"]*)"|'([^']*)'|([^\\s>]+))`, 'i'));
  return m ? decodeEnt(m[1] ?? m[2] ?? m[3]) : '';
};
const stripTags = (s) => decodeEnt(String(s || '').replace(/<[^>]+>/g, ' ')).replace(/\s+/g, ' ').trim();
const MEDIA_EXT = /\.(mp4|webm|mkv|mov|m4v|ogv|avi|mp3|m4a|aac|ogg|oga|opus|flac|wav|m3u8|cbz)(?:[?#].*)?$/i;
const LIVE_EXT = /\.(m3u8|mpd)(?:[?#].*)?$/i;

export function extractMedia(html, pageUrl) {
  const abs = (u) => {
    try {
      return new URL(decodeEnt(u), pageUrl).toString();
    } catch {
      return null;
    }
  };
  const found = new Map();
  const add = (u, title, poster) => {
    const url = abs(u);
    if (!url || found.has(url)) return;
    found.set(url, { url, title: String(title || '').trim().slice(0, 200), poster: poster ? abs(poster) : null });
  };
  const meta = (prop) => {
    const m = html.match(new RegExp(`<meta[^>]+(?:property|name)=["']${prop}["'][^>]*>`, 'i'));
    return m ? attr(m[0], 'content') : '';
  };
  const pageTitle = meta('og:title') || stripTags((html.match(/<title[^>]*>([\s\S]*?)<\/title>/i) || [])[1]);
  const pageImage = meta('og:image');

  // 1. Données structurées JSON-LD (VideoObject)
  const walk = (n) => {
    if (Array.isArray(n)) return n.forEach(walk);
    if (!n || typeof n !== 'object') return;
    if ([].concat(n['@type'] || []).includes('VideoObject') && typeof n.contentUrl === 'string') {
      add(n.contentUrl, n.name, [].concat(n.thumbnailUrl || [])[0]);
    }
    Object.values(n).forEach(walk);
  };
  for (const m of html.matchAll(/<script[^>]+application\/ld\+json[^>]*>([\s\S]*?)<\/script>/gi)) {
    try {
      walk(JSON.parse(m[1]));
    } catch {
      /* JSON invalide : ignoré */
    }
  }
  // 2. Open Graph : seulement si c'est un fichier média (pas une page d'intégration)
  for (const p of ['og:video:secure_url', 'og:video:url', 'og:video', 'og:audio']) {
    const v = meta(p);
    if (v && MEDIA_EXT.test(v)) add(v, pageTitle, pageImage);
  }
  // 3. Balises <video> et <audio> (et leurs <source>)
  for (const m of html.matchAll(/<(video|audio)\b[^>]*>[\s\S]*?<\/\1>/gi)) {
    const open = m[0].match(/<(?:video|audio)\b[^>]*>/i)[0];
    const poster = attr(open, 'poster') || pageImage;
    const label = attr(open, 'title') || attr(open, 'aria-label') || pageTitle;
    const srcs = [attr(open, 'src'), ...[...m[0].matchAll(/<source\b[^>]*>/gi)].map((s) => attr(s[0], 'src'))];
    for (const s of srcs.filter(Boolean)) add(s, label, poster);
  }
  // 4. Liens vers des fichiers média
  for (const m of html.matchAll(/<a\b[^>]*>[\s\S]*?<\/a>/gi)) {
    const open = m[0].match(/<a\b[^>]*>/i)[0];
    const href = attr(open, 'href');
    if (href && MEDIA_EXT.test(href)) add(href, stripTags(m[0]) || attr(open, 'title'), null);
  }
  return [...found.values()].slice(0, 100);
}

// robots.txt : la règle la plus précise l'emporte ; l'agent « Flixbay » ou « * » s'applique.
export function robotsAllowedBy(txt, pageUrl) {
  const u = new URL(pageUrl);
  const path = u.pathname + u.search;
  const allow = [];
  const disallow = [];
  let agents = [];
  let inRules = false;
  for (const raw of String(txt || '').split(/\r?\n/)) {
    const line = raw.replace(/#.*/, '').trim();
    const m = line.match(/^([A-Za-z-]+)\s*:\s*(.*)$/);
    if (!m) continue;
    const k = m[1].toLowerCase();
    const v = m[2].trim();
    if (k === 'user-agent') {
      if (inRules) {
        agents = [];
        inRules = false;
      }
      agents.push(v.toLowerCase());
    } else if (k === 'allow' || k === 'disallow') {
      inRules = true;
      if (v && agents.some((a) => a === '*' || a === 'flixbay')) (k === 'allow' ? allow : disallow).push(v);
    }
  }
  const longest = (list) => list.filter((p) => path.startsWith(p)).reduce((n, p) => Math.max(n, p.length), -1);
  const d = longest(disallow);
  return d < 0 || longest(allow) >= d;
}

async function robotsAllows(pageUrl) {
  const origin = new URL(pageUrl).origin;
  let txt;
  try {
    txt = await cached(`robots:${origin}`, 3600, () => safeFetchText(`${origin}/robots.txt`, { timeoutMs: 4000, maxBytes: 200_000 }));
  } catch {
    return true; // pas de robots.txt lisible : accès autorisé
  }
  return robotsAllowedBy(txt, pageUrl);
}

const webPage = {
  meta: { auto: false, label: 'Page web (extraction de vidéos)', valueLabel: 'Adresse de la page (https)', valueHint: 'https://exemple.com/videos', valueRequired: true, env: [], streamOnly: false },
  async validate(v) {
    await assertPublicHttps(v);
    return v;
  },
  async search(source, q) {
    const items = await cached(`web:${source.value}`, 900, async () => {
      if (!(await robotsAllows(source.value))) {
        throw httpError(403, 'Ce site interdit l’accès automatique (robots.txt).');
      }
      return extractMedia(await safeFetchText(source.value, { maxBytes: 2_000_000 }), source.value);
    });
    return items
      .map((i) => ({ ...i, name: fileName(i.url, 'fichier') }))
      .map((i) => ({ ...i, title: i.title || i.name.replace(/\.[a-z0-9]{1,5}$/i, '').replace(/[_+]+/g, ' ') }))
      .filter((i) => urlOk(source, i.url) && matches(q, i.title))
      .slice(0, 20)
      .map((i, n) => {
        const dl = !LIVE_EXT.test(i.url) && fileOk(source, i.url);
        return {
          ref: `${n}-${i.name.slice(0, 24)}`,
          kind: COMIC_FILE.test(i.name) ? 'comic' : AUDIO_EXT.test(i.name) ? 'audio' : 'video',
          title: i.title, year: '',
          poster: i.poster && urlOk(source, i.poster) ? i.poster : null,
          note: source.license || '',
          downloadable: dl,
          files: dl ? [{ name: i.name, size: 0, url: i.url }] : [],
          streamUrl: COMIC_FILE.test(i.name) ? null : i.url
        };
      });
  }
};

// ---------- BD libres de l'Internet Archive (fichiers .cbz, licences libres uniquement) ----------
// Comme pour les films : sans licence explicite autorisant l'usage commercial
// (CC BY, CC BY-SA, CC BY-ND, CC0, domaine public), la BD n'est PAS affichée.
const IA_COMIC_LICENSE = /creativecommons\.org\/(licenses\/(by|by-sa|by-nd)\/|publicdomain\/)/i;
const firstOf = (v) => (Array.isArray(v) ? v[0] : v);
const internetArchiveComics = {
  meta: { auto: true, label: 'Internet Archive (BD libres)', valueLabel: '', valueHint: '', valueRequired: false, env: [], streamOnly: false },
  async validate() {
    return '';
  },
  async search(source, q) {
    const clean = String(q || '').replace(/[^\p{L}\p{N}\s]/gu, ' ').trim();
    const query = `${clean ? `(${clean}) AND ` : ''}format:"Comic Book ZIP" AND licenseurl:(*creativecommons*)`;
    const u = new URL('https://archive.org/advancedsearch.php');
    u.searchParams.set('q', query);
    for (const f of ['identifier', 'title', 'year', 'licenseurl', 'downloads']) u.searchParams.append('fl[]', f);
    u.searchParams.append('sort[]', 'downloads desc');
    u.searchParams.set('rows', '24');
    u.searchParams.set('page', '1');
    u.searchParams.set('output', 'json');
    const docs = arr((await getJson(u)).response?.docs).filter((d) => IA_COMIC_LICENSE.test(firstOf(d.licenseurl) || ''));
    const hits = await Promise.all(
      docs.slice(0, 12).map(async (d) => {
        try {
          // Liste des fichiers de l'item (mise en cache 1 h) pour trouver le .cbz
          const files = await cached(`iacomic:${d.identifier}`, 3600, async () => {
            const m = await getJson(`https://archive.org/metadata/${encodeURIComponent(d.identifier)}/files`);
            return arr(m.result)
              .filter((f) => COMIC_FILE.test(String(f.name || '')))
              .slice(0, 1)
              .map((f) => ({ name: String(f.name).split('/').pop(), size: Number(f.size) || 0, path: f.name }));
          });
          if (!files.length) return null;
          const url = `https://archive.org/download/${encodeURIComponent(d.identifier)}/${files[0].path.split('/').map(encodeURIComponent).join('/')}`;
          const lic = firstOf(d.licenseurl) || '';
          return {
            ref: d.identifier,
            kind: 'comic',
            title: String(firstOf(d.title) || d.identifier).slice(0, 160),
            year: String(firstOf(d.year) || ''),
            poster: `https://archive.org/services/img/${encodeURIComponent(d.identifier)}`,
            note: ccLabel(lic) || 'Licence libre',
            downloadable: true,
            files: [{ name: files[0].name, size: files[0].size, url }],
            pop: Number(firstOf(d.downloads)) || 0
          };
        } catch {
          return null;
        }
      })
    );
    return hits.filter(Boolean);
  }
};

export const CONNECTORS = {
  internet_archive: internetArchive,
  internet_archive_comics: internetArchiveComics,
  wikimedia_commons: commons,
  rss,
  direct_link: directLink,
  web_page: webPage,
  catalog_api: catalogApi,
  live_tv: liveTv,
  live_radio: liveRadio,
  adult_tv: adultTv,
  series_feed: seriesFeed,
  partner_feed: partner,
  radio,
  jamendo,
  youtube,
  youtube_search: youtubeSearch,
  custom_api: customApi,
  peertube,
  dailymotion,
  moviebox,
  telegram,
  youtube_scraper: youtubeScraper
};

// Liste des types pour le formulaire d'administration
export const typeInfo = () =>
  Object.entries(CONNECTORS).map(([key, c]) => ({
    key,
    ...c.meta,
    ready: c.meta.env.every((e) => !!process.env[e])
  }));

export { norm };
