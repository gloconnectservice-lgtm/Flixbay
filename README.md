# Flixbay

Application Android de divertissement : télévision en direct, radio, musique, podcasts, vidéos et lecture, avec un serveur Node.js.

## Fonctions

- Accueil, Explorer, Gratuits, Ma liste, Profil et Premium
- Télévision en direct, radios, musique et podcasts
- Flux YouTube, Dailymotion et PeerTube
- Fiches de films et séries, lecture de bandes dessinées
- Mini-lecteur audio avec disque tournant
- Téléchargements, avec enregistrement sur le téléphone
- Navigateur intégré avec filtrage des publicités
- Comptes : inscription, connexion, mot de passe oublié, suppression
- Abonnements : Standard (1 appareil) et Premium (2 appareils)
- Administration : sources, publicités, liens du navigateur, chaînes désactivées

## Organisation

| Dossier | Contenu |
|---|---|
| `app/` | Application Flutter |
| `api/` | Serveur Fastify et base MongoDB |
| `codemagic.yaml` | Construction des APK |

## Hébergement

- **Serveur :** Render
- **Base de données :** MongoDB Atlas
- **Relais et cache :** Cloudflare Workers (maintient aussi le serveur éveillé)
- **E-mails :** Brevo
- **APK :** Codemagic

## Variables d'environnement du serveur

Les valeurs se saisissent chez l'hébergeur, **jamais dans le dépôt**.

| Variable | Rôle |
|---|---|
| `MONGODB_URI` | Connexion à la base |
| `JWT_SECRET` | Signature des sessions |
| `ADMIN_EMAIL`, `ADMIN_PASSWORD` | Compte administrateur |
| `TMDB_TOKEN` | Fiches films et séries |
| `YOUTUBE_API_KEY` | Flux YouTube |
| `JAMENDO_CLIENT_ID` | Musique |
| `BREVO_API_KEY`, `MAIL_SENDER` | Mot de passe oublié |
| `PROXY_KEY` | Liaison avec le relais Cloudflare |
| `TRAFFIC_LIMIT_MB` | Plafond mensuel de trafic des listes |
| `PAYMENT_SIMULATION` | Paiement fictif, à retirer avant l'ouverture au public |

## Lancer le serveur

```bash
cd api
npm install
npm start
```

Node.js 18 ou plus récent. Test de disponibilité : `GET /health`.

## Construire l'application

1. Dans Codemagic, ajouter la clé de signature Android sous le nom `flixbay_key`.
2. Lancer le workflow `flixbay-apk-test` sur la branche `main`.

La clé de signature et son mot de passe ne doivent jamais être ajoutés au dépôt.

## Analyse des chaînes

Le serveur teste les chaînes TV chaque mercredi (heure du Bénin) et désactive celles qui sont clairement introuvables. L'administrateur peut les regarder et les réactiver.

## État du projet

En préparation. Le paiement est encore simulé.

## Crédits

Ce produit utilise l'API TMDB mais n'est ni approuvé ni certifié par TMDB.
