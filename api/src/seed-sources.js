// ============================================================================
// LISTE DES SOURCES AJOUTÉES AUTOMATIQUEMENT AU DÉMARRAGE DU SERVEUR
// Pour ajouter vos propres liens : complétez TELEGRAM et YOUTUBE tout en bas,
// déposez le fichier sur GitHub : Render redémarre et ajoute les nouveautés.
// Une source que vous supprimez dans l'admin ne revient PAS (elle est mémorisée).
// ============================================================================

const RF = 'https://radiofrance-podcast.net/podcast09/';

// Chaînes TV : playlists publiques « iptv-org » (une playlist = toutes les chaînes d'un pays)
const TV_COUNTRIES = [
  ['fr', 'France'], ['be', 'Belgique'], ['ch', 'Suisse'], ['ca', 'Canada'], ['lu', 'Luxembourg'],
  ['sn', 'Sénégal'], ['ci', 'Côte d’Ivoire'], ['cm', 'Cameroun'], ['cd', 'RD Congo'], ['cg', 'Congo'],
  ['ga', 'Gabon'], ['ml', 'Mali'], ['bf', 'Burkina Faso'], ['tg', 'Togo'], ['bj', 'Bénin'],
  ['gn', 'Guinée'], ['mg', 'Madagascar'], ['ht', 'Haïti'], ['ma', 'Maroc'], ['dz', 'Algérie'],
  ['tn', 'Tunisie'], ['mc', 'Monaco'], ['ne', 'Niger'], ['td', 'Tchad'], ['mr', 'Mauritanie'],
  ['rw', 'Rwanda'], ['bi', 'Burundi'], ['dj', 'Djibouti'], ['km', 'Comores'], ['cf', 'Centrafrique'],
  ['us', 'États-Unis'], ['uk', 'Royaume-Uni'], ['es', 'Espagne'], ['pt', 'Portugal'],
  ['de', 'Allemagne'], ['it', 'Italie'], ['br', 'Brésil'], ['jp', 'Japon'], ['kr', 'Corée du Sud']
];

// Chaînes TV par langue : toutes les chaînes en français, quel que soit le pays
const TV_LANGUAGES = [['fra', 'Français']];

// Chaînes TV par thème
const TV_CATEGORIES = [
  ['news', 'Info'], ['kids', 'Enfants'], ['music', 'Musique'], ['sports', 'Sport'],
  ['documentary', 'Documentaires'], ['education', 'Éducation'], ['culture', 'Culture'],
  ['science', 'Sciences'], ['animation', 'Animation'], ['weather', 'Météo'],
  ['family', 'Famille'], ['general', 'Généraliste']
];

// Radios en direct : base mondiale « Radio Browser » (code pays ; vide = monde entier)
const RADIO = [
  ['', 'Monde'], ['FR', 'France'], ['BE', 'Belgique'], ['CH', 'Suisse'], ['CA', 'Canada'],
  ['SN', 'Sénégal'], ['CI', 'Côte d’Ivoire'], ['CM', 'Cameroun'], ['MA', 'Maroc'],
  ['DZ', 'Algérie'], ['TN', 'Tunisie'], ['LU', 'Luxembourg'], ['MC', 'Monaco'], ['BJ', 'Bénin'],
  ['TG', 'Togo'], ['GA', 'Gabon'], ['ML', 'Mali'], ['BF', 'Burkina Faso'], ['GN', 'Guinée'],
  ['MG', 'Madagascar'], ['HT', 'Haïti'], ['CD', 'RD Congo'], ['CG', 'Congo'], ['NE', 'Niger'],
  ['TD', 'Tchad'], ['US', 'États-Unis'], ['GB', 'Royaume-Uni'], ['ES', 'Espagne'], ['BR', 'Brésil']
];

