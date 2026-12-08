// Pages légales publiques : /privacy (confidentialité) et /terms (conditions d'utilisation).

const EDITEUR = 'GloConnect Service';
const CONTACT = 'gloconnectservice@gmail.com';
const MAJ = '8 décembre 2026';

const page = (title, body) => `<!doctype html>
<html lang="fr"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>${title} – Flixbay</title>
<style>
  :root { color-scheme: light dark; }
  body { font-family: system-ui, sans-serif; line-height: 1.55; max-width: 720px; margin: 0 auto; padding: 20px; }
  h1 { color: #b01a28; font-size: 1.6rem; }
  h2 { font-size: 1.1rem; margin-top: 1.6em; }
  small { opacity: .7; }
</style></head>
<body>
<h1>${title}</h1>
<small>Dernière mise à jour : ${MAJ}</small>
${body}
</body></html>`;

const privacy = page('Politique de confidentialité', `
<h2>1. Qui sommes-nous ?</h2>
<p>Flixbay est une application de découverte, de lecture et de téléchargement de films, séries, mangas, musiques, podcasts, radios et chaînes en direct. Les contenus proviennent de sources externes (plateformes ouvertes, flux RSS, flux en direct et liens) que l'éditeur configure depuis son espace d'administration. Flixbay n'héberge pas ces fichiers : ils restent chez leurs propriétaires. Éditeur : ${EDITEUR}. Contact : <a href="mailto:${CONTACT}">${CONTACT}</a>.</p>

<h2>2. Données que nous collectons</h2>
<p><b>Si vous créez un compte :</b> votre adresse e-mail, votre mot de passe (conservé sous une forme chiffrée irréversible : nous ne pouvons pas le lire), la date de création du compte et la liste de vos favoris.</p>
<p><b>Uniquement sur votre téléphone :</b> vos téléchargements (les fichiers et la liste), vos réglages, le compteur de data et les contenus mis en cache. Ces données ne sont pas envoyées à nos serveurs.</p>
<p><b>Données techniques :</b> comme tout service en ligne, notre hébergeur enregistre l'adresse IP et l'heure des requêtes dans des journaux, pour la sécurité et le bon fonctionnement du service.</p>
<p>Flixbay ne demande pas l'accès à votre position, vos contacts, vos photos ni votre microphone. Il n'y a, à ce jour, ni publicité ciblée ni outil de pistage publicitaire dans l'application.</p>

<h2>3. Pourquoi nous utilisons ces données</h2>
<p>Pour créer et sécuriser votre compte, sauvegarder vos favoris, faire fonctionner l'application, prévenir les abus et répondre à vos demandes.</p>

<h2>4. Services tiers</h2>
<p>Flixbay s'appuie sur des services externes, qui peuvent recevoir votre adresse IP lorsque votre téléphone les contacte : TMDB et AniList (fiches et affiches), Internet Archive et Wikimedia Commons (contenus sous licence libre), Jamendo (musique), Radio Browser (annuaire de radios), YouTube (vidéos lues dans le lecteur intégré de YouTube, soumis à la politique de confidentialité de Google), ainsi que nos hébergeurs : Render (serveur, Francfort) et MongoDB Atlas (base de données, Irlande).</p>
<p>Lorsque vous lisez ou téléchargez un contenu, votre téléphone contacte directement le site qui l'héberge (flux RSS, serveur d'une chaîne ou d'une radio, lien direct). Ce site reçoit alors votre adresse IP et applique sa propre politique de confidentialité. Certains liens peuvent utiliser le protocole http, non chiffré.</p>

<h2>5. Durée de conservation</h2>
<p>Vos données de compte sont conservées tant que votre compte existe. Vous pouvez demander sa suppression à tout moment (voir ci-dessous) ; elle est effectuée dans un délai de 30 jours.</p>

<h2>6. Vos droits</h2>
<p>Vous pouvez demander l'accès à vos données, leur rectification, leur suppression ou vous opposer à leur traitement en écrivant à <a href="mailto:${CONTACT}">${CONTACT}</a>. Pour supprimer votre compte, envoyez un e-mail depuis l'adresse du compte avec l'objet « Suppression de compte ». Vous pouvez aussi saisir l'autorité de protection des données de votre pays.</p>

<h2>7. Sécurité</h2>
<p>Les échanges avec nos serveurs sont chiffrés (HTTPS), les mots de passe sont chiffrés de façon irréversible et l'accès d'administration est restreint. Aucun système n'étant infaillible, nous ne pouvons toutefois pas garantir une sécurité absolue.</p>

<h2>8. Enfants</h2>
<p>Flixbay n'est pas destiné aux enfants de moins de 13 ans. Nous ne collectons pas sciemment leurs données.</p>

<h2>9. Droits d'auteur et signalement</h2>
<p>Les contenus affichés proviennent de sources tierces et restent soumis à leurs propres droits et licences (lorsqu'elle est connue, la licence est indiquée sur la fiche du contenu). Si vous pensez qu'un contenu porte atteinte à vos droits, écrivez-nous en indiquant l'œuvre concernée, le lien et la preuve de vos droits : la source concernée sera désactivée rapidement.</p>

<h2>10. Modifications</h2>
<p>Nous pouvons mettre à jour cette politique. La date de dernière mise à jour figure en haut de cette page.</p>
`);

