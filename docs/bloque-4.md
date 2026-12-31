# Bloque 4 · Cambios de turno en Android

## Primera prueba en un teléfono

1. Actualiza la APK sin desinstalar. Abre **Laboratorio local**. Conserva tus perfiles anteriores y usa solo datos inventados. La demo y su importador siguen separados. El botón Cambios de turno de la demo abre el laboratorio para identificar al usuario.
2. En una empresa de prueba, edita con el lápiz el rango de cada trabajador y marca **Mi cuadrante** y **Solicitar cambios**. En cada centro se usan rangos propios. Activa tres trabajadores, por ejemplo alba, bruno y carla. Para reproducir las fechas siguientes utiliza una empresa con esos tres trabajadores activos antes de generar el mes.
3. Desde el administrador despliega la empresa y pulsa **Cambios de turno**. Se abre el mes siguiente. **Reglas** permite configurar esa empresa. Cada trabajador comienza en la categoría ficticia A. Usa el selector de trabajador y el lápiz para modificarla. Los códigos de categoría son independientes del rango de acceso.
4. Genera un borrador ficticio. Se ordenan los perfiles alfabéticamente. El día 1 se ofrecen M, T y T respectivamente. Puedes pulsar cualquier día del borrador para ajustar el código. Publica el definitivo después de comprobar los tres perfiles. El original se bloquea, y los trabajadores añadidos después podrán entrar en el siguiente borrador. El anual orientativo y las vistas previas PDF no publican jornadas en este laboratorio.
5. Cierra sesión, entra como alba y abre **Cambios de turno**. Toca el día 1, deja la misma fecha, selecciona T y pulsa **Buscar compatibles**. Marca bruno y carla y envía. Si falta alguien, revisa activación, rango, categoría, descansos y centro.
6. Entra como bruno y abre **Solicitudes → Recibidas**. Despliega la solicitud y acepta. En el perfil de carla debe aparecer cancelada. El calendario todavía conserva los turnos anteriores.
7. Desde la empresa del administrador abre **Solicitudes → Pendiente de validación** y valida. También puedes delegar la validación en un tercer perfil del mismo centro. No puede aprobar su propio cambio. Los cruces de centro requieren administrador cuando hay revisión manual.
8. Entra en cada perfil y compara el calendario con **Ver original**. Comprueba turno, terminal, horas y registro. Desde la solicitud aprobada pide la reversión. La otra persona debe aceptar y, en modo manual, el gestor debe validar otra vez. Si el turno se ha vuelto a modificar, se bloquea la reversión antigua.
9. Para probar libres, ofrece el trabajo de alba del día 3 a cambio del turno de bruno del 5. Las dos jornadas de descanso correspondientes deben ser L. LC, LV, V, B, P, F y D quedan protegidos. Para probar el tablón actívalo en Reglas y usa **Publicar para todos los compatibles**. Se dirige a los compatibles de ese momento. Desactivarlo cancela ofertas aún sin aceptar.
10. Consulta **Notificaciones** e **Histórico anual**. El historial incluye solicitudes que afectan a ese año. Los avisos son locales. Se recalculan al abrir, actualizar o realizar operaciones. No hay envío de correos, push ni sincronización entre móviles.

## Criterios de la simulación

- Por defecto hay validación posterior, sin antelación ni cupos, con caducidad de 72 horas. Se admiten cruces de centro dentro de una empresa. El tablón, los cambios de duración distinta y los libres entre meses empiezan desactivados. Solo coinciden categorías iguales o pares explícitos como A/B,B/C.
- Se transfieren horario y centro. Para dos fechas diferentes se permutan las jornadas completas de ambos días con descansos L opuestos. El límite cuenta un intercambio por periodo afectado, por persona. Una reversión restaura el cupo original y no consume otro. La semana empieza el lunes.
- Horarios ficticios M 06–14, T 14–22, N 22–06, E 05–13, M8 08–16, M10 10–18, H 08–14. El resumen mensual imputa la jornada al día de inicio. Los límites de semana y año reparten las noches por medianoche.
- Se comprueban los intervalos publicados de ambos perfiles, solapamientos, descansos y máximos. Valores iniciales de ejemplo de 12 h entre jornadas, 36 h continuas por semana, 9 h por jornada, 40 h semanales y 1.800 h anuales. No certifican el cumplimiento legal. El reloj y la zona son los del dispositivo. Faltan contrastar convenio, excepciones, calendario completo, festivos y restricciones contractuales individuales antes del uso laboral.
- Los cupos y las condiciones se revisan de nuevo al aceptar y al validar. Cada grupo reserva sus días mientras esté abierto. Una oferta incompatible o duplicada se bloquea. La primera aceptación válida cierra las demás. Retirar afecta a la solicitud seleccionada. No hay edición directa de turnos definitivos.

## Persistencia y servidor pendiente

El laboratorio guarda cada operación en la misma instantánea local que perfiles y permisos, separada por empresa. Se conserva el original, las revisiones, solicitudes, participantes y eventos. Restablecer el laboratorio también elimina los intercambios. SharedPreferences no es una base transaccional distribuida.

El motor Dart de lib/core/exchange.dart se ejecuta en memoria mediante ExchangeCommand y ExchangeStore. En functions/exchange-store.js hay un adaptador de almacenamiento de servidor sin endpoint público. La prueba de Firestore en emuladores inyecta un cálculo ficticio y comprueba escrituras concurrentes, versiones obsoletas, historial, avisos y reversión de la transacción al fallar. No prueba la integración remota de todo el motor.

Antes de habilitar el servidor hacen falta autenticación y reloj de servidor, conectar un motor de reglas de confianza equivalente al de Dart, transacciones para todas las fases y grupos, versionar políticas y cuadrantes, implementar el reparto de notificaciones y probar dos dispositivos. No se debe aceptar del cliente el actor, el resultado del cálculo ni los permisos. Firebase permanece en Spark y no hay despliegue.
