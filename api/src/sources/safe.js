import dns from 'node:dns/promises';
import net from 'node:net';

// Erreur affichable à l'administrateur (expose = le message est renvoyé tel quel)
export const httpError = (statusCode, message) => Object.assign(new Error(message), { statusCode, expose: true });

export const withTimeout = (promise, ms) =>
  Promise.race([
    promise,
    new Promise((_, reject) => setTimeout(() => reject(new Error('Délai dépassé')), ms))
  ]);

const PRIVATE_V4 = [
  /^10\./, /^127\./, /^169\.254\./, /^192\.168\./, /^0\./,
  /^172\.(1[6-9]|2\d|3[01])\./, /^100\.(6[4-9]|[7-9]\d|1[01]\d|12[0-7])\./
];

function isPrivateIp(ip) {
  if (net.isIPv6(ip)) {
    const l = ip.toLowerCase();
    return l === '::1' || l === '::' || l.startsWith('fc') || l.startsWith('fd') || l.startsWith('fe80') || l.startsWith('::ffff:');
  }
  return PRIVATE_V4.some((r) => r.test(ip));
}

// Vérifie qu'une adresse ne vise pas le réseau interne (protège le serveur contre les détournements).
async function assertPublicHost(u) {
  if (u.username || u.password) throw httpError(400, 'Adresse non autorisée');
  const host = u.hostname.replace(/^\[|\]$/g, '');
  if (net.isIP(host)) {
    if (isPrivateIp(host)) throw httpError(400, 'Adresse non autorisée');
    return u;
  }
  if (host === 'localhost' || host.endsWith('.local') || host.endsWith('.internal')) {
    throw httpError(400, 'Adresse non autorisée');
  }
  let addrs;
  try {
    addrs = await dns.lookup(host, { all: true });
  } catch {
    throw httpError(400, 'Adresse introuvable');
  }
  if (!addrs.length || addrs.some((a) => isPrivateIp(a.address))) {
    throw httpError(400, 'Adresse non autorisée');
  }
  return u;
}

const parseUrl = (urlStr) => {
  try {
    return new URL(String(urlStr || ''));
  } catch {
    throw httpError(400, 'Adresse invalide');
  }
};

// Accepte uniquement une adresse https publique (utilisé pour tout ce que le SERVEUR télécharge).
export async function assertPublicHttps(urlStr) {
  const u = parseUrl(urlStr);
  if (u.protocol !== 'https:') throw httpError(400, 'L’adresse doit commencer par https://');
  return assertPublicHost(u);
}

// Protocoles autorisés pour une source : https toujours, les autres selon les options cochées.
export function allowedSchemes(src = {}) {
  const s = new Set(['https']);
  if (src.allowHttp) s.add('http');
  if (src.allowFtp) s.add('ftp');
  if (src.allowRtmp) s.add('rtmp');
  if (src.allowRtsp) s.add('rtsp');
  return s;
}

// Adresse saisie par l'administrateur et transmise telle quelle à l'application
// (le serveur ne la télécharge pas) : le protocole doit être autorisé pour cette source.
export async function assertAllowedUrl(urlStr, src) {
  const u = parseUrl(urlStr);
  const scheme = u.protocol.replace(':', '');
  if (!allowedSchemes(src).has(scheme)) {
    throw httpError(400, `Le protocole « ${scheme} » n’est pas autorisé pour cette source : cochez-le ou utilisez https.`);
  }
  return assertPublicHost(u);
}

// Télécharge un texte (flux RSS, catalogue JSON) en vérifiant chaque redirection.
export async function safeFetchText(urlStr, { timeoutMs = 7000, maxBytes = 3_000_000 } = {}) {
  let url = urlStr;
  for (let hop = 0; hop < 4; hop++) {
    await assertPublicHttps(url);
    const res = await fetch(url, {
      redirect: 'manual',
      signal: AbortSignal.timeout(timeoutMs),
      headers: { 'User-Agent': 'Flixbay/1.0' }
    });
    const loc = res.headers.get('location');
    if (res.status >= 300 && res.status < 400 && loc) {
      url = new URL(loc, url).toString();
      continue;
    }
    if (!res.ok) throw new Error(`La source répond avec l’erreur ${res.status}`);
    const buf = Buffer.from(await res.arrayBuffer());
    if (buf.length > maxBytes) throw new Error('Réponse trop volumineuse');
    return buf.toString('utf-8');
  }
  throw new Error('Trop de redirections');
}
