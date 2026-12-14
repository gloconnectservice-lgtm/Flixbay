import { getSources, getSettings } from './db.js';
import { CONNECTORS } from './sources/connectors.js';
import { buildSeedList } from './seed-sources.js';

const KEY = 'seed-sources-v1';

// Ajoute au démarrage les sources de seed-sources.js qui n'existent pas encore.
// - une source déjà présente n'est jamais modifiée ;
// - une source supprimée dans l'admin ne revient pas (elle est mémorisée) ;
// - une source en échec (réseau, lien invalide) est simplement réessayée au prochain démarrage.
export async function seedSources(log) {
  try {
    const list = buildSeedList();
    const state = (await getSettings().findOne({ _id: KEY })) || { done: [] };
    const done = new Set(state.done || []);
    let added = 0;
    for (const s of list) {
      const key = `${s.type}|${s.value}`;
      if (done.has(key)) continue;
      try {
        const connector = CONNECTORS[s.type];
        if (!connector) throw new Error(`type inconnu : ${s.type}`);
        const flags = { allowHttp: !!s.allowHttp, allowFtp: false, allowRtmp: false, allowRtsp: false };
        const value = await connector.validate(s.value, flags);
        const exists = await getSources().findOne({ type: s.type, value });
        if (!exists) {
          await getSources().insertOne({
            name: s.name, type: s.type, value, license: s.license || '', proofUrl: '',
            downloadable: !!s.downloadable && !connector.meta.streamOnly,
            ...flags, allowedExtensions: [], enabled: true, seeded: true, createdAt: new Date()
          });
          added++;
        }
        done.add(key);
      } catch (e) {
        log.warn(`Source ignorée (${s.name}) : ${e.message}`);
      }
    }
    await getSettings().updateOne({ _id: KEY }, { $set: { done: [...done] } }, { upsert: true });
    if (added) log.info(`${added} source(s) ajoutée(s) automatiquement`);
  } catch (e) {
    log.error(`Ajout automatique des sources impossible : ${e.message}`);
  }
}
