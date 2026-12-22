import crypto from 'node:crypto';
import { XMLParser } from 'fast-xml-parser';
import { cached } from '../db.js';
import { assertPublicHttps, allowedSchemes, safeFetchRequest, cleanHeaderName, httpError } from './safe.js';

// Connecteur « API personnalisée » : l'administrateur renseigne le lien / endpoint, la clé,
// la façon de s'authentifier et (si besoin) le schéma de la réponse. Tout est facultatif sauf le lien.
//   - authentification : aucune, Bearer, Basic, en-tête, préfixe, paramètre d'URL, cookie, ou détection automatique
//   - requête          : GET / POST / PUT / PATCH, en-têtes libres, corps JSON / formulaire / GraphQL / texte / XML
//   - schéma réponse   : JSON, NDJSON, XML / RSS / Atom, CSV / TSV, playlist M3U, avec chemins libres (a.b[0].c | autre)
//   - jokers           : {q} = recherche, {key} = clé, utilisables dans le lien, les en-têtes et le corps

const arr = (v) => (v == null ? [] : Array.isArray(v) ? v : [v]);
const norm = (s) => String(s || '').toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, '');
const str = (v, n = 200) => (v == null ? '' : String(typeof v === 'object' ? v['#text'] ?? '' : v)).trim().slice(0, n);
const BAD_KEY = /^(__proto__|constructor|prototype)$/;
const KINDS = ['video', 'audio', 'podcast', 'comic', 'webtoon', 'radio', 'tv', 'series']; // « adult » reste réservé au type 18+
const AUTHS = ['auto', 'none', 'bearer', 'basic', 'header', 'prefix', 'query', 'cookie'];
const METHODS = ['GET', 'POST', 'PUT', 'PATCH'];
const BODY_TYPES = { json: 'application/json', graphql: 'application/json', form: 'application/x-www-form-urlencoded', text: 'text/plain', xml: 'application/xml' };
const FORMATS = ['auto', 'json', 'ndjson', 'xml', 'csv', 'm3u'];
const MAP_FIELDS = ['id', 'title', 'year', 'poster', 'description', 'stream', 'file', 'files', 'pages', 'kind', 'license'];

// Chemins essayés quand l'administrateur ne précise rien (le premier qui donne une valeur gagne)
const DEFAULTS = {
  id: 'id|slug|guid|@_id|uuid|_id',
  title: 'title|name|titre|nom|label|original_title|video_title',
  year: 'year|release_year|release_date|first_air_date|date|published|pubDate|created_at',
  poster: 'poster|poster_url|image|thumbnail|cover|thumb|logo|artwork|picture|media:thumbnail.@_url|itunes:image.@_href',
  description: 'description|overview|summary|synopsis|plot|content',
  stream: 'stream_url|streamUrl|video_url|play_url|stream|enclosure.@_url|media:content.@_url|source|src|url|link',
  file: 'download_url|file_url|downloadUrl|download|file',
  files: 'files',
  pages: 'pages|images',
  kind: 'kind|type|category',
  license: 'license|licence|rights'
};

// ---------- Chemins dans un objet : a.b[0].c, a.*.c, alternatives « x|y », modèles « https://cdn/{id}.mp4 » ----------
function walk(o, keys) {
  let cur = o;
  for (let i = 0; i < keys.length; i++) {
    const k = keys[i];
    if (cur == null || typeof cur !== 'object') return undefined;
    if (BAD_KEY.test(k)) return undefined;
    if (k === '*' || (Array.isArray(cur) && !/^\d+$/.test(k))) {
      const rest = k === '*' ? keys.slice(i + 1) : keys.slice(i);
      return cur instanceof Array
        ? cur.flatMap((x) => arr(walk(x, rest)))
        : Object.values(cur).flatMap((x) => arr(walk(x, rest)));
    }
    cur = cur[k];
  }
  return cur;
}
const empty = (v) => v == null || v === '' || (Array.isArray(v) && !v.length);
function getPath(o, path) {
  for (const alt of String(path || '').split('|').map((s) => s.trim()).filter(Boolean)) {
    const v = walk(o, alt.replace(/\[(\d+)\]/g, '.$1').split('.').filter(Boolean));
    if (!empty(v)) return v;
  }
  return undefined;
}
// Un chemin contenant { } est un modèle : « https://cdn.exemple.com/{id}/index.m3u8 »
const resolve = (it, expr) =>
  /\{[^}]+\}/.test(expr || '')
    ? String(expr).replace(/\{([^}]+)\}/g, (_, p) => str(getPath(it, p), 500))
    : getPath(it, expr);

