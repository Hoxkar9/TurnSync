# Bloque 3 · Cuentas y empresas en Android

## Qué puedes probar en Spark

Instala el APK firmado encima del anterior. «Abrir demo local» conserva los perfiles, el calendario y el importador del bloque 2. Usa datos ficticios. La demo y sus permisos ilustrativos están separados de las cuentas remotas. La aplicación recuerda la sesión de Firebase hasta que pulses el icono de salida en «Mi cuenta». Cierra sesión antes de compartir el dispositivo.

«Iniciar sesión» usa Firebase Authentication con el proyecto Android registrado. Puedes crear una cuenta de prueba desde Authentication → Usuarios en la consola, verificar el correo y probar la recuperación. Con las reglas de producción originales verás «Acceso bloqueado o servicio sin configurar». Es el resultado esperado. No se asigna ninguna empresa al iniciar sesión.

## Preparación manual para una prueba posterior

1. Mantén Spark y las reglas de denegación total mientras revisas esta PR. La aplicación incluye solo la configuración pública de cliente de Firebase. Restringe la clave de cliente a las API de Firebase necesarias y comprueba la política de contraseñas y las cuotas de correo en la consola. Nunca incluyas una cuenta de servicio en la aplicación.
2. Para probar los paneles después de aprobar las reglas, en Authentication crea tu usuario con contraseña única. Verifica el correo desde la app. Copia el UID de la consola. En Firestore (default), desde la consola administrativa crea la colección `owners`, documento con ese UID exacto y campo **booleano** `active` en true. No uses el correo como ID. Nadie puede crear propietarios desde el móvil mediante la app.
3. Tras la revisión, sustituye las reglas completas de Firestore en la consola por [firestore.rules](firestore.rules) y publica. No uses el modo de prueba. Vuelve a entrar. Comprueba con otra identidad sin asignación que no ve empresas. Para revocar el panel establece active en false. El panel requiere también el servidor para realizar cambios. Las reglas no se despliegan con el APK ni desde GitHub Actions.
4. **Antes de habilitar altas** hay que autorizar el servidor. El código de functions usa Cloud Functions de segunda generación en europe-southwest1. Su despliegue requiere Blaze. En Spark se prueba con emuladores. Usar un servidor propio requeriría adaptar las llamadas y validar allí los tokens. No actives facturación ni subas claves al repositorio para probar el APK.
5. Con el servidor habilitado, crea una empresa en el panel y añade un administrador. Este añade trabajadores, crea rangos y ajusta cada permiso mediante Heredar, Permitir o Denegar. La denegación individual prevalece. Suspender una empresa bloquea el acceso a sus datos de trabajo. Suspender una pertenencia afecta solo a esa empresa. Suspender una pertenencia también retira la empresa del selector.

## Primer acceso

El administrador entrega en privado la contraseña provisional de activación que se muestra una sola vez. Caduca en 24 horas. Renovarla invalida la anterior. Firebase Auth se inicializa con una contraseña aleatoria desconocida incluso para el administrador. El trabajador indica su correo en «Primer acceso o recuperar contraseña», abre el enlace de Firebase y establece una contraseña personal. Inicia sesión con ella, verifica el correo si se solicita y confirma la provisional. Se consume su resumen SHA-256 en una transacción y se exige volver a iniciar sesión. La provisional por sí sola nunca abre una sesión. Si ya hay una identidad verificada y activada, se conserva su contraseña y se crea otra pertenencia independiente. Una identidad preexistente sin verificar debe recuperar y verificar el correo antes de volver a intentar el alta.

## Límites y datos

- El propietario ve empresas y sus administradores. Los administradores no pueden nombrar otros administradores, cambiar sus propios permisos ni editar otra empresa. Las altas y renovaciones dejan registro de UID y hora. No se almacenan contraseñas en Firestore.
- Los permisos de directorio e historial abren consultas limitadas a 50 registros. El cuadrante personal admite lectura en companies/{empresa}/rosters/{uid} con mapa days de fechas ISO a códigos. La importación remota permite la vista privada de PDF local. No hay publicación a Firebase ni migración de la demo. Los cambios de turno siguen pendientes.
- El acceso remoto está habilitado solo en Android. Firestore no conserva una caché persistente y la interfaz espera respuestas del servidor. Los demás destinos mantienen la demo.

## Pruebas aisladas

Con Node 22, Java 25 y Flutter 3.32.8 desde la raíz:

```sh
npm ci --prefix functions
npm ci --prefix security
npx --yes firebase-tools@16.0.1 emulators:exec --project demo-turnsync --only firestore,auth,functions "npm --prefix security test"
flutter pub get
flutter analyze
flutter test
```

Las pruebas usan Auth y Firestore locales, ejecutan los manejadores de funciones en Node y comprueban las reglas con identidades simuladas. No prueban el envío real de correo, el transporte HTTPS de producción ni la instalación física.

## Prueba del servidor sin facturación

