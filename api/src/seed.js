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
      if (done.has(key)) {
        // API personnalisée : le fichier seed-sources.js fait foi pour la configuration (la clé saisie dans l'admin est conservée)
        if (CONNECTORS[s.type]?.meta.config) {
          try {
            const ex = await getSources().findOne({ type: s.type, value: s.value, seeded: true });
            if (ex) {
              const config = CONNECTORS[s.type].normalizeConfig(s.config || {}, ex.config || {});
              await getSources().updateOne({ _id: ex._id }, { $set: { name: s.name, config } });
            }
          } catch (e) {
            log.warn(`Configuration ignorée (${s.name}) : ${e.message}`);
          }
        }
        continue;
      }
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
            ...flags, allowedExtensions: [], enabled: true, seeded: true, createdAt: new Date(),
            ...(connector.meta.config ? { config: connector.normalizeConfig(s.config || {}) } : {})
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

    // Correction unique : les podcasts et les BD libres ajoutés automatiquement lors d'un déploiement
    // précédent étaient en lecture seule. On les rend téléchargeables une seule fois (ensuite, vos réglages admin priment).
    const MIGRATION = 'seed-downloadable-v1';
    if (!(await getSettings().findOne({ _id: MIGRATION }))) {
      const a = await getSources().updateMany({ seeded: true, type: 'rss' }, { $set: { downloadable: true, allowHttp: true } });
      const b = await getSources().updateMany({ seeded: true, type: 'internet_archive_comics' }, { $set: { downloadable: true } });
      await getSettings().updateOne({ _id: MIGRATION }, { $set: { at: new Date() } }, { upsert: true });
      log.info(`Téléchargement activé : ${a.modifiedCount} podcast(s), ${b.modifiedCount} source(s) de BD`);
    }

    // Correction unique : la musique Jamendo devient téléchargeable (ensuite, vos réglages admin priment).
    const MIGRATION_JAMENDO = 'seed-downloadable-jamendo-v1';
    if (!(await getSettings().findOne({ _id: MIGRATION_JAMENDO }))) {
      const j = await getSources().updateMany({ type: 'jamendo' }, { $set: { downloadable: true } });
      await getSettings().updateOne({ _id: MIGRATION_JAMENDO }, { $set: { at: new Date() } }, { upsert: true });
      log.info(`Téléchargement activé : ${j.modifiedCount} source(s) Jamendo`);
    }
  } catch (e) {
    log.error(`Ajout automatique des sources impossible : ${e.message}`);
  }
}
