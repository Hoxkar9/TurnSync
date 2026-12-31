# Laboratorio local de TurnSync en Android

Esta compilación de pruebas funciona sin Internet. Se mantiene la demo del cuadrante y del importador en «Abrir demo local». Usa exclusivamente nombres inventados, contraseñas de prueba y documentos ficticios. El laboratorio simula las cuentas en un único teléfono. No comprueba titularidad de correo, no envía mensajes y no sincroniza datos. El reloj del dispositivo determina la caducidad. Los datos no se migran a Firebase. Las comprobaciones del servidor se ejecutan por separado en los emuladores de GitHub.

## Recorrido recomendado

1. Extrae el ZIP y pulsa sobre app-debug.apk. Elige Actualizar. Abre «Laboratorio local» y crea el administrador inicial con el alias ficticio `prueba01` y una contraseña de prueba de 8 a 100 caracteres. Guarda esa contraseña. El laboratorio no tiene recuperación por correo.
2. Crea Alfa y Beta. Despliega Alfa, pulsa «Crear centro» y añade Norte y Sur. Edita el nombre o desactiva y reactiva la empresa para comprobar el estado.
3. En Norte crea «Consulta» con Directorio y Mi cuadrante. Edita el rango con el lápiz. En Sur crea otro rango. Cada centro gestiona sus propios rangos. El administrador inicial controla todas las empresas y puede invitar administradores independientes.
4. En Alfa pulsa «Invitar administrador». Escribe `alfa01` y copia la provisional. Se muestra una vez. Cierra sesión, pulsa «Activar invitación», indica el alias, pega la provisional y elige una contraseña ficticia distinta. Pulsa «Entrar con perfil». Comprueba que Beta no aparece.
5. Con el administrador de Alfa, invita a dos trabajadores en Norte y uno en Sur. Elige primero el rango y utiliza un alias único para cada uno. Activa las invitaciones como en el paso anterior. Puedes renovarlas, anularlas y probar la caducidad de 24 horas. Renovar invalida el código previo. No compartas códigos por canales reales.
6. Comprueba que el directorio de Norte solo contiene trabajadores activos de Norte. Desactiva un perfil, prueba el acceso, reactívalo y cambia su rango. Revisa el registro de actividad. El permiso de cuadrante muestra el estado sin jornadas publicadas. El calendario de ejemplo y el importador completo están en la demo. El permiso de PDF permite abrir la vista privada.
7. El administrador inicial puede restablecer únicamente el laboratorio. Esta opción borra todos sus perfiles, empresas y eventos tras confirmar. No borres los datos Android de la aplicación para hacerlo, porque perderías también la demo.

Los alias tienen entre 3 y 24 caracteres, empiezan por una letra latina sin tilde y admiten números, punto, guion y guion bajo. Se muestran con el dominio reservado example.invalid. Una identidad corresponde a un único perfil de prueba. Se guardan verificadores con sal para las contraseñas y resúmenes para las invitaciones. El resto de datos está en preferencias locales. No uses este entorno para proteger datos reales.

## Compilación

En Linux con el entorno Flutter del repositorio ejecuta `TURNSYNC_LAB=true flutter build apk --debug --dart-define=TURNSYNC_LAB=true`. La variable de Gradle selecciona el manifiesto sin INTERNET ni FirebaseInitProvider y la constante Dart evita inicializar Firebase. El flujo de PR comprueba el manifiesto final y usa una firma efímera. Solo el artefacto con firma permanente sirve para actualizar la instalación distribuida.