// Podcasts (flux RSS publics de Radio France) : écoute ET téléchargement.
const PODCASTS = [
  ['Le Masque et la Plume', `${RF}rss_14007.xml`],
  ['Les Matins de France Culture', `${RF}rss_10075.xml`],
  ['Les Nouveaux Chemins de la connaissance', `${RF}rss_10467.xml`],
  ['Les Nuits de France Culture', `${RF}podcast_4ff3693f-6e66-11e5-8e9e-005056a87c89.xml`],
  ['Sciences chrono', `${RF}podcast_117ba5cb-7234-4a65-b5a6-c5995d5fa9d6.xml`],
  ['La Méthode scientifique', `${RF}podcast_423b51d8-3f44-4b9a-b906-e0d14bdf0516.xml`],
  ['La Terre au carré', `${RF}podcast_5e238698-941a-4afc-8883-dbecfda89821.xml`],
  ['Entendez-vous l’éco ?', `${RF}podcast_3477bc42-e4cd-4f62-b850-7ec999ba810e.xml`],
  ['Interception', `${RF}rss_14934.xml`],
  ['Les odyssées', `${RF}podcast_c361798b-d6e3-4282-ba0a-ebb051b9e424.xml`],
  ['Grand bien vous fasse !', `${RF}podcast_194ca105-7251-497d-b77e-857503381f5c.xml`],
  ['Very Good Trip', `${RF}podcast_2878dd21-967f-45d9-be44-269ec276df92.xml`],
  ['Être et savoir', `${RF}podcast_1b064acd-c5f7-4d13-8e9e-cd443fa998dd.xml`],
  ['Face à l’histoire', `${RF}podcast_277f5490-3243-410b-ac05-ad8ecea5b5be.xml`],
  ['Bestioles', `${RF}podcast_a80ecbd5-df3d-4c9d-bee7-4e3d9efc1974.xml`],
  ['Salut l’info !', `${RF}podcast_9f5486b0-38b5-4544-bf49-e24b18bd022c.xml`],
  ['Zoom Zoom Zen', `${RF}podcast_9c7ba162-d528-46e6-be4e-9140d60fc2c1.xml`],
  ['Le choix franceinfo', `${RF}rss_21445.xml`],
  ['France Inter (émissions)', 'https://www.radiofrance.fr/franceinter/rss'],
  ['France Culture (émissions)', 'https://www.radiofrance.fr/franceculture/rss'],
  // Podcasts internationaux (en anglais)
  ['BBC Global News Podcast', 'https://podcasts.files.bbci.co.uk/p02nq0gn.rss'],
  ['NPR Up First', 'https://feeds.npr.org/510318/podcast.xml'],
  ['NPR Planet Money', 'https://feeds.npr.org/510289/podcast.xml'],
  ['This American Life', 'https://www.thisamericanlife.org/podcast/rss.xml']
];

// Chaînes 18+ : visibles seulement dans la section « Adulte », de 23 h à 8 h (heure du Bénin)
const ADULT = [
  ['Adulte • iptv-org', 'https://iptv-org.github.io/iptv/categories/xxx.m3u']
];

// Feuilletons : flux RSS (vidéo ou audio) à vous ou libres de droits : ['Nom', 'https://…/flux.xml']
const SERIES = [
  // ['Mon feuilleton', 'https://exemple.com/feuilleton.xml'],
];

// ----- À COMPLÉTER PAR VOUS ---------------------------------------------------
// Canaux Telegram PUBLICS à vous : ['Nom affiché', 'https://t.me/moncanal']
const TELEGRAM = [
  ['Atlas Flint Master', 'https://t.me/AtlasFlintMaster'],
  ['Master Flint Atlas', 'https://t.me/MasterFlintAtlas'],
  ['Anime GingaX', 'https://t.me/Anime_GingaX'],
  ['Anime chinois', 'https://t.me/animechinois'],
  ['One Pieces VF', 'https://t.me/One_Pieces_V_F'],
  ['Tsugai VF', 'https://t.me/Tsugai_VF'],
  ['Tokyo Revengers S04', 'https://t.me/TOYKO_REVENGER_S04'],
  ['My Isekai Anime', 'https://t.me/MY_ISEKAI_ANIME'],
  ['Moi quand je me réincarne en slime VF', 'https://t.me/MoiQuandJeMeReincarneEnSlime_V_F'],
  ['Tomb Raider S01', 'https://t.me/TomberRaiderS01']
  // ['Mes vidéos IA', 'https://t.me/moncanal'],
];