// ---------- Lecture de la réponse, quel que soit le format ----------
const xmlParser = new XMLParser({ ignoreAttributes: false, attributeNamePrefix: '@_', textNodeName: '#text' });

function parseCsv(text) {
  const first = text.split(/\r?\n/, 1)[0] || '';
  const d = [',', ';', '\t', '|'].map((c) => [c, first.split(c).length]).sort((a, b) => b[1] - a[1])[0][0];
  const rows = [];
  let row = [], cell = '', q = false;
  for (let i = 0; i < text.length; i++) {
    const c = text[i];
    if (q) {
      if (c === '"' && text[i + 1] === '"') { cell += '"'; i++; }
      else if (c === '"') q = false;
      else cell += c;
    } else if (c === '"') q = true;
    else if (c === d) { row.push(cell); cell = ''; }
    else if (c === '\n' || c === '\r') {
      if (c === '\r' && text[i + 1] === '\n') i++;
      row.push(cell); cell = '';
      if (row.some((x) => x !== '')) rows.push(row);
      row = [];
    } else cell += c;
  }
  row.push(cell);
  if (row.some((x) => x !== '')) rows.push(row);
  const head = (rows.shift() || []).map((h) => h.trim());
  return rows.slice(0, 5000).map((r) => Object.fromEntries(head.map((h, i) => [h || `col${i}`, (r[i] ?? '').trim()])));
}

function parseM3u(text) {
  const out = [];
  let meta = null;
  for (const line of text.split(/\r?\n/)) {
    const l = line.trim();
    if (l.startsWith('#EXTINF')) {
      const at = (n) => (l.match(new RegExp(`${n}="([^"]*)"`, 'i')) || [])[1] || '';
      meta = { id: at('tvg-id'), logo: at('tvg-logo'), group: at('group-title'), title: l.split(',').slice(1).join(',').trim() || at('tvg-name') };
    } else if (l && !l.startsWith('#')) {
      out.push({ ...(meta || {}), title: meta?.title || l, url: l });
      meta = null;
    }
  }
  return out.slice(0, 5000);
}

