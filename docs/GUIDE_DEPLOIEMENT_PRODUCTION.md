# Guide de Déploiement en Production — WeerWi (v9.0)

Ce guide rassemble toutes les étapes exactes, dans l'ordre, pour mettre **WeerWi** en ligne sur Internet (Web PWA + API HTTPS), sur **Google Play Store (Android)** et sur **Apple App Store (iOS)** avec vos revenus **Google AdMob** et **WeerWi Pro**.

---

## 1. Déployer le Serveur Backend + Base PostgreSQL (Render.com)

Le fichier `render.yaml` est déjà configuré dans le dépôt GitHub `https://github.com/diop777/weerwi`.

1. Créez un compte sur https://render.com (connexion GitHub).
2. Cliquez sur **New + -> Blueprint**.
3. Sélectionnez `diop777/weerwi` (branche `main`) et cliquez sur **Apply**.
4. Render crée automatiquement `weerwi-db` (PostgreSQL) et `weerwi-app` (Docker FastAPI + Web PWA) sur `https://weerwi-app.onrender.com`.
5. Vérifiez :
   - `https://weerwi-app.onrender.com/health/detailed` -> `"status": "ok"`, `"engine": "postgresql"`
   - `https://weerwi-app.onrender.com/privacy?lang=fr` (URL obligatoire pour Play Store & App Store)
   - `https://weerwi-app.onrender.com/terms?lang=fr`

---

## 2. Configurer Google AdMob (Revenus Publicitaires)

1. Créez un compte sur https://admob.google.com.
2. Ajoutez **WeerWi (Android)** et **WeerWi (iOS)** pour obtenir vos IDs d'application (`ca-app-pub-XXXX~YYYY`).
3. Créez 3 blocs par plateforme : **Bannière**, **Large Banner (320x100)**, **Interstitiel**.
4. Remplacez les IDs de test dans :
   - `flutter/android/app/src/main/AndroidManifest.xml` (`com.google.android.gms.ads.APPLICATION_ID`)
   - `flutter/ios/Runner/Info.plist` (`GADApplicationIdentifier`)
5. Dans **Render -> weerwi-app -> Environment**, ajoutez `ADMOB_PUBLISHER_ID=pub-VOTRE_NUMERO` et vérifiez `/app-ads.txt`.

---

## 3. Configurer Firebase Push (FCM)

1. Créez un projet `WeerWi` sur https://console.firebase.google.com.
2. Placez `google-services.json` dans `flutter/android/app/google-services.json`.
3. Placez `GoogleService-Info.plist` dans `flutter/ios/Runner/GoogleService-Info.plist`.
4. Ajoutez la clé JSON de compte de service Firebase dans Render (`FIREBASE_SERVICE_ACCOUNT_JSON`).

---

## 4. Publier sur Google Play Store (Android `.aab`)

### Générer votre clé de signature (1 seule fois)
```powershell
keytool -genkey -v -keystore C:\Users\HP\weerwi-upload-keystore.jks -storetype JKS -keyalg RSA -keysize 2048 -validity 10000 -alias weerwi
```

Créez `flutter/android/key.properties` (ignoré par Git) :
```properties
storePassword=VOTRE_MOT_DE_PASSE
keyPassword=VOTRE_MOT_DE_PASSE
keyAlias=weerwi
storeFile=C:\\Users\\HP\\weerwi-upload-keystore.jks
```

### Compiler le `.aab` de production
```powershell
cd C:\Users\HP\.gemini\antigravity\scratch\WeerWi\flutter

flutter build appbundle --release `
  --dart-define=API_BASE_URL=https://weerwi-app.onrender.com `
  --dart-define=ADMOB_ANDROID_BANNER_ID=ca-app-pub-VOTRE_ID/BANNER `
  --dart-define=ADMOB_ANDROID_INLINE_ID=ca-app-pub-VOTRE_ID/INLINE `
  --dart-define=ADMOB_ANDROID_INTERSTITIAL_ID=ca-app-pub-VOTRE_ID/INTERSTITIAL
```

### Soumettre sur Google Play Console (25 $ une fois)
1. Politique de confidentialité : `https://weerwi-app.onrender.com/privacy?lang=fr`.
2. Déclarez les 2 abonnements WeerWi Pro : `weerwi_pro_monthly` (990 FCFA / 1,99 $) et `weerwi_pro_yearly` (7 900 FCFA / 14,99 $).
3. Importez `flutter/build/app/outputs/bundle/release/app-release.aab`.

---

## 5. Publier sur Apple App Store (iOS `.ipa`)

1. Compte Apple Developer (https://developer.apple.com — 99 $/an) + App Store Connect (`com.weerwi.app`).
2. Déclarez les 2 abonnements : `weerwi_pro_monthly` et `weerwi_pro_yearly`.
3. Compilez sur Mac ou via **Codemagic.io** :
```bash
cd flutter
flutter build ipa --release \
  --dart-define=API_BASE_URL=https://weerwi-app.onrender.com \
  --dart-define=ADMOB_IOS_BANNER_ID=ca-app-pub-VOTRE_ID/BANNER_IOS \
  --dart-define=ADMOB_IOS_INLINE_ID=ca-app-pub-VOTRE_ID/INLINE_IOS \
  --dart-define=ADMOB_IOS_INTERSTITIAL_ID=ca-app-pub-VOTRE_ID/INTERSTITIAL_IOS
```
4. Envoyez sur App Store Connect via Transporter/Xcode, validez 24h via TestFlight puis soumettez.