// Chaînes YouTube à vous : ['Nom affiché', 'https://www.youtube.com/@machaine']
const YOUTUBE = [
  ['YouTube • Cinéma • Le Fossoyeur de Films', 'https://www.youtube.com/@deadwattsofficiel'],
  ['YouTube • Cinéma • Sofyan', 'https://www.youtube.com/@sofyan'],
  ['YouTube • Cinéma • Math Se Fait Des Films', 'https://www.youtube.com/@mathsefaitdesfilms'],
  ['YouTube • Cinéma • Le Ciné-club de M. Bobine', 'https://www.youtube.com/@MonsieurBobine'],
  ['YouTube • Cinéma • Karim Debbache (Chroma)', 'https://www.youtube.com/@KarimDebbache'],
  ['YouTube • Cinéma • Versus', 'https://www.youtube.com/@VERSUS_CINEMA'],
  ['YouTube • Cinéma • Le Tropeur', 'https://www.youtube.com/@letropeur'],
  ['YouTube • Cinéma • L\'Analyse de Séquence', 'https://www.youtube.com/@LanalyseDeSequence'],
  ['YouTube • Cinéma • Adam Bros', 'https://www.youtube.com/@AdamBros'],
  ['YouTube • Cinéma • Clara Runaway', 'https://www.youtube.com/@clararunaway'],
  ['YouTube • Séries • Novelas Addict', 'https://www.youtube.com/@novelasaddict_fr'],
  ['YouTube • Séries • Le Bureau des Séries', 'https://www.youtube.com/channel/UCt3lEfs3DUNr6vTj-iy_dfw'],
  ['YouTube • Séries • Drames Instantanés', 'https://www.youtube.com/@dramesinstantanes'],
  ['YouTube • Séries • Anime Horizon', 'https://www.youtube.com/@animehorizon'],
  ['YouTube • Séries • Hassan Abbazi', 'https://www.youtube.com/hasanabbasi'],
  ['YouTube • Séries • France.tv Distribution', 'https://www.youtube.com/@filmsseries_ftd'],
  ['YouTube • Nollywood • Ruth Kadiri 247', 'https://www.youtube.com/@ruthkadiri247'],
  ['YouTube • Nollywood • Omoni Oboli TV', 'https://www.youtube.com/@omoniobolitv'],
  ['YouTube • Nollywood • Uchenna Mbunabo TV', 'https://www.youtube.com/@uchennambunabotv02'],
  ['YouTube • Nollywood • FAAN TV (Funke Akindele)', 'https://www.youtube.com/@faan_tv'],
  ['YouTube • Nollywood • Nollywood Pictures TV', 'https://www.youtube.com/@nollywoodpicturestv'],
  ['YouTube • Nollywood • Saira Movies', 'https://www.youtube.com/@sairamovies'],
  ['YouTube • Nollywood • Nollywood RealnollyTV', 'https://www.youtube.com/@realnollytv'],
  ['YouTube • Nollywood • NollyFamily TV', 'https://www.youtube.com/@nollyfamilytv'],
  ['YouTube • Nollywood • Confirm Nollywood', 'https://www.youtube.com/@confirmnollywoodmedia'],
  ['YouTube • Nollywood • Nollywood Movies TV', 'https://www.youtube.com/@nollywoodmoviesonyoutube'],
  ['YouTube • Animé chinois • 熊出没 Boonie Bears', 'https://www.youtube.com/@booniebearsofficial'],
  ['YouTube • Animé chinois • 喜羊羊与灰太狼 (Pleasant Goat)', 'https://www.youtube.com/channel/UCbELDDHGqMbjsA_4Kyd7vMw'],
  ['YouTube • Animé chinois • 大耳朵图图 (Big Ear Tutu)', 'https://www.youtube.com/@大耳朵图图官方频道'],
  ['YouTube • Animé chinois • Little Fox Chinese', 'https://www.youtube.com/littlefoxchinese'],
  ['YouTube • Animé chinois • YOYO TV', 'https://www.youtube.com/user/yoyotvebc'],
  ['YouTube • Animé chinois • BabyBus', 'https://www.youtube.com/@babybustc'],
  ['YouTube • Animé chinois • Peppa Pig (version chinoise)', 'https://www.youtube.com/@peppapigchineseofficial'],
  ['YouTube • Animé chinois • Pinkfong (version chinoise)', 'https://www.youtube.com/@pinkfong简体中文'],
  ['YouTube • Animé chinois • Super Wings (version chinoise)', 'https://www.youtube.com/@SuperWings_CN'],
  ['YouTube • Animé chinois • GG Bond (version chinoise)', 'https://www.youtube.com/@ggbond'],
  ['YouTube • Animé français • Zig & Sharko', 'https://www.youtube.com/@zigandsharko'],
  ['YouTube • Animé français • OGGY', 'https://www.youtube.com/@oggy'],
  ['YouTube • Animé français • Grizzy & les Lemmings', 'https://www.youtube.com/@grizzyleslemmings'],
  ['YouTube • Animé français • Mayamystic', 'https://www.youtube.com/@mayamystic'],
  ['YouTube • Animé français • Masha et Michka', 'https://www.youtube.com/@mashabearfrancais'],
  ['YouTube • Animé français • Xilam TV', 'https://www.youtube.com/@xilamtv'],
  ['YouTube • Animé français • Pyjamasques (officielle)', 'https://www.youtube.com/@pyjamasquesfrancaisofficielle'],
  ['YouTube • Animé français • Boxoffice Animation (films complets)', 'https://www.youtube.com/@boxofficeanimation-fr'],
  ['YouTube • Animé français • Le Monde des Titounis', 'https://www.youtube.com/@titounis'],
  ['YouTube • Animé français • Simon (officielle)', 'https://www.youtube.com/@SimonSuperlapin'],
  ['YouTube • Documentaires • GEDEON Exploration', 'https://www.youtube.com/@GEDEONEXPLORATION'],
  ['YouTube • Documentaires • imineo', 'https://www.youtube.com/@imineodocumentaires'],
  ['YouTube • Documentaires • Mamytwink', 'https://www.youtube.com/@mamytwink'],
  ['YouTube • Documentaires • D-Mystif\' - Histoire', 'https://www.youtube.com/c/DMystif'],
  ['YouTube • Documentaires • Pierre Brouwers (Découvrir le monde)', 'https://www.youtube.com/@pierrebrouwers'],
  ['YouTube • Documentaires • ARTE', 'https://www.youtube.com/@arte'],
  ['YouTube • Documentaires • BRUT', 'https://www.youtube.com/@brutfr'],
  ['YouTube • Documentaires • Documentaire Société', 'https://www.youtube.com/@documentairesociete'],
  ['YouTube • Info • franceinfo', 'https://www.youtube.com/franceinfo'],
  ['YouTube • Info • HugoDécrypte (Actus du jour)', 'https://www.youtube.com/channel/UCAcAnMF0OrCtUep3Y4M-ZPw'],
  ['YouTube • Info • Gaspard G', 'https://www.youtube.com/@gaspardg'],
  ['YouTube • Culture • ElooBooks', 'https://www.youtube.com/user/ElooBooks'],
  ['YouTube • Culture • Eric Dubois', 'https://www.youtube.com/channel/UCLzKuOTKbA729jpSO-2hzSA'],
  ['YouTube • Culture • Manga Theory', 'https://www.youtube.com/@MangaTheory'],
  ['YouTube • Culture • La Chaîne de P.A.U.L.', 'https://www.youtube.com/@lachainedepaul'],
  ['YouTube • Culture • Metalliquoi', 'https://www.youtube.com/user/Metalliquoi'],
  ['YouTube • Culture • Calmos', 'https://www.youtube.com/calmos'],
  ['YouTube • Culture • BiTS (ARTE)', 'https://www.youtube.com/user/bitsarte'],
  ['YouTube • Culture • Le Vortex (ARTE)', 'https://www.youtube.com/@LeVortexARTE'],
  ['YouTube • Culture • Joueur du Grenier', 'https://www.youtube.com/user/joueurdugrenier'],
  ['YouTube • Culture • TheGreatReview', 'https://www.youtube.com/@TheGreatReview'],
  // Films nigérians doublés en français (droits à vérifier chaîne par chaîne avant publication).
  ['YouTube • Nollywood en français • Films Africains en Français', 'https://www.youtube.com/channel/UCGDnM2El50r6OTS8WGXHdLQ'],
  ['YouTube • Nollywood en français • La Africaine TV', 'https://www.youtube.com/channel/UCChDbb_CL932f_Z6KJqcukA'],
  ['YouTube • Nollywood en français • Nolly French TV', 'https://www.youtube.com/channel/UCXXq0-yn9EVizv7wIRartMw'],
  ['YouTube • Nollywood en français • Films Nollywood 5 Étoiles', 'https://www.youtube.com/channel/UC3I5onUB4Hh9NumHGkBdNHg'],
  // Animation chinoise : chaînes officielles (sous-titres, pas forcément en français).
  ['YouTube • Animé chinois officiel • Yuewen Animation', 'https://www.youtube.com/channel/UCM5qb75ErC1JMmdgWjN8HJA'],
  ['YouTube • Animé chinois officiel • Youku Animation', 'https://www.youtube.com/channel/UCcYw1UUwxjIMYfvmdQrcyUA'],
  // Chaînes officielles ajoutées pour l'info en direct et les dessins animés (pas de flux payant).
  ['YouTube • Info • France 24', 'https://www.youtube.com/channel/UCCCPCZNChQdGa9EkATeye4g'],
  ['YouTube • Jeunesse • TFOU', 'https://www.youtube.com/channel/UCcNkb2VrkXRWrTgzym7ZxTw'],
  ['YouTube • Jeunesse • Cartoonito France', 'https://www.youtube.com/channel/UCjSg0PDVShgNIfEC8FEdXzA'],
  ['YouTube • Jeunesse • Cartoon Network France', 'https://www.youtube.com/channel/UCO-sJY43ksC5ir_Jf1YJDew'],
  ['YouTube • Jeunesse • Boomerang France', 'https://www.youtube.com/channel/UCJZ35DzvSPelEvLtFMQiOpw'],
  ['YouTube • Jeunesse • Animaj Kids', 'https://www.youtube.com/channel/UCpEBbxMDu1WZWQLx7bn_Hvg'],
  ['YouTube • Jeunesse • Peppa Pig Français', 'https://www.youtube.com/channel/UCXptamDYEVcU4JCio30hYTw'],
  ['YouTube • Jeunesse • Les Schtroumpfs', 'https://www.youtube.com/channel/UC4P23XV4BwYtE_Nyx782bQg'],
  ['YouTube • Jeunesse • C’est pas sorcier', 'https://www.youtube.com/channel/UCENv8pH4LkzvuSV_qHIcslg'],
  // ['Ma chaîne', 'https://www.youtube.com/@machaine'],
];
// -----------------------------------------------------------------------------