function detectFormat(text, contentType) {
  const t = text.trimStart();
  if (/^#EXTM3U/i.test(t)) return 'm3u';
  if (t[0] === '<') return 'xml';
  if (t[0] === '{' || t[0] === '[') return /\n\s*\{/.test(t) && /\}\s*\n\s*\{/.test(t) ? 'ndjson' : 'json';
  if (/json/i.test(contentType)) return 'json';
  if (/xml|rss|atom/i.test(contentType)) return 'xml';
  return /[,;\t|]/.test(t.split(/\r?\n/, 1)[0] || '') ? 'csv' : 'json';
}

function parseBody(text, format, contentType) {
  const f = format && format !== 'auto' ? format : detectFormat(text, contentType);
  try {
    if (f === 'json') return { f, data: JSON.parse(text) };
    if (f === 'ndjson') return { f, data: text.split(/\r?\n/).filter(Boolean).slice(0, 5000).map((l) => JSON.parse(l)) };
    if (f === 'xml') return { f, data: xmlParser.parse(text) };
    if (f === 'csv') return { f, data: parseCsv(text) };
    if (f === 'm3u') return { f, data: parseM3u(text) };
  } catch {
    throw new Error(`Réponse illisible au format ${f.toUpperCase()}`);
  }
  throw new Error('Format de réponse inconnu');
}

// La liste de résultats : chemin donné, sinon le plus grand tableau d'objets trouvé dans la réponse
function findList(data, listPath) {
  if (listPath) return { path: listPath, list: arr(getPath(data, listPath)).filter((x) => x && typeof x === 'object') };
  let best = { path: '', list: [] };
  const queue = [{ v: data, p: '', d: 0 }];
  while (queue.length) {
    const { v, p, d } = queue.shift();
    if (Array.isArray(v)) {
      const objs = v.filter((x) => x && typeof x === 'object' && !Array.isArray(x));
      if (objs.length > best.list.length) best = { path: p, list: objs };
    }
    if (d < 5 && v && typeof v === 'object') {
      for (const [k, x] of Object.entries(Array.isArray(v) ? v.slice(0, 3) : v)) {
        if (!BAD_KEY.test(k) && x && typeof x === 'object') queue.push({ v: x, p: p ? `${p}.${k}` : k, d: d + 1 });
      }
    }
  }
  if (!best.list.length && data && typeof data === 'object' && !Array.isArray(data)) best = { path: '', list: [data] };
  return best;
}

// ---------- Configuration : nettoyage et partie publique (la clé n'est jamais renvoyée) ----------
// Clé conservée sur Render (Environment) : on n'enregistre que le NOM de la variable, qui doit commencer par SRC_
// (garde-fou : une source ne peut pas lire MONGODB_URI ou les autres secrets du serveur).
const envName = (v) => {
  const n = String(v ?? '').trim();
  if (!n) return '';
  if (!/^SRC_[A-Z0-9_]{1,56}$/.test(n)) throw httpError(400, 'Nom de variable invalide : majuscules, chiffres et _, en commençant par SRC_ (ex. SRC_MON_API_KEY)');
  return n;
};
const secretOf = (c) => (c.secretEnv && process.env[c.secretEnv]) || c.secret || '';
const needEnv = (c) => {
  if (c.secretEnv && !process.env[c.secretEnv]) throw new Error(`La variable ${c.secretEnv} n’existe pas encore sur Render`);
};

export function normalizeConfig(raw = {}, existing = {}) {
  const c = raw && typeof raw === 'object' ? raw : {};
  const pick = (v, list, d) => (list.includes(String(v)) ? String(v) : d);
  const text = (v, n) => String(v ?? '').trim().slice(0, n);
  const secretIn = typeof c.secret === 'string' ? c.secret.trim() : '';
  const headers = String(c.headers ?? '')
    .split(/\r?\n/)
    .map((l) => l.trim())
    .filter(Boolean)
    .slice(0, 20)
    .map((l) => {
      const i = l.indexOf(':');
      if (i < 1) throw httpError(400, `En-tête invalide : « ${l.slice(0, 40)} » (format Nom: valeur)`);
      const name = cleanHeaderName(l.slice(0, i));
      if (!name) throw httpError(400, `En-tête non autorisé : « ${l.slice(0, i).slice(0, 40)} »`);
      return `${name}: ${l.slice(i + 1).trim().slice(0, 500)}`;
    })
    .join('\n');
  const map = {};
  for (const f of MAP_FIELDS) {
    const v = text(c.map?.[f], 200);
    if (v) map[f] = v;
  }
  if (c.authName && !cleanHeaderName(c.authName) && ['header', 'prefix'].includes(c.auth)) {
    throw httpError(400, 'Nom d’en-tête d’authentification invalide');
  }
  return {
    method: pick(String(c.method || '').toUpperCase(), METHODS, 'GET'),
    auth: pick(c.auth, AUTHS, c.auth === undefined && existing.auth ? existing.auth : 'none'),
    authName: text(c.authName, 60),
    authPrefix: text(c.authPrefix, 30),
    secret: secretIn || existing.secret || '',
    secretEnv: envName(c.secretEnv ?? existing.secretEnv),
    headers,
    bodyType: pick(c.bodyType, Object.keys(BODY_TYPES), 'json'),
    body: text(c.body, 4000),
    format: pick(c.format, FORMATS, 'auto'),
    listPath: text(c.listPath, 200),
    map,
    defaultKind: pick(c.defaultKind, KINDS, ''),
    pageParam: /^[A-Za-z0-9_.-]{1,30}$/.test(text(c.pageParam, 30)) ? text(c.pageParam, 30) : '',
    pages: Math.min(5, Math.max(1, Number(c.pages) || 1))
  };
}

export const publicConfig = (c) => {
  if (!c) return null;
  const { secret, ...rest } = c;
  const env = c.secretEnv ? process.env[c.secretEnv] : '';
  return {
    ...rest,
    hasSecret: !!secret || !!env,
    secretHint: env ? `$${c.secretEnv}` : secret ? `••••${secret.slice(-4)}` : '',
    envMissing: !!c.secretEnv && !env
  };
};

// ---------- Construction de la requête ----------
function subst(s, vars, type) {
  const esc =
    type === 'url' ? encodeURIComponent
    : type === 'json' || type === 'graphql' ? (v) => JSON.stringify(v).slice(1, -1)
    : type === 'form' ? encodeURIComponent
    : (v) => v;
  return String(s).replace(/\{(q|key)\}/g, (_, k) => esc(vars[k] ?? ''));
}

function buildRequest(value, cfg, q, page = 1, authOverride) {
  const c = { ...cfg, ...(authOverride || {}) };
  const vars = { q: String(q || '').trim().slice(0, 100), key: c.secret || '' };
  let url = subst(value, vars, 'url');
  const headers = {
    Accept: 'application/json, application/xml;q=0.9, text/xml;q=0.9, text/csv;q=0.8, application/x-mpegurl;q=0.8, */*;q=0.5'
  };
  for (const l of String(c.headers || '').split('\n').filter(Boolean)) {
    const i = l.indexOf(':');
    headers[l.slice(0, i)] = subst(l.slice(i + 1).trim(), vars, 'text');
  }
  const k = c.secret;
  if (k) {
    if (c.auth === 'bearer') headers.Authorization = `Bearer ${k}`;
    else if (c.auth === 'basic') headers.Authorization = `Basic ${Buffer.from(k).toString('base64')}`;
    else if (c.auth === 'header') headers[c.authName || 'X-API-Key'] = k;
    else if (c.auth === 'prefix') headers[c.authName || 'Authorization'] = `${c.authPrefix || 'Token'} ${k}`;
    else if (c.auth === 'cookie') headers.Cookie = `${c.authName || 'session'}=${k}`;
    else if (c.auth === 'query') {
      const u = new URL(url);
      u.searchParams.set(c.authName || 'api_key', k);
      url = u.toString();
    }
  }
  if (page > 1 && c.pageParam) {
    const u = new URL(url);
    u.searchParams.set(c.pageParam, String(page));
    url = u.toString();
  }
  let body;
  if (c.method !== 'GET' && c.body) {
    body = subst(c.body, vars, c.bodyType);
    if (!Object.keys(headers).some((h) => h.toLowerCase() === 'content-type')) headers['Content-Type'] = BODY_TYPES[c.bodyType] || 'text/plain';
  }
  return { url, headers, method: c.method || 'GET', body };
}

const hasQ = (value, cfg) => /\{q\}/.test(`${value}\n${cfg.headers || ''}\n${cfg.body || ''}`);

async function fetchList(value, cfg, q, authOverride) {
  const all = [];
  let format = '';
  let path = '';
  for (let page = 1; page <= (cfg.pages || 1); page++) {
    const req = buildRequest(value, cfg, q, page, authOverride);
    const r = await safeFetchRequest(req.url, { method: req.method, headers: req.headers, body: req.body });
    const parsed = parseBody(r.text, cfg.format, r.contentType);
    const found = findList(parsed.data, cfg.listPath);
    format = parsed.f;
    path = found.path;
    all.push(...found.list);
    if (found.list.length === 0) break;
  }
  return { list: all.slice(0, 500), format, path };
}

// ---------- Un élément de la réponse → résultat au format commun de l'application ----------
const matches = (q, ...fields) => {
  const words = norm(q).split(/\s+/).filter(Boolean);
  return !words.length || words.every((w) => norm(fields.join(' ')).includes(w));
};
const yearOf = (d) => {
  const m = String(d || '').match(/(19|20)\d{2}/);
  return m ? m[0] : '';
};
const fileName = (url, fb) => {
  try {
    return decodeURIComponent(new URL(url).pathname.split('/').pop() || '').slice(0, 120) || fb;
  } catch {
    return fb;
  }
};

function toHit(source, cfg, it, n) {
  const m = { ...DEFAULTS, ...cfg.map };
  const get = (f) => resolve(it, m[f]);
  const title = str(get('title'));
  if (!title) return null;
  const okScheme = (u) => {
    try {
      return allowedSchemes(source).has(new URL(String(u)).protocol.replace(':', ''));
    } catch {
      return false;
    }
  };
  const okFile = (u) => okScheme(u) && /^https?:/i.test(String(u));
  const single = get('file');
  const files = [...arr(get('files')).map((f) => (typeof f === 'string' ? { url: f } : f)), ...(single ? [{ url: str(single, 1000) }] : [])]
    .filter((f) => f && okFile(f.url))
    .slice(0, 50)
    .map((f) => ({ name: str(f.name || fileName(f.url, 'fichier'), 120), size: Number(f.size) || 0, url: f.url }));
  const pages = arr(get('pages'))
    .map((p) => (typeof p === 'string' ? p : p?.url))
    .filter((u) => typeof u === 'string' && /^https?:/i.test(u) && okScheme(u))
    .slice(0, 300);
  const stream = str(get('stream'), 1000);
  const poster = str(get('poster'), 1000);
  const kindRaw = str(get('kind'), 20).toLowerCase();
  const kind = KINDS.includes(kindRaw)
    ? kindRaw
    : cfg.defaultKind || (pages.length || files.some((f) => /\.cbz(?:[?#].*)?$/i.test(f.name || f.url)) ? 'comic' : 'video');
  return {
    ref: str(get('id') ?? n, 80),
    kind,
    title,
    year: yearOf(get('year')),
    poster: /^https:\/\//.test(poster) ? poster : null,
    note: str(get('license') || source.license, 100),
    downloadable: source.downloadable !== false && it.downloadable !== false && (files.length > 0 || pages.length > 0),
    files,
    pages,
    streamUrl: okScheme(stream) ? stream : pages.length ? null : files[0]?.url || null
  };
}

const sha = (x) => crypto.createHash('sha1').update(JSON.stringify(x)).digest('hex');

// ---------- Détection automatique : essaie les modes d'authentification et propose le schéma ----------
const AUTH_TRIES = [
  { auth: 'bearer' },
  { auth: 'header', authName: 'X-API-Key' },
  { auth: 'header', authName: 'apikey' },
  { auth: 'header', authName: 'X-Auth-Token' },
  { auth: 'header', authName: 'X-RapidAPI-Key' },
  { auth: 'query', authName: 'api_key' },
  { auth: 'query', authName: 'apikey' },
  { auth: 'query', authName: 'key' },
  { auth: 'query', authName: 'token' },
  { auth: 'query', authName: 'access_token' },
  { auth: 'basic' }
];
const trim = (v, d = 0) =>
  d > 2 ? '…'
  : typeof v === 'string' ? v.slice(0, 150)
  : Array.isArray(v) ? v.slice(0, 2).map((x) => trim(x, d + 1))
  : v && typeof v === 'object' ? Object.fromEntries(Object.entries(v).slice(0, 25).filter(([k]) => !BAD_KEY.test(k)).map(([k, x]) => [k, trim(x, d + 1)]))
  : v;

export async function probe(value, cfg0, q = 'a') {
  needEnv(cfg0);
  const cfg = { ...cfg0, secret: secretOf(cfg0) };
  await assertPublicHttps(String(value).replace(/\{(q|key)\}/g, 'test'));
  const tries = cfg.auth === 'auto'
    ? cfg.secret ? AUTH_TRIES : [{ auth: 'none' }]
    : [{ auth: cfg.auth, authName: cfg.authName }];
  const settled = await Promise.all(
    tries.map(async (t) => {
      const label = t.auth === 'query' || t.auth === 'header' ? `${t.auth} ${t.authName}` : t.auth;
      try {
        return { label, t, ...(await fetchList(value, cfg, q, t)) };
      } catch (e) {
        return { label, t, error: e.status ? `HTTP ${e.status}` : String(e.message || 'Échec').slice(0, 80) };
      }
    })
  );
  const win = settled.find((s) => !s.error && s.list.length) || settled.find((s) => !s.error);
  const attempts = settled.map((s) => ({ label: s.label, status: s.error || `OK (${s.list.length})` }));
  if (!win) return { ok: false, attempts };
  const first = win.list[0] || {};
  const suggested = {};
  for (const f of MAP_FIELDS) {
    for (const alt of DEFAULTS[f].split('|')) {
      if (!empty(getPath(first, alt))) { suggested[f] = alt; break; }
    }
  }
  return {
    ok: true,
    auth: win.t.auth,
    authName: win.t.authName || '',
    format: win.format,
    listPath: win.path,
    count: win.list.length,
    map: suggested,
    sample: trim(first),
    attempts
  };
}

export const customApi = {
  meta: {
    auto: false,
    config: true,
    label: 'API personnalisée (tout lien, clé et schéma)',
    valueLabel: 'Lien ou endpoint (https · {q} = recherche · {key} = clé)',
    valueHint: 'https://exemple.com/api/search?q={q}',
    valueRequired: true,
    env: [],
    streamOnly: false
  },
  normalizeConfig,
  async validate(v) {
    const host = String(v).replace(/^https:\/\//i, '').split(/[/?#]/)[0];
    if (host.includes('{')) throw httpError(400, '{q} et {key} doivent se trouver dans le chemin ou les paramètres, pas dans le nom du site');
    await assertPublicHttps(String(v).replace(/\{(q|key)\}/g, 'test'));
    return v;
  },
  async search(source, q) {
    const cfg0 = normalizeConfig(source.config, source.config || {});
    needEnv(cfg0);
    const cfg = { ...cfg0, secret: secretOf(cfg0) };
    const query = String(q || '').trim().slice(0, 100);
    const withQ = hasQ(source.value, cfg);
    const authOverride = cfg.auth === 'auto' && cfg.secret ? { auth: 'bearer' } : cfg.auth === 'auto' ? { auth: 'none' } : undefined;
    const { list } = await cached(`capi:${sha([source.value, cfg, query])}`, 300, async () => fetchList(source.value, cfg, query, authOverride));
    return list
      .map((it, n) => ({ it, hit: toHit(source, cfg, it, n) }))
      .filter(({ it, hit }) => hit && (withQ || matches(query, hit.title, str(resolve(it, { ...DEFAULTS, ...cfg.map }.description) || '', 500))))
      .slice(0, 20)
      .map(({ hit }) => hit);
  }
};
