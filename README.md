# TurnSync
[Configuración y pruebas del bloque 3 · Firebase y acceso multiempresa](BLOQUE3.md)


[Bloque 2 · Mi cuadrante e importación](docs/bloque-2.md)

Aplicación Flutter multiempresa. Android es la plataforma inicial. Selecciona un perfil ficticio de trabajador o gestión en el acceso. El calendario es de consulta y la importación requiere gestión. Las demás secciones siguen siendo provisionales. La demo usa almacenamiento local, sin Firebase ni datos personales.

## Descargar e instalar desde Android

1. Abre [TurnSync Android en GitHub Actions](https://github.com/Hoxkar9/TurnSync/actions/workflows/android.yml) en el navegador e inicia sesión en GitHub. Si faltan controles, activa la vista de escritorio.
2. Elige una ejecución correcta de main posterior al cambio de firma y con versión superior a la instalada. En **Artifacts**, descarga **TurnSync-debug-0.1.N**. El enlace requiere acceso al repositorio y un artefacto vigente.
3. En **Archivos → Descargas**, extrae el ZIP y abre **app-debug.apk**. Si Android lo pide, permite temporalmente instalar aplicaciones de esa fuente y pulsa **Instalar**. Revoca ese permiso al terminar.
4. Desde las compilaciones antiguas del bloque 1 hay que desinstalar una vez antes de instalar el primer APK de firma persistente. Guarda antes cualquier dato que quieras conservar. Después pulsa **Actualizar** en cada nueva instalación. Si vuelve a fallar, conserva la instalación y comprueba la firma y versión antes de borrar nada.

## Firma de prueba y actualizaciones

Los dos APK originales de la PR #1 y main tenían el mismo identificador `app.turnsync.mobile` y versión `0.1.0+1`. Los runners generaron certificados debug distintos (SHA-256 con prefijos `660f8ea8` y `7cb1dc91`). Android exige continuidad de firma para actualizar. La firma de pruebas es exclusiva para este canal, nunca para producción.

### Configuración inicial por un administrador

1. Desde una copia revisada de esta rama en un equipo privado con Bash, JDK 17, Git, OpenSSL, base64 y GitHub CLI, ejecuta `gh auth login` con una cuenta que pueda administrar secretos de Actions de Hoxkar9/TurnSync.
2. Ejecuta **una sola vez** `bash scripts/setup-test-signing.sh`. Si ya creaste los dos secretos manualmente, omite este paso. El script genera un PKCS12 RSA de 3072 bits con alias `turnsync` y contraseña aleatoria compartida por almacén y clave. En [Secrets and variables → Actions](https://github.com/Hoxkar9/TurnSync/settings/secrets/actions) comprueba los nombres `TURNSYNC_TEST_KEYSTORE` (PKCS12 en Base64) y `TURNSYNC_TEST_PASSWORD` (contraseña sin salto de línea). Base64 no cifra.
3. Haz una copia cifrada de `~/.turnsync-test-signing/test.p12` y guarda `password.txt` en un gestor de contraseñas. Elimina las copias sin cifrar tras verificar la recuperación. Nunca los pongas en Git, tickets, chats ni artefactos. Si falla la carga, conserva los originales. Para restaurar los secretos desde el directorio privado, usa únicamente la misma clave:

```bash
tr -d '\r\n' < password.txt | gh secret set TURNSYNC_TEST_PASSWORD -R Hoxkar9/TurnSync
base64 < test.p12 | tr -d '\r\n' | gh secret set TURNSYNC_TEST_KEYSTORE -R Hoxkar9/TurnSync
```

El flujo comprueba la huella SHA-256 pública del certificado de prueba antes de publicar. Si falla, revisa los secretos y recupera la clave original. No cambies la huella para aceptar una clave nueva.

Limita los permisos de escritura al repositorio y revisa cambios de workflows y scripts antes de integrarlos. La pérdida de la clave impide actualizar las instalaciones existentes por esta vía.

### Cada nueva versión

- Las PR validan dos APK consecutivos con una clave efímera y comparan los certificados. No se distribuyen ni se les inyectan los secretos de firma.
- Al integrar en main o ejecutar **Actions → TurnSync Android → Run workflow → main**, el flujo firma con los secretos, verifica el certificado, paquete y versiones y publica el ZIP. Sin secretos válidos falla antes de publicar. Descarga el APK de la ejecución de main, nunca una compilación local con firma debug.
- `versionCode = run_number × 100 + run_attempt` y `versionName = 0.1.<versionCode>`. Por ejemplo, la ejecución 8, intento 1, genera 801 y 0.1.801. Se reservan 99 intentos y puede haber saltos por las PR. Para avanzar, lanza una ejecución nueva, evita relanzar ejecuciones antiguas y conserva el flujo android.yml. Si se reinicia su contador, añade un desplazamiento superior al máximo distribuido antes de publicar.
- Para comprobar manualmente dos APK con Android Build Tools, compara `apksigner verify --print-certs archivo.apk` y `aapt dump badging archivo.apk`. Deben coincidir el certificado SHA-256 y el paquete y aumentar el código. Con un dispositivo de prueba conectado, usa `adb install -r archivo.apk` en orden ascendente y verifica que la segunda instalación devuelve Success sin desinstalar.

## Compilación local

Instala Flutter estable 3.32.8 con Dart 3.8 integrado, JDK 17 y Android SDK con herramientas de línea de comandos y API 35. Acepta las licencias con `flutter doctor --android-licenses`. Desde la raíz del proyecto ejecuta:

```sh
flutter doctor -v
flutter pub get
flutter analyze
flutter test
TURNSYNC_LAB=true flutter build apk --debug --dart-define=TURNSYNC_LAB=true
```

El APK queda en `build/app/outputs/flutter-apk/app-debug.apk`. Para desarrollo conecta un Android con depuración USB o inicia un emulador y usa `flutter run`. Para web usa `flutter run -d chrome`. iOS y macOS requieren macOS y Xcode. Windows requiere Visual Studio con desarrollo de escritorio C++.

## Organización

- `lib/main.dart` configura el idioma e inyecta el directorio.
- `lib/core` agrupa traducciones, tema y pertenencias por empresa, centro y categoría. Para personalizar la marca usa los parámetros de `companyTheme`.
- `lib/data/demo.dart` implementa `Directory` en memoria. Una implementación futura podrá consultar Firebase. Los permisos locales son ilustrativos y requerirán validación en servidor.
- `lib/features` contiene acceso y menú. Las pruebas cubren navegación, idiomas y aislamiento de permisos.

El identificador móvil provisional es `app.turnsync.mobile`. Revísalo antes de registrar servicios o distribuir la aplicación.

[Laboratorio interactivo aislado para Android](docs/laboratorio.md)

[Guía del bloque 4 · Cambios de turno en Android](docs/bloque-4.md)