// ============================================================================
// API PERSONNALISÉES : lien / endpoint + clé + schéma, déclarés dans le code
// ----------------------------------------------------------------------------
// 1. Dupliquez un exemple ci-dessous, remplacez « A-REMPLIR » par votre adresse (https).
//    Tant que l'adresse contient « A-REMPLIR », la source est ignorée.
// 2. NE METTEZ PAS la clé ici (ce fichier est sur GitHub). Sur Render : Environment →
//    ajoutez une variable dont le nom commence par SRC_ (ex. SRC_MON_API_KEY),
//    puis écrivez ce nom dans `secretEnv`.
// 3. Déposez le fichier : Render redémarre et crée la source (réglages relus à chaque démarrage).
//
// Joker dans le lien, les en-têtes et le corps : {q} = texte recherché, {key} = clé.
// Champs de `config` (tous facultatifs) :
//   auth       : 'auto' | 'none' | 'bearer' | 'basic' | 'header' | 'prefix' | 'query' | 'cookie'
//   authName   : nom de l'en-tête, du paramètre ou du cookie (selon `auth`)
//   authPrefix : préfixe de l'en-tête quand auth = 'prefix' (ex. 'Token')
//   secretEnv  : nom de la variable Render qui contient la clé
//   method     : 'GET' | 'POST' | 'PUT' | 'PATCH'      headers : 'Nom: valeur\nAutre: valeur'
//   bodyType   : 'json' | 'graphql' | 'form' | 'text' | 'xml'      body : corps de la requête
//   format     : 'auto' | 'json' | 'ndjson' | 'xml' | 'csv' | 'm3u'
//   listPath   : chemin de la liste de résultats (ex. 'data.results'), vide = détecté
//   map        : schéma de la réponse, champ → chemin. Champs : title, id, stream, file, files,
//                pages, poster, year, description, kind, license.
//                Chemins : 'a.b[0].c', 'a.*.c', choix multiples 'x|y', modèle 'https://cdn.exemple.com/{id}.m3u8'
//   defaultKind: 'video' | 'audio' | 'podcast' | 'comic' | 'webtoon' | 'radio' | 'tv' | 'series'
//   pageParam / pages : pagination (ex. 'page' et 3 pages lues)
// ============================================================================
const CUSTOM_APIS = [
  // JSON + jeton Bearer, schéma reconnu automatiquement
  {
    name: 'Mon API films (Bearer)',
    value: 'https://A-REMPLIR.exemple.com/api/search?q={q}',
    config: { auth: 'bearer', secretEnv: 'SRC_FILMS_KEY' }
  },
  // Clé dans le lien (?api_key=…)
  {
    name: 'Mon API séries (clé dans le lien)',
    value: 'https://A-REMPLIR.exemple.com/v1/series?query={q}',
    config: { auth: 'query', authName: 'api_key', secretEnv: 'SRC_SERIES_KEY' }
  },
  // Clé dans un en-tête + schéma décrit à la main
  {
    name: 'Mon API musique (en-tête X-API-Key)',
    value: 'https://A-REMPLIR.exemple.com/music/search?term={q}',
    config: {
      auth: 'header', authName: 'X-API-Key', secretEnv: 'SRC_MUSIC_KEY',
      listPath: 'data.tracks', defaultKind: 'audio',
      map: { id: 'trackId', title: 'name', poster: 'cover.url', stream: 'audio.mp3', year: 'releasedAt' }
    }
  },
  // Recherche par POST + corps JSON
  {
    name: 'Mon API (POST JSON)',
    value: 'https://A-REMPLIR.exemple.com/api/search',
    config: { method: 'POST', bodyType: 'json', body: '{"search":"{q}","limit":20}', auth: 'bearer', secretEnv: 'SRC_POST_KEY' }
  },
  // GraphQL
  {
    name: 'Mon API GraphQL',
    value: 'https://A-REMPLIR.exemple.com/graphql',
    config: {
      method: 'POST', bodyType: 'graphql', auth: 'bearer', secretEnv: 'SRC_GRAPHQL_KEY',
      body: '{"query":"{ search(term: \\"{q}\\") { id title image url } }"}',
      listPath: 'data.search'
    }
  },
  // Flux XML / RSS avec la clé dans le lien ({key})
  {
    name: 'Mon flux XML (clé dans le lien)',
    value: 'https://A-REMPLIR.exemple.com/feed.xml?token={key}',
    config: { auth: 'none', secretEnv: 'SRC_XML_KEY', format: 'xml' }
  },
  // Fichier CSV (colonnes : title, url, image…)
  {
    name: 'Mon catalogue CSV',
    value: 'https://A-REMPLIR.exemple.com/catalogue.csv',
    config: { format: 'csv', map: { title: 'titre', stream: 'lien', poster: 'affiche' } }
  },
  // Playlist M3U protégée par mot de passe (secret = « utilisateur:motdepasse »)
  {
    name: 'Ma playlist M3U (Basic)',
    value: 'https://A-REMPLIR.exemple.com/playlist.m3u',
    config: { auth: 'basic', secretEnv: 'SRC_M3U_LOGIN', defaultKind: 'tv' }
  },
  // Réponse qui ne donne que des identifiants : le lien de lecture est construit par un modèle
  {
    name: 'Mon API (lien construit)',
    value: 'https://A-REMPLIR.exemple.com/api/videos?q={q}',
    config: { auth: 'bearer', secretEnv: 'SRC_VIDEOS_KEY', map: { stream: 'https://cdn.exemple.com/{id}/index.m3u8' } }
  }
];
const apiReady = (a) => a?.value && !/A-REMPLIR/i.test(a.value);

