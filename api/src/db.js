import { MongoClient } from 'mongodb';

let cache;
let users;
let sources;
let settings;

export async function initDb() {
  const client = new MongoClient(process.env.MONGODB_URI);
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
export async function cached(key, ttlSec, fetcher, force = false) {
  const hit = await cache.findOne({ _id: key });
  if (!force && hit && hit.expireAt > new Date()) return hit.data;
  try {
    const data = await fetcher();
    await cache.updateOne(
      { _id: key },
      { $set: { data, expireAt: new Date(Date.now() + ttlSec * 1000) } },
      { upsert: true }
    );
    return data;
  } catch (e) {
    if (hit) return hit.data;
    throw e;
  }
}