El flujo de GitHub Actions arranca también el emulador de Functions. El proyecto ficticio demo-turnsync se destruye al acabar. La prueba HTTP comprueba el rechazo de una llamada anónima y la creación autenticada de una empresa con su registro de auditoría. El resto combina pruebas de los manejadores, Auth y reglas Firestore. No se envían correos reales.

En una sesión local de los tres emuladores, el operador puede inicializar una única cuenta de propietario. Primero debe existir en Auth del emulador, con correo verificado, sin invitación pendiente. Desde una terminal con las variables de los emuladores configuradas, usa `node functions/bootstrap.js UID CORREO` sustituyendo ambos argumentos por los de esa identidad ficticia. La herramienta exige servidores locales, coteja ambos datos y registra el alta una sola vez. No existe una ruta pública de inicialización. En el panel, el propietario crea la empresa y usa «Añadir administrador» para la primera invitación. Los administradores solamente gestionan trabajadores de su empresa.

El servidor registra actor, hora, acción, destino y centro aplicable en cada cambio administrativo. Firestore rechaza las escrituras directas desde la aplicación. El registro del administrador muestra las últimas 50 operaciones. El directorio y registro de trabajadores con permiso se limitan a su propio centro. Los rangos con centro vacío se pueden asignar a toda la empresa. Los demás exigen coincidencia del centro. Cambiar el centro de un rango retira sus permisos heredados fuera del centro. Los permisos individuales son independientes. Invalidar una invitación anula su código y permite renovarlo. Suspender una cuenta retira su acceso y entrada de directorio solo en esa empresa.

### Desde Android mientras se mantiene Spark

1. Conserva la APK 0.1.3001 para seguir probando la demo. Esa compilación es anterior al nuevo servidor.
2. En GitHub abre la PR #4, entra en Checks y elige security → Firebase emulators. Comprueba el resultado de la última revisión. Puedes hacer lo mismo con debug y documents.
3. Deja las reglas de producción cerradas. No publiques reglas, no crees propietarios reales y no habilites Blaze. Los emuladores de GitHub no quedan accesibles desde el móvil.
4. Para pruebas interactivas de administración hará falta un entorno de emulación persistente y una compilación destinada a él, o un despliegue autorizado posterior. No expongas los puertos de los emuladores a Internet.

## Cierre del bloque 3 y pruebas pendientes del servidor real

El canal de GitHub Actions de main y las PR compilan el laboratorio aislado. La distribución de pruebas conserva el paquete, la firma permanente en main y las claves de almacenamiento separadas `turnsync.lab.v1` y `rosters.v1`. No desinstales ni borres los datos al actualizar. La persistencia local no sustituye una copia de seguridad. Las pruebas manuales comunicadas corresponden a la APK 0.1.4301.

**Estado de producción**. Mantener Spark, reglas cerradas y Functions sin desplegar. No ejecutar las instrucciones de configuración real anteriores hasta recibir autorización independiente. La APK de laboratorio no es un cliente de producción. La verificación en emuladores usa cuentas ficticias y no demuestra entrega real de correo ni acceso entre dispositivos.

### Lista de aceptación previa a producción

Realizar primero en un proyecto de pruebas separado, con autorización de infraestructura y costes. Registrar versión, fecha, dispositivo, resultado y evidencia sin credenciales para cada caso.

- [ ] Validar región, IAM de mínimo privilegio, restricciones de la clave pública, App Check, cuotas y protección frente a abuso. Confirmar denegación sin sesión y sin pertenencia, incluso mediante API directa.
- [ ] Verificar por un canal de confianza el primer propietario, revisar su recuperación y revocación y descartar la autoasignación. La herramienta bootstrap local solo sirve para emuladores.
- [ ] Comprobar entrega y enlaces de correo en Android, verificación, recuperación, primer acceso, segundo uso, cancelación, renovación y caducidad de 24 horas. Revisar altas duplicadas, identidades ya verificadas y fallos entre Auth y Firestore.
- [ ] Probar en dos móviles simultáneos con dos empresas y dos centros cada una. Comprobar lectura exclusiva del cuadrante propio, directorio y registro por centro, cambios de rango y denegaciones individuales. Probar un UID con pertenencias independientes.
- [ ] Revocar usuario, administrador y empresa con sesiones abiertas. Verificar los tiempos de invalidación del token y la reconexión tras pérdida de red. Confirmar que no reaparecen datos de otra sesión ni se pierden cuadrantes al reactivar.
- [ ] Revisar integridad y acceso al registro de operaciones, retención, recuperación de copias, reversión de reglas y procedimientos de incidencias. No almacenar claves privadas ni contraseñas en registros.
- [ ] Verificar la actualización física de la APK final sobre 0.1.4301 sin borrar datos. Antes de habilitar un cliente conectado, validar su separación del laboratorio y de la demo, incluyendo almacenamiento, copias Android y ausencia de migración automática.
