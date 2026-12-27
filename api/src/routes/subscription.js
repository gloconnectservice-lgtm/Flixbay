import { getUsers } from '../db.js';
import { requireAuth, requireAdmin, normEmail } from '../auth.js';
import { PLANS, storedPlan, trackDevice, cleanDeviceId, clientIp, maxDevices } from '../entitlements.js';

const DAY = 86_400_000;
const strict = { config: { rateLimit: { max: 20, timeWindow: '1 minute' } } };

const view = (u) => {
  const plan = storedPlan(u);
  return { plan, endsAt: plan === 'free' || !u.planUntil ? null : new Date(u.planUntil).toISOString() };
};

export default async function subscription(app) {
  // Plan enregistré sur le compte connecté : l'appli s'y aligne à chaque ouverture.
  app.get('/api/me/subscription', { preHandler: requireAuth }, async (req) => {
    const v = view(req.user);
    const simulation = process.env.PAYMENT_SIMULATION === '1';
    if (req.user.role === 'admin' || v.plan === 'free') return { ...v, deviceBlocked: false, simulation };
    const d = await trackDevice(req.user, req);
    // Trop d'appareils sur ce compte : cet appareil est traité comme gratuit
    if (!d.ok) return { plan: 'free', endsAt: null, deviceBlocked: true, devices: { used: d.used, max: d.max }, simulation };
    return { ...v, deviceBlocked: false, devices: { used: d.used, max: d.max }, simulation };
  });

  // « Utiliser cet appareil » : ne garde que l'appareil actuel sur le compte (changement de téléphone).
  // Une fois par 24 h, pour empêcher deux personnes de s'expulser en boucle.
  app.post('/api/me/devices/reset', { preHandler: requireAuth, ...strict }, async (req, reply) => {
    const id = cleanDeviceId(req.headers['x-device-id']);
    if (!id) return reply.code(400).send({ error: 'Mettez l’application à jour pour utiliser cette fonction.' });
    const last = req.user.devicesResetAt ? new Date(req.user.devicesResetAt).getTime() : 0;
    if (Date.now() - last < DAY) {
      return reply.code(429).send({ error: 'Les appareils ne peuvent être réinitialisés qu’une fois par jour. Réessayez demain.' });
    }
    const now = Date.now();
    await getUsers().updateOne(
      { _id: req.user._id },
      { $set: { devices: [{ id, firstSeen: now, lastSeen: now, ip: clientIp(req) }], devicesResetAt: new Date(now) }, $unset: { lastBlocked: '' } }
    );
    return { ok: true, devices: { used: 1, max: maxDevices(req.user) } };
  });

  // Activation après paiement. Tant qu'aucun paiement réel n'est branché (webhook du fournisseur),
  // elle n'est acceptée que si la variable Render PAYMENT_SIMULATION vaut 1 (mode test).
  app.post('/api/me/subscription/activate', { preHandler: requireAuth, ...strict }, async (req, reply) => {
    if (process.env.PAYMENT_SIMULATION !== '1') {
      return reply.code(403).send({ error: 'Le paiement en ligne n’est pas encore ouvert. Contactez le support pour activer votre abonnement.' });
    }
    const plan = String(req.body?.plan || '');
    if (!['standard', 'premium'].includes(plan)) return reply.code(400).send({ error: 'Abonnement inconnu' });
    const until = new Date(Date.now() + 30 * DAY);
    await getUsers().updateOne({ _id: req.user._id }, { $set: { plan, planUntil: until, planSource: 'simulation' } });
    await trackDevice(req.user, req); // l'appareil qui paie devient le premier appareil du compte
    req.log.warn(`Abonnement ${plan} activé en mode SIMULATION pour ${req.user.email}`);
    return { plan, endsAt: until.toISOString() };
  });

  // Administrateur : comptes qui semblent partagés (trop d'adresses IP, appareils refusés).
  app.get('/api/admin/users/suspects', { preHandler: requireAdmin }, async () => {
    const list = await getUsers()
      .find({ $or: [{ suspect: { $exists: true } }, { lastBlocked: { $exists: true } }] })
      .project({ email: 1, plan: 1, planUntil: 1, devices: 1, recentIps: 1, suspect: 1, lastBlocked: 1 })
      .limit(50)
      .toArray();
    return {
      suspects: list.map((u) => ({
        email: u.email,
        plan: storedPlan(u),
        devices: Array.isArray(u.devices) ? u.devices.length : 0,
        ips24h: Array.isArray(u.recentIps) ? u.recentIps.filter((r) => Date.now() - r.at < DAY).length : 0,
        reason: u.suspect?.reason || null,
        blockedAt: u.lastBlocked?.at ? new Date(u.lastBlocked.at).toISOString() : null
      }))
    };
  });

  // Administrateur : remet à zéro les appareils et l'alerte d'un compte (nouveau téléphone, litige réglé).
  app.post('/api/admin/users/devices/reset', { preHandler: requireAdmin }, async (req, reply) => {
    const email = normEmail(req.body?.email);
    if (!email) return reply.code(400).send({ error: 'Adresse e-mail invalide' });
    const r = await getUsers().updateOne({ email }, { $unset: { devices: '', recentIps: '', suspect: '', lastBlocked: '', devicesResetAt: '' } });
    if (!r.matchedCount) return reply.code(404).send({ error: 'Aucun compte avec cette adresse' });
    return { ok: true };
  });

  // Administrateur : accorder, prolonger ou retirer un abonnement (paiement confirmé à la main, test, geste commercial).
  app.post('/api/admin/users/plan', { preHandler: requireAdmin }, async (req, reply) => {
    const email = normEmail(req.body?.email);
    const plan = String(req.body?.plan || '');
    const days = Math.round(Number(req.body?.days) || 30);
    if (!email) return reply.code(400).send({ error: 'Adresse e-mail invalide' });
    if (!PLANS.includes(plan)) return reply.code(400).send({ error: 'Abonnement inconnu' });
    if (days < 1 || days > 366) return reply.code(400).send({ error: 'Durée : de 1 à 366 jours' });
    const user = await getUsers().findOne({ email });
    if (!user) return reply.code(404).send({ error: 'Aucun compte avec cette adresse' });
    if (plan === 'free') {
      await getUsers().updateOne({ _id: user._id }, { $unset: { plan: '', planUntil: '', planSource: '' } });
      return { email, plan: 'free', endsAt: null };
    }
    const until = new Date(Date.now() + days * DAY);
    await getUsers().updateOne({ _id: user._id }, { $set: { plan, planUntil: until, planSource: 'admin' } });
    return { email, plan, endsAt: until.toISOString() };
  });
}
