import { createHash, randomInt } from 'node:crypto';
import { getUsers } from '../db.js';
import {
  hashPassword, verifyPassword, signToken, normEmail, requireAuth, requireAdmin
} from '../auth.js';

const ID_RE = /^(tmdb:(movie|tv):\d+|anilist:\d+|archive:[A-Za-z0-9._-]{1,200})$/;

// On ne garde que les champs attendus : rien d'autre n'est enregistré.
function cleanItem(x) {
  if (!x || typeof x !== 'object' || !ID_RE.test(String(x.id))) return null;
  return {
    id: String(x.id),
    type: ['movie', 'tv', 'manga'].includes(x.type) ? x.type : 'movie',
    title: String(x.title || '').slice(0, 200),
    year: String(x.year || '').slice(0, 8),
    rating: Number(x.rating) || 0,
    poster: typeof x.poster === 'string' && x.poster.startsWith('https://') ? x.poster.slice(0, 500) : null
  };
}

export default async function account(app) {
  // 10 tentatives par minute et par adresse : freine le devinage de mots de passe
  const strict = { config: { rateLimit: { max: 10, timeWindow: '1 minute' } } };

  app.post('/api/auth/register', strict, async (req, reply) => {
    const { email, password } = req.body || {};
    const e = normEmail(email);
    if (!e || typeof password !== 'string' || password.length < 8 || password.length > 128) {
      return reply.code(400).send({ error: 'E-mail invalide ou mot de passe trop court (8 caractères minimum).' });
    }
    try {
      const r = await getUsers().insertOne({
        email: e,
        passHash: await hashPassword(password),
        role: 'user', // toujours "user" à l'inscription
        favorites: [],
        createdAt: new Date()
      });
      return { token: signToken(String(r.insertedId)), user: { email: e, role: 'user' } };
    } catch (err) {
      if (err && err.code === 11000) return reply.code(409).send({ error: 'Cet e-mail est déjà utilisé.' });
      throw err;
    }
  });

  app.post('/api/auth/login', strict, async (req, reply) => {
    const { email, password } = req.body || {};
    const e = normEmail(email);
    const user = e ? await getUsers().findOne({ email: e }) : null;
    const ok = user && typeof password === 'string' && (await verifyPassword(password, user.passHash));
    if (!ok) return reply.code(401).send({ error: 'E-mail ou mot de passe incorrect.' });
    return { token: signToken(String(user._id)), user: { email: user.email, role: user.role } };
  });

  // Mot de passe oublié : code à 6 chiffres envoyé par e-mail (Brevo), valable 15 minutes
  const digest = (v) => createHash('sha256').update(v).digest('hex');

  app.post('/api/auth/forgot', strict, async (req, reply) => {
    const { BREVO_API_KEY: key, MAIL_SENDER: from } = process.env;
    if (!key || !from) return reply.code(503).send({ error: 'Envoi d’e-mails non configuré.' });
    const e = normEmail(req.body?.email);
    const user = e ? await getUsers().findOne({ email: e }) : null;
    // Même réponse que le compte existe ou non ; un seul e-mail par minute
    if (!user || (user.reset && Date.now() - user.reset.sentAt < 60000)) return { ok: true };
    const code = String(randomInt(1000000)).padStart(6, '0');
    await getUsers().updateOne({ _id: user._id },
      { $set: { reset: { hash: digest(code), sentAt: Date.now(), tries: 0 } } });
    const res = await fetch('https://api.brevo.com/v3/smtp/email', {
      method: 'POST',
      headers: { 'api-key': key, 'content-type': 'application/json' },
      body: JSON.stringify({
        sender: { name: 'Flixbay', email: from },
        to: [{ email: e }],
        subject: 'Votre code Flixbay',
        textContent: `Votre code : ${code}\nIl expire dans 15 minutes. Si vous n'avez rien demandé, ignorez ce message.`
      })
    });
    if (!res.ok) req.log.error(`Brevo ${res.status}`);
    return { ok: true };
  });

  app.post('/api/auth/reset', strict, async (req, reply) => {
    const { email, code, password } = req.body || {};
    if (typeof password !== 'string' || password.length < 8 || password.length > 128) {
      return reply.code(400).send({ error: 'Nouveau mot de passe : 8 caractères minimum.' });
    }
    const e = normEmail(email);
    const user = e ? await getUsers().findOne({ email: e }) : null;
    const r = user?.reset;
    const valid = r && r.tries < 5 && Date.now() - r.sentAt < 15 * 60000;
    if (!valid || r.hash !== digest(String(code || ''))) {
      if (valid) await getUsers().updateOne({ _id: user._id }, { $set: { 'reset.tries': r.tries + 1 } });
      return reply.code(400).send({ error: 'Code incorrect ou expiré.' });
    }
    await getUsers().updateOne({ _id: user._id },
      { $set: { passHash: await hashPassword(password), reset: null } });
    return { ok: true };
  });

  app.post('/api/me/password', { ...strict, preHandler: requireAuth }, async (req, reply) => {
    const { current, password } = req.body || {};
    if (typeof current !== 'string' || !(await verifyPassword(current, req.user.passHash))) {
      return reply.code(400).send({ error: 'Mot de passe actuel incorrect.' });
    }
    if (typeof password !== 'string' || password.length < 8 || password.length > 128) {
      return reply.code(400).send({ error: 'Nouveau mot de passe : 8 caractères minimum.' });
    }
    await getUsers().updateOne({ _id: req.user._id }, { $set: { passHash: await hashPassword(password) } });
    return { ok: true };
  });

  // Suppression définitive du compte par son propriétaire
  app.post('/api/me/delete', { ...strict, preHandler: requireAuth }, async (req, reply) => {
    const { current } = req.body || {};
    if (req.user.role === 'admin') return reply.code(400).send({ error: 'Le compte administrateur ne se supprime pas ici.' });
    if (typeof current !== 'string' || !(await verifyPassword(current, req.user.passHash))) {
      return reply.code(400).send({ error: 'Mot de passe incorrect.' });
    }
    await getUsers().deleteOne({ _id: req.user._id });
    return { ok: true };
  });

  app.get('/api/me', { preHandler: requireAuth }, async (req) => ({
    email: req.user.email,
    role: req.user.role
  }));

  app.get('/api/me/favorites', { preHandler: requireAuth }, async (req) => ({
    items: req.user.favorites || []
  }));

  app.put('/api/me/favorites', { preHandler: requireAuth }, async (req, reply) => {
    const raw = req.body && req.body.items;
    if (!Array.isArray(raw) || raw.length > 500) return reply.code(400).send({ error: 'Liste invalide' });
    const seen = new Set();
    const items = [];
    for (const x of raw) {
      const c = cleanItem(x);
      if (c && !seen.has(c.id)) {
        seen.add(c.id);
        items.push(c);
      }
    }
    await getUsers().updateOne({ _id: req.user._id }, { $set: { favorites: items } });
    return { items };
  });

  // Zone réservée à l'administrateur (la publication de contenu viendra ici)
  app.get('/api/admin/ping', { preHandler: requireAdmin }, async () => ({ ok: true }));
}
