import { getUsers } from './db.js';
import { verifyToken } from './auth.js';
import { ObjectId } from 'mongodb';

// Droits par abonnement, vérifiés par le SERVEUR (l'appli ne fait plus foi à elle seule).
// Le plan est enregistré sur le compte (champs plan et planUntil de la collection users).
// Mêmes règles que l'appli (subscription_service.dart) :
//   gratuit  : contenus libres de droits uniquement
//   standard : + vidéos, téléchargements, radios, séries
//   premium  : + télévision, BD, webtoons, section adulte
export const RANK = { free: 0, standard: 1, premium: 2 };
export const PLANS = Object.keys(RANK);

// Plan minimum par type de contenu (kind des résultats de recherche et de /api/browse)
const NEED_KIND = { radio: 'standard', series: 'standard', tv: 'premium', adult: 'premium', webtoon: 'premium', comic: 'premium' };
// Toujours accessibles : fiches de catalogue, audio et podcasts (le téléchargement reste contrôlé plus bas)
const OPEN_KINDS = new Set(['catalog', 'audio', 'podcast']);

export const allows = (plan, need) => !need || RANK[plan] >= RANK[need];
export const needOfKind = (kind) => NEED_KIND[kind] || null;

/** Plan enregistré sur le compte (sans l'exception administrateur). */
export function storedPlan(user) {
  if (!user || !(user.plan in RANK)) return 'free';
  const until = user.planUntil ? new Date(user.planUntil).getTime() : 0;
  return until > Date.now() ? user.plan : 'free';
}

// ---------------------------------------------------------------------------
// Anti-partage : un abonnement payé ne sert que sur un nombre limité d'appareils.
// Chaque installation de l'appli a un identifiant aléatoire (en-tête X-Device-Id). Le serveur retient
// pour chaque compte les appareils vus ces 30 derniers jours, avec leur adresse IP. Au-delà de la
// limite (MAX_DEVICES, 2 par défaut), un nouvel appareil est traité comme un compte gratuit.
// L'adresse IP sert de SIGNAL (alerte si un compte apparaît sous trop d'adresses différentes en 24 h) et
// non de verrou : sur le réseau mobile, plusieurs téléphones partagent la même adresse et un même
// téléphone en change souvent, ce qui bloquerait de vrais clients.
// ---------------------------------------------------------------------------
const DAY = 86_400_000;
// Standard : 1 appareil ; Premium : 2 appareils
export const maxDevices = (user) => (user?.plan === 'premium' ? 2 : 1);
const IP_ALERT = Math.max(3, Number(process.env.IP_ALERT) || 8); // adresses IP différentes en 24 h avant alerte
const ACTIVE_MS = 30 * DAY;

/** Adresse IP du téléphone. Sur Render, Cloudflare fixe cf-connecting-ip (non falsifiable) ; X-Forwarded-For peut l'être. */
export function clientIp(req) {
  const h = req.headers;
  return String(h['cf-connecting-ip'] || h['true-client-ip'] || req.ip || '').split(',')[0].trim().slice(0, 64);
}
export const cleanDeviceId = (v) => (/^[A-Za-z0-9_-]{8,64}$/.test(String(v || '')) ? String(v) : null);

const lastBlockedWrite = new Map();

/** Enregistre l'appareil du compte. { ok, used, max } ; ok = false quand la limite d'appareils est atteinte. */
export async function trackDevice(user, req) {
  const max = maxDevices(user);
  const id = cleanDeviceId(req.headers['x-device-id']);
  const now = Date.now();
  const ip = clientIp(req);
  const list = (Array.isArray(user.devices) ? user.devices : []).filter((d) => now - d.lastSeen < ACTIVE_MS);
  // Ancienne version de l'appli (sans identifiant) : acceptée, mais non comptée
  if (!id) return { ok: true, used: list.length, max, unknown: true };

  const set = {};
  let dev = list.find((d) => d.id === id);
  if (!dev) {
    if (list.length >= max) {
      const k = String(user._id);
      if (now - (lastBlockedWrite.get(k) || 0) > 10 * 60_000) {
        lastBlockedWrite.set(k, now);
        await getUsers().updateOne({ _id: user._id }, { $set: { lastBlocked: { at: new Date(now), ip, device: id } } }).catch(() => {});
      }
      return { ok: false, used: list.length, max };
    }
    dev = { id, firstSeen: now, lastSeen: now, ip };
    list.push(dev);
    set.devices = list;
  } else if (now - dev.lastSeen > 10 * 60_000 || dev.ip !== ip) {
    dev.lastSeen = now;
    dev.ip = ip;
    set.devices = list;
  }
  // Alerte : trop d'adresses IP différentes sur le même compte en 24 h
  const recent = (Array.isArray(user.recentIps) ? user.recentIps : []).filter((r) => now - r.at < DAY);
  if (ip && !recent.some((r) => r.ip === ip)) {
    recent.push({ ip, at: now });
    set.recentIps = recent.slice(-30);
    if (recent.length >= IP_ALERT && !user.suspect) {
      set.suspect = { at: new Date(now), reason: `${recent.length} adresses IP différentes en 24 h` };
    }
  }
  if (Object.keys(set).length) {
    await getUsers().updateOne({ _id: user._id }, { $set: set }).catch(() => {});
    Object.assign(user, set);
  }
  return { ok: true, used: list.length, max };
}

/** Plan effectif : l'administrateur a tout, les autres selon leur compte. */
export const planOfUser = (user) => (user?.role === 'admin' ? 'premium' : storedPlan(user));

/** Compte lié à la requête (jeton facultatif : sans jeton valide, visiteur = gratuit). */
export async function userOfRequest(req) {
  const h = req.headers.authorization || '';
  const payload = h.startsWith('Bearer ') ? verifyToken(h.slice(7)) : null;
  if (!payload) return null;
  try {
    return await getUsers().findOne({ _id: new ObjectId(payload.sub) });
  } catch {
    return null;
  }
}

/**
 * Plan de la requête. Un administrateur peut tester l'appli « comme un utilisateur gratuit » :
 * l'appli envoie alors l'en-tête X-Preview-Plan, accepté uniquement pour un compte administrateur.
 */
export async function planOfRequest(req) {
  const user = await userOfRequest(req);
  const preview = String(req.headers['x-preview-plan'] || '');
  if (user?.role === 'admin' && preview in RANK) return preview;
  // Abonné payant : l'appareil doit faire partie des appareils autorisés du compte
  if (user && user.role !== 'admin' && storedPlan(user) !== 'free') {
    const d = await trackDevice(user, req);
    if (!d.ok) return 'free';
  }
  return planOfUser(user);
}

/** Plan minimum pour ouvrir un résultat de recherche (null = libre). */
export function needOfHit(h) {
  if (OPEN_KINDS.has(h?.kind)) return null;
  if (NEED_KIND[h?.kind]) return NEED_KIND[h.kind];
  return h?.free ? null : 'standard'; // vidéo non libre de droits
}

/**
 * Retire les liens de lecture, les fichiers et les planches des résultats que le plan ne permet pas.
 * Le titre et l'image restent visibles : l'appli propose alors l'abonnement au toucher.
 */
export function lockHit(h, plan) {
  const need = needOfHit(h);
  if (!allows(plan, need)) {
    return { ...h, streamUrl: null, files: [], pages: [], downloadable: false, locked: true, needs: need };
  }
  // Téléchargement d'un contenu non libre : Standard minimum
  if (!h.free && h.downloadable && !allows(plan, 'standard')) {
    return { ...h, files: [], pages: [], downloadable: false };
  }
  return h;
}
