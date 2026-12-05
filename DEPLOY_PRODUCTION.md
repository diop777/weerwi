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

## 4. Activer vos vrais revenus Google AdMob (Android & iOS)
WeerWi intègre déjà le SDK officiel **`google_mobile_ads`** (bannière adaptative discrète au-dessus de la barre de navigation + interstitiel anti-spam limité à 1 fois / 5 min après téléchargement PDF, jamais pendant la Qibla).

1. Créez votre application sur [admob.google.com](https://admob.google.com) et récupérez vos IDs :
   - **Android App ID** → remplacez `ca-app-pub-3940256099942544~3347511713` dans `flutter/android/app/src/main/AndroidManifest.xml`.
   - **iOS App ID** → remplacez `ca-app-pub-3940256099942544~1458002511` dans `flutter/ios/Runner/Info.plist`.
2. Passez vos vrais **Ad Unit IDs** (Bannière & Interstitiel) directement au moment du build release :
   ```bash
   flutter build appbundle --release \
     --dart-define=API_BASE=https://weerwi-app.onrender.com \
     --dart-define=ADMOB_ANDROID_BANNER_ID=ca-app-pub-XXXX/BANNER_ANDROID \
     --dart-define=ADMOB_ANDROID_INTERSTITIAL_ID=ca-app-pub-XXXX/INTER_ANDROID
   ```
   *(Pour iOS : utilisez `ADMOB_IOS_BANNER_ID` et `ADMOB_IOS_INTERSTITIAL_ID`.)*

