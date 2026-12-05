import { createHmac, randomBytes, scrypt as _scrypt, timingSafeEqual } from 'node:crypto';
import { promisify } from 'node:util';
import { ObjectId } from 'mongodb';
import { getUsers } from './db.js';

const scrypt = promisify(_scrypt);
const b64 = (v) => Buffer.from(v).toString('base64url');

function secret() {
  const s = process.env.JWT_SECRET;
  if (!s || s.length < 32) throw new Error('JWT_SECRET manquant ou trop court');
  return s;
}

// ---- Mots de passe : scrypt avec sel aléatoire, jamais stockés en clair ----
export async function hashPassword(pw) {
  const salt = randomBytes(16);
  const key = await scrypt(pw, salt, 64);
  return `${salt.toString('hex')}:${key.toString('hex')}`;
}

export async function verifyPassword(pw, stored) {
  const [saltHex, keyHex] = String(stored || '').split(':');
  if (!saltHex || !keyHex) return false;
  const key = await scrypt(pw, Buffer.from(saltHex, 'hex'), 64);
  const expected = Buffer.from(keyHex, 'hex');
  return key.length === expected.length && timingSafeEqual(key, expected);
}

// ---- Jetons de session (JWT HS256, 30 jours) ----
export function signToken(sub, days = 30) {
  const header = b64(JSON.stringify({ alg: 'HS256', typ: 'JWT' }));
  const body = b64(JSON.stringify({ sub, exp: Math.floor(Date.now() / 1000) + days * 86400 }));
  const sig = createHmac('sha256', secret()).update(`${header}.${body}`).digest('base64url');
  return `${header}.${body}.${sig}`;
}

export function verifyToken(token) {
  try {
    const [h, b, s] = String(token).split('.');
    if (!h || !b || !s) return null;
    const expected = createHmac('sha256', secret()).update(`${h}.${b}`).digest();
    const given = Buffer.from(s, 'base64url');
    if (given.length !== expected.length || !timingSafeEqual(given, expected)) return null;
    const payload = JSON.parse(Buffer.from(b, 'base64url').toString());
    return payload.exp > Date.now() / 1000 ? payload : null;
  } catch {
    return null;
  }
}

const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
export function normEmail(v) {
  const e = String(v || '').trim().toLowerCase();
  return e.length <= 254 && EMAIL_RE.test(e) ? e : null;
}

// ---- Protection des routes ----
// Le rôle est TOUJOURS relu en base : un jeton ne peut pas se donner le rôle admin.
export async function requireAuth(req, reply) {
  const h = req.headers.authorization || '';
  const payload = h.startsWith('Bearer ') ? verifyToken(h.slice(7)) : null;
  if (!payload) return reply.code(401).send({ error: 'Connexion requise' });
  let user = null;
  try {
    user = await getUsers().findOne({ _id: new ObjectId(payload.sub) });
  } catch {
    user = null;
  }
  if (!user) return reply.code(401).send({ error: 'Connexion requise' });
  req.user = user;
}

export async function requireAdmin(req, reply) {
  await requireAuth(req, reply);
  if (reply.sent) return;
  if (req.user.role !== 'admin') return reply.code(403).send({ error: 'Accès refusé' });
}

// Le compte administrateur est créé par le serveur à partir de variables secrètes
// (ADMIN_EMAIL, ADMIN_PASSWORD). Personne ne peut s'inscrire avec cet e-mail
// ni se donner le rôle admin : un seul admin possible.
export async function ensureAdmin(log) {
  const email = (process.env.ADMIN_EMAIL || '').trim().toLowerCase();
  const password = process.env.ADMIN_PASSWORD || '';
  if (!email || password.length < 12) {
    log.warn('Compte admin non configuré (ADMIN_EMAIL et ADMIN_PASSWORD de 12 caractères minimum)');
    return;
  }
  const users = getUsers();
  await users.updateMany({ role: 'admin', email: { $ne: email } }, { $set: { role: 'user' } });
  const existing = await users.findOne({ email });
  if (existing && existing.role === 'admin' && (await verifyPassword(password, existing.passHash))) return;
  await users.updateOne(
    { email },
    {
      $set: { passHash: await hashPassword(password), role: 'admin' },
      $setOnInsert: { favorites: [], createdAt: new Date() }
    },
    { upsert: true }
  );
  log.info('Compte admin prêt');
}