const terms = page("Conditions d'utilisation", `
<h2>1. Objet</h2>
<p>Flixbay (éditeur : ${EDITEUR}) permet de découvrir des films, séries, mangas, musiques, podcasts, radios et chaînes en direct, et de lire ou télécharger les contenus mis à disposition par des sources externes. Flixbay n'héberge pas ces contenus. En utilisant l'application, vous acceptez ces conditions.</p>

<h2>2. Usage personnel</h2>
<p>Les contenus sont destinés à un usage personnel. Chaque contenu reste soumis à ses propres droits et à sa propre licence (par exemple Creative Commons : mention de l'auteur obligatoire, usage commercial parfois interdit). Vous êtes responsable de l'usage que vous faites des contenus que vous téléchargez, et il vous appartient de respecter la licence ou les conditions du site qui les héberge. Les flux en direct (radios, chaînes) sont en lecture seule.</p>

<h2>3. Compte</h2>
<p>Vous êtes responsable de la confidentialité de votre mot de passe. Les informations fournies à l'inscription doivent être exactes. Nous pouvons suspendre un compte en cas d'abus ou de fraude.</p>

<h2>4. Comportements interdits</h2>
<p>Il est interdit de tenter de contourner la sécurité du service, d'accéder à des zones réservées, de copier ou revendre le catalogue, de télécharger ou diffuser des contenus que vous n'avez pas le droit d'utiliser, ou d'utiliser l'application pour diffuser des contenus illicites.</p>

<h2>5. Disponibilité et responsabilité</h2>
<p>Le service est fourni « en l'état », sans garantie de disponibilité permanente. Les contenus et métadonnées proviennent de services tiers ; nous ne garantissons pas leur exactitude. Notre responsabilité est limitée dans la mesure permise par la loi.</p>

<h2>6. Signalement de contenu</h2>
<p>Tout ayant droit peut demander le retrait d'un contenu en écrivant à <a href="mailto:${CONTACT}">${CONTACT}</a> avec le lien concerné et la preuve de ses droits. La source en cause sera désactivée rapidement.</p>

<h2>7. Contact</h2>
<p>Pour toute question sur ces conditions : <a href="mailto:${CONTACT}">${CONTACT}</a>.</p>
`);

export default async function legal(app) {
  app.get('/privacy', async (req, reply) => reply.type('text/html; charset=utf-8').send(privacy));
  app.get('/terms', async (req, reply) => reply.type('text/html; charset=utf-8').send(terms));
}
