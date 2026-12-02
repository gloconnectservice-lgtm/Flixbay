import Fastify from 'fastify';
import compress from '@fastify/compress';
import cors from '@fastify/cors';
import rateLimit from '@fastify/rate-limit';
import { initDb } from './db.js';
import catalog from './routes/catalog.js';

const app = Fastify({ logger: true });

await app.register(compress, { global: true, encodings: ['br', 'gzip'] });
await app.register(cors, { origin: true });
await app.register(rateLimit, { max: 120, timeWindow: '1 minute' });

// Cache HTTP côté client : évite de retélécharger inutilement
app.addHook('onSend', async (req, reply) => {
  if (req.method === 'GET' && reply.statusCode === 200) {
    reply.header('Cache-Control', 'public, max-age=600');
  }
});

app.setErrorHandler((err, req, reply) => {
  req.log.error(err);
  reply.code(err.statusCode || 502).send({ error: 'Service momentanément indisponible' });
});

await initDb();
await app.register(catalog);
await app.listen({ port: Number(process.env.PORT) || 3000, host: '0.0.0.0' });
