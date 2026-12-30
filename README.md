# TurnSync

Bloque 1 · Aplicación Flutter de cuadrantes multiempresa. Android es la plataforma inicial. Se incluyen proyectos para iOS, Windows, macOS y web.

En la bienvenida puedes cambiar de español a inglés. Pulsa **Iniciar sesión**, selecciona una empresa ficticia y pulsa **Entrar en la demo**. Las siete secciones muestran pantallas provisionales. La flecha vuelve a la pantalla anterior y cerrar sesión vuelve a la bienvenida. No hay contraseñas, persistencia, Firebase ni datos personales.

## Descargar e instalar desde Android

1. Abre [TurnSync Android en GitHub Actions](https://github.com/Hoxkar9/TurnSync/actions/workflows/android.yml) en el navegador e inicia sesión en GitHub. Si faltan controles, activa la vista de escritorio.
2. Elige una ejecución correcta de la rama y el commit que quieras probar. En **Artifacts**, descarga **TurnSync-debug**. El enlace requiere acceso al repositorio y un artefacto vigente.
3. En **Archivos → Descargas**, extrae el ZIP y abre **app-debug.apk**. Si Android lo pide, permite temporalmente instalar aplicaciones de esa fuente y pulsa **Instalar**. Revoca ese permiso al terminar.
4. Si hay un conflicto de firma con otra compilación debug, desinstala la copia anterior solo si puedes perder sus datos. Usa únicamente artefactos de confianza. Este APK es de pruebas.

El flujo se ejecuta en Pull Requests hacia main y al integrar cambios en main. Una vez presente en la rama predeterminada, también se puede lanzar desde **Actions → TurnSync Android → Run workflow** seleccionando la rama. Permite generar el APK desde el móvil sin instalar herramientas de desarrollo.

## Compilación local

Instala Flutter estable 3.32.8 con Dart 3.8 integrado, JDK 17 y Android SDK con herramientas de línea de comandos y API 35. Acepta las licencias con `flutter doctor --android-licenses`. Desde la raíz del proyecto ejecuta:

```sh
flutter doctor -v
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
```

El APK queda en `build/app/outputs/flutter-apk/app-debug.apk`. Para desarrollo conecta un Android con depuración USB o inicia un emulador y usa `flutter run`. Para web usa `flutter run -d chrome`. iOS y macOS requieren macOS y Xcode. Windows requiere Visual Studio con desarrollo de escritorio C++.

## Organización

- `lib/main.dart` configura el idioma e inyecta el directorio.
- `lib/core` agrupa traducciones, tema y pertenencias por empresa, centro y categoría. Para personalizar la marca usa los parámetros de `companyTheme`.
- `lib/data/demo.dart` implementa `Directory` en memoria. Una implementación futura podrá consultar Firebase. Los permisos locales son ilustrativos y requerirán validación en servidor.
- `lib/features` contiene acceso y menú. Las pruebas cubren navegación, idiomas y aislamiento de permisos.

El identificador móvil provisional es `app.turnsync.mobile`. Revísalo antes de registrar servicios o distribuir la aplicación.