export function buildSeedList() {
  const tv = (name, value) => ({ name, type: 'live_tv', value, license: 'iptv-org', downloadable: false, allowHttp: true });
  return [
    ...TV_COUNTRIES.map(([c, n]) => tv(`TV • ${n}`, `https://iptv-org.github.io/iptv/countries/${c}.m3u`)),
    ...TV_LANGUAGES.map(([c, n]) => tv(`TV • ${n}`, `https://iptv-org.github.io/iptv/languages/${c}.m3u`)),
    // France 24 en français : flux officiel de la chaîne (le flux de la liste publique passe par un site relais tiers).
    tv('France 24 (officiel)', 'https://live.france24.com/hls/live/2037179/F24_FR_HI_HLS/master_2300.m3u8'),
    ...TV_CATEGORIES.map(([c, n]) => tv(`TV • ${n}`, `https://iptv-org.github.io/iptv/categories/${c}.m3u`)),
    ...RADIO.map(([c, n]) => ({ name: `Radios • ${n}`, type: 'radio', value: c, license: '', downloadable: false })),
    ...PODCASTS.map(([n, u]) => ({ name: n, type: 'rss', value: u, license: 'Radio France', downloadable: true, allowHttp: true })),
    ...ADULT.map(([n, u]) => ({ name: n, type: 'adult_tv', value: u, license: 'iptv-org', downloadable: false, allowHttp: true })),
    ...SERIES.map(([n, u]) => ({ name: n, type: 'series_feed', value: u, license: '', downloadable: true, allowHttp: true })),
    // Musique libre (Creative Commons). Nécessite la variable JAMENDO_CLIENT_ID sur Render ; sans clé, la source reste muette.
    { name: 'Jamendo • Musique libre', type: 'jamendo', value: '', license: 'Creative Commons (Jamendo)', downloadable: true },
    // BD libres (fichiers .cbz sous licence libre, vérifiés un par un).
    { name: 'BD libres • Internet Archive', type: 'internet_archive_comics', value: '', license: 'Licences libres (vérifiées par BD)', downloadable: true },
    ...CUSTOM_APIS.filter(apiReady).map((a) => ({
      name: a.name, type: 'custom_api', value: a.value, config: a.config || {},
      license: a.license || '', downloadable: a.downloadable !== false, allowHttp: a.allowHttp !== false
    })),
    ...TELEGRAM.map(([n, u]) => ({ name: n, type: 'telegram', value: u, license: 'Contenu de l’administrateur', downloadable: true })),
    ...YOUTUBE.map(([n, u]) => ({ name: n, type: 'youtube', value: u, license: '', downloadable: false })),
    // Recherche d'un film par son titre sur YouTube (méthode officielle). Nécessite YOUTUBE_API_KEY sur Render.
    { name: 'YouTube • Recherche officielle', type: 'youtube_search', value: '', license: '', downloadable: false },
    // Vidéos libres PeerTube (recherche publique, sans clé) et vidéos Dailymotion (ouvertes dans l'appli Dailymotion).
    { name: 'PeerTube • Vidéos libres', type: 'peertube', value: '', license: 'Creative Commons (PeerTube)', downloadable: true },
    { name: 'Dailymotion', type: 'dailymotion', value: '', license: '', downloadable: false }
  ];
}
