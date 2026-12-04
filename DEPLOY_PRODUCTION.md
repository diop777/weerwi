# Guide de Déploiement Production & Publication Stores — WeerWi v7.0

## 1. Mise en ligne HTTPS en 1 clic (Render.com ou Fly.io)
Le `Dockerfile` racine embarque **à la fois** l'API FastAPI (NASA JPL DE421) **et** la PWA Flutter Web (`flutter/build/web`).

### Option A — Render.com (Recommandé, gratuit/rapide)
1. Connectez votre dépôt GitHub `diop777/weerwi` sur [render.com](https://render.com) → **New → Blueprint**.
2. Render détecte automatiquement `render.yaml`, génère `WEERWI_JWT_SECRET`, monte le disque persistant `/data/weerwi.db` et déploie WeerWi en **HTTPS** (`https://weerwi-app.onrender.com`).
3. Dès que l'URL HTTPS est active, la **boussole magnétique Web**, la **géolocalisation GPS précise** et l'**installation PWA 1 clic** fonctionnent automatiquement sur tous les smartphones.

### Option B — Fly.io
```bash
fly launch --copy-config
fly volumes create weerwi_data --size 1
fly secrets set WEERWI_JWT_SECRET="$(openssl rand -base64 48)"
fly deploy
```

## 2. Activer les vrais SMS OTP, E-mails OTP et Notifications Push (Firebase)
Ajoutez simplement vos clés dans les variables d'environnement du serveur (voir `.env.example`) :
- **Firebase Push** : placez `google-services.json` dans `flutter/android/app/`, `GoogleService-Info.plist` dans `flutter/ios/Runner/`, et configurez `FIREBASE_SERVICE_ACCOUNT_JSON` sur le serveur.
- **SMS OTP (Twilio)** : `TWILIO_ACCOUNT_SID`, `TWILIO_AUTH_TOKEN`, `TWILIO_FROM_NUMBER`.
- **E-mail OTP (Resend)** : `RESEND_API_KEY`, `RESEND_FROM`.

## 3. Compiler l'APK / AAB signé Android (Play Store)
1. Générez (ou utilisez) votre clé de signature :
   ```bash
   keytool -genkey -v -keystore flutter/android/app/weerwi-release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias weerwi
   ```
2. Créez `flutter/android/key.properties` (ignoré par `.gitignore`) :
   ```properties
   storePassword=VOTRE_MOT_DE_PASSE
   keyPassword=VOTRE_MOT_DE_PASSE
   keyAlias=weerwi
   storeFile=weerwi-release.jks
   ```
3. Compilez l'application Android pointant vers votre URL HTTPS publique :
   ```bash
   cd flutter
   flutter build apk --release --dart-define=API_BASE=https://weerwi-app.onrender.com
   flutter build appbundle --release --dart-define=API_BASE=https://weerwi-app.onrender.com
   ```
   - APK testable directement sur téléphone : `flutter/build/app/outputs/flutter-apk/app-release.apk`
   - AAB prêt pour Google Play Console : `flutter/build/app/outputs/bundle/release/app-release.aab`
