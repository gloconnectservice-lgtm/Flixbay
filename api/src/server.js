import Fastify from 'fastify';
import compress from '@fastify/compress';
import cors from '@fastify/cors';
import rateLimit from '@fastify/rate-limit';
import { initDb } from './db.js';
import { ensureAdmin } from './auth.js';
import catalog from './routes/catalog.js';
import account from './routes/account.js';
import subscription from './routes/subscription.js';
import legal from './routes/legal.js';
import feed from './routes/feed.js';
import sources from './routes/sources.js';
import { seedSources } from './seed.js';
import engine from './routes/engine.js';
import streams from './routes/streams.js';
import youtubeFeed from './routes/youtube_feed.js';
import dailymotionFeed from './routes/dailymotion_feed.js';
import browser from './routes/browser.js';
import ads from './routes/ads.js';
import shorts from './routes/shorts.js';
import manga from './routes/manga.js';
import openFeed from './routes/open_feed.js';
import tv from './routes/tv.js';
import dead from './routes/dead.js';
import musicFeed from './routes/music_feed.js';
import peertubeFeed from './routes/peertube_feed.js';
import homeMix from './routes/home_mix.js';
import searchSite from './routes/search_site.js';

const app = Fastify({ logger: true });

await app.register(compress, { global: true, encodings: ['br', 'gzip'] });
await app.register(cors, { origin: true, methods: ['GET', 'HEAD', 'POST', 'PUT', 'PATCH', 'DELETE', 'OPTIONS'] });
// Limite comptée par personne : Render place des relais devant l'API (req.ip est celle du relais).
// Cloudflare, devant Render, donne l'adresse réelle du téléphone dans « cf-connecting-ip ».
// 300 et non 120 : plusieurs abonnés d'un même réseau mobile peuvent partager une adresse.
await app.register(rateLimit, {
  max: 300,
  timeWindow: '1 minute',
  // Via le relais Flixbay, l'adresse du téléphone arrive dans « x-client-ip », acceptée avec la clé secrète.
  keyGenerator: (req) =>
    (process.env.PROXY_KEY && req.headers['x-proxy-key'] === process.env.PROXY_KEY && req.headers['x-client-ip']) ||
    req.headers['cf-connecting-ip'] || req.ip
});

// Cache HTTP côté client pour le catalogue uniquement (jamais pour les comptes)
app.addHook('onSend', async (req, reply) => {
  if (req.method === 'GET' && reply.statusCode === 200 && !req.url.startsWith('/api/me') && !req.url.startsWith('/api/admin')) {
    reply.header('Cache-Control', 'public, max-age=600');
  }
});

app.setErrorHandler((err, req, reply) => {
  req.log.error(err);
  const code = err.statusCode && err.statusCode < 500 ? err.statusCode : 502;
  const msg = err.expose ? err.message : code === 429 ? 'Trop de tentatives, réessayez dans une minute.' : 'Service momentanément indisponible';
  reply.code(code).send({ error: msg });
});

await initDb();
await ensureAdmin(app.log);
// Ajout automatique des sources (TV, radios, podcasts, Telegram, YouTube) : en arrière-plan
seedSources(app.log);
await app.register(catalog);
await app.register(account);
await app.register(subscription);
await app.register(legal);
await app.register(feed);
await app.register(sources);
await app.register(engine);
await app.register(streams);
await app.register(youtubeFeed);
await app.register(dailymotionFeed);
await app.register(browser);
await app.register(ads);
await app.register(shorts);
await app.register(manga);
await app.register(openFeed);
await app.register(tv);
await app.register(dead);
await app.register(musicFeed);
await app.register(peertubeFeed);
await app.register(homeMix);
await app.register(searchSite);
await app.listen({ port: Number(process.env.PORT) || 3000, host: '0.0.0.0' });

