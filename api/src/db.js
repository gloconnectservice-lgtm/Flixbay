import { MongoClient } from 'mongodb';

let cache;
let users;
let sources;
let settings;

export async function initDb() {
  const client = new MongoClient(process.env.MONGODB_URI, {
    // Contrôle de la liaison une fois par minute pour économiser le trafic
    serverMonitoringMode: 'poll',
    heartbeatFrequencyMS: 60000
  });
  await client.connect();
  const db = client.db();
  cache = db.collection('cache');
  users = db.collection('users');
  sources = db.collection('sources');
  settings = db.collection('settings');
  // Suppression automatique des entrées expirées (TTL Mongo)
  await cache.createIndex({ expireAt: 1 }, { expireAfterSeconds: 0 });
  // Un seul compte par e-mail
  await users.createIndex({ email: 1 }, { unique: true });
}

export const getUsers = () => users;
export const getSources = () => sources;
export const getSettings = () => settings;

// Lit le cache ou appelle fetcher() puis stocke le résultat ttlSec secondes.
// En cas d'échec réseau, renvoie une ancienne valeur si elle existe (mode dégradé).
// Un rechargement forcé (refresh=1) est ignoré si la copie a moins de 5 minutes.
const MIN_REFRESH_MS = 5 * 60 * 1000;
export async function cached(key, ttlSec, fetcher, force = false) {
  const hit = await cache.findOne({ _id: key });
  const recent = Boolean(hit?.at) && Date.now() - hit.at.getTime() < MIN_REFRESH_MS;
  if (hit && hit.expireAt > new Date() && (!force || recent)) return hit.data;
  try {
    const data = await fetcher();
    await cache.updateOne(
      { _id: key },
      { $set: { data, at: new Date(), expireAt: new Date(Date.now() + ttlSec * 1000) } },
      { upsert: true }
    );
    return data;
  } catch (e) {
    if (hit) return hit.data;
    throw e;
  }
}
