# Firebase App Check (15.5)

App Check hace que Firebase acepte sólo pedidos que vienen del juego original
instalado desde Google Play (o de las páginas web reales), y no de un script que
use la API key (que es pública: está en el APK y en la web). Protege la cuota del
plan Spark (20k escrituras / 50k lecturas por día) y al mailer de pioneros.

## Qué hay

| Parte | Dónde | Cómo |
|---|---|---|
| Juego Android | `scripts/auth/app_check.gd` (autoload `AppCheck`) + plugin `addons/coronados_appcheck` | Desafío (REST) → token de Play Integrity (plugin, "classic request", nonce = desafío) → `exchangePlayIntegrityToken` (REST) → header `X-Firebase-AppCheck`. Caché 1 h, se renueva sola 5 min antes, reintento cada 60 s si falla. Sin token el pedido sale igual. |
| Peticiones | `auth_service.gd` (`_request`), `cloud_save.gd` (`_request`), `friends_service.gd` (`_call`) | Suman el header si hay token. |
| pioneros.html | script del formulario | reCAPTCHA Enterprise (`action: fire_app_check`) → `exchangeRecaptchaEnterpriseToken` → header en el `documents:commit`. Espera el token como mucho 5 s. |
| pioneros-admin.html | SDK 10.12.2 | `initializeAppCheck` con `ReCaptchaEnterpriseProvider`. |
| Privacidad | `web/privacidad.html` | Play Integrity, reCAPTCHA y su cookie declarados. |

Ids (no son secretos): app Android `1:425885621323:android:819dddeca6b2dc305981ce`
(en `data/firebase.json` → `app_check`), app web `1:425885621323:web:1379699cc49625c35981ce`,
clave reCAPTCHA Enterprise `6Lc1d0QuAAAAAMbl9zOPONuJi3s4kTxDBUQAtoCt` (dominios:
coronadosdegloria.web.app, coronadosdegloria.firebaseapp.com, localhost), número de
proyecto 425885621323. La Browser key permite `firebaseappcheck.googleapis.com`
además de Firestore, Identity Toolkit y Secure Token.

El plugin se compila con `addons/coronados_appcheck/android/build_aar.sh` (baja las
clases de Play Integrity de maven.google.com sólo para compilar; al exportar, Gradle
agrega `com.google.android.play:integrity:1.6.0`).

## Pruebas

- PC: `godot --headless --path . -s res://tools/dev/appcheck_check.gd` con un token de
  depuración en `user://appcheck_debug_token.txt` (el de esta PC está en
  `D:\Users\Family\Tools\keystores\appcheck_debug_token.txt`; dado de alta en Firebase
  como "Emulador PC (Claude)"). **Nunca** poner un token de depuración dentro del juego
  exportado: sería un pase libre para cualquiera que abra el APK.
- Emulador: el plugin carga y el flujo llega a Play Integrity; con el Play Store del
  emulador desactualizado falla con -14 y el juego sigue sin token (esperado).
- Web: Edge con Playwright sobre `localhost`: canje 200 y el alta sale con el header.

## Estado: SIN obligar (sólo métricas)

Hoy Firebase acepta pedidos con y sin token. Antes de obligar:

1. **Play Console** (cuenta de Juan José) → Integridad de la app:
   - ✅ SHA-256 de la llave de firma de apps de Google (C0:F8:08:25…) registrado en
     Firebase el 10/12/2026, junto con la de subida (E9:6C:55…) y la de debug (54:B8:4D…).
   - **vincular el proyecto de Cloud** `coronadosdegloria` (425885621323) en la
     sección Play Integrity API.
2. Subir a la prueba cerrada un build con el plugin (versionCode nuevo).
3. Mirar Firebase Console → App Check → APIs (Cloud Firestore, Authentication):
   esperar a que casi todos los pedidos sean "verificados".
4. Recién ahí **obligar** Firestore (y después Authentication).

Al obligar dejan de andar sin token:
- los APK de GitHub (instalados a mano: Play Integrity no los reconoce) → partida en
  la nube y amigos;
- versiones del juego anteriores a la 15.5;
- el chequeo en segundo plano de solicitudes de amistad de `NotifReceiver.java`
  (habla con Firestore desde Java sin token). Antes de obligar, sumarle Play Integrity
  o aceptar que ese aviso deje de llegar.

El mailer (Apps Script con OAuth de sarceapps) no se ve afectado.
