// Adresse de l'API. Elle est fixée à la construction de l'APK :
//   flutter build apk --dart-define=API_URL=https://votre-api.onrender.com
// Valeur par défaut : 10.0.2.2 = votre PC depuis l'émulateur Android.
const apiBaseUrl = String.fromEnvironment(
  'API_URL',
  defaultValue: 'http://10.0.2.2:3000',
);
