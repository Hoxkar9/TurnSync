# Bloque 2 · Mi cuadrante e importación

## Probar el calendario

Actualiza el APK firmado anterior sin desinstalar. En la bienvenida elige español o inglés. En el acceso ficticio selecciona el perfil y la empresa.

| Empresa | Centro | Categoría | Trabajadores | Mañana | Tarde | Noche | Desturne |
|---|---|---|---|---|---|---|---|
| Órbita | Atlas | OP-1 | A101, A102 | 07–15 | 15–23 | 23–07 | 10–14 |
| Zenit | Nova | SUP-2 | Z101, Z102 | 06–14 | 14–22 | 22–06 | 09–13 |

En **Mi cuadrante** alterna mes y semana. Las flechas simples cambian el periodo y las dobles cambian el año. **Hoy** centra el periodo en la fecha actual, resaltada en naranja. Pulsa un día para consultar sus datos. La semana empieza el lunes. Si atraviesa dos meses, el resumen corresponde al mes de la fecha de referencia.

Los códigos de la leyenda son LC libre de convenio, LV libre de vacaciones, M mañana, T tarde, N noche, L libre, V vacaciones, F festivo, P permiso, B baja y D desturne. Cada jornada con horario suma un día trabajado y sus minutos programados. D también tiene contador propio. Las noches se computan enteras en el día de inicio y muestran (+1). Son horas nominales de reloj, sin ajustes por horario de verano. Las demás jornadas sin horario no suman horas. Los perfiles de horarios y tipos se definen en `lib/core/roster.dart` por empresa, centro y categoría.

## Probar la importación en Android

1. Descarga un archivo de [ejemplos ficticios](../android/app/src/androidTest/assets). En GitHub usa **Download raw file**. No cargues documentos reales.
2. Entra con **Gestión · 101**, selecciona Zenit y abre **Importar cuadrantes**. El selector agrupa las combinaciones autorizadas de empresa, centro y categoría. La demo tiene un centro y una categoría por empresa. Selecciona Zenit · Nova · SUP-2 y julio de 2026 o Anual 2026.
3. Elige un archivo, revisa las columnas y pulsa **Vista previa**. Los ejemplos contienen Z101 el 14 de julio de 22:00 a 06:00 y Z102 el día 15 de 06:00 a 14:00. Revisa todos los datos incluso si no aparecen errores. El OCR puede confundir caracteres o columnas.
4. Usa **Asignar códigos** para equivalencias del documento o pulsa una fila para editarla. Excluir una fila solo la quita del borrador. Corrige todos los errores antes de publicar. Reasignar columnas vuelve a leer las filas originales.
5. Pulsa **Publicar** y comprueba el destino y el número de reemplazos. Cancelar mantiene el borrador. Confirmar sustituye únicamente los pares trabajador y fecha incluidos. Vuelve al menú para consultar el cambio o entra con otro trabajador. Importa de nuevo y cancela para comprobar que la versión publicada se conserva.

## Plantillas y límites

- Una fila por trabajador y fecha. Cabeceras en español o inglés, orden libre, asignación manual si hace falta. ID, fecha y turno son obligatorios. Entrada y salida son opcionales en pareja. Sin horario se aplica el del perfil. Observaciones es opcional.
- Otra plantilla usa una fila por trabajador y fechas en los encabezados. Selecciona **Fechas en columnas**, indica la columna del ID y usa códigos en las celdas. Los huecos conservan el valor previo. Para importaciones anuales usa fechas completas en filas o agrupa varios meses en columnas dentro del límite.
- Fechas AAAA-MM-DD, DD/MM/AAAA, DD/MM o día en el mes seleccionado. Horas HH:MM. Para Excel se recomienda texto explícito. XLSX también admite números de serie del calendario Excel 1900. Sin interpretación de fórmulas, estilos o celdas combinadas.
- CSV UTF-8 con coma, punto y coma o tabulador. XLS y XLSX de una hoja (primera hoja para XLS y sheet1.xml para XLSX). JPG, PNG y páginas de PDF se leen mediante OCR latino local de ML Kit. Usa tablas nítidas, alineadas, con ID y códigos de una palabra. Los diseños arbitrarios pueden necesitar transcripción o conversión a CSV.
- Máximo 12 MB, 64 columnas y 5001 filas de entrada, 5000 turnos al desplegar matrices, 36 páginas PDF. En esta demo los horarios personalizados duran hasta 16 horas. Solo N cruza medianoche. Se rechazan duplicados, trabajadores ajenos al destino, fechas fuera de periodo y solapamientos entre turnos importados o ya publicados.

Ejemplo anual de Órbita con fechas en filas

```csv
ID;Fecha;Turno;Entrada;Salida;Observaciones
A101;2026-01-31;N;23:00;07:00;Simulación
A102;2026-12-24;F;;;
```

## Límites de la demostración

El calendario y la validación son Dart multiplataforma. El selector y los lectores nativos se implementan en Android (API 23 o superior). Las pruebas instrumentadas leen cada archivo por separado en un emulador. Las pruebas Flutter cubren el flujo de revisión mediante un selector simulado.

Los perfiles son ficticios y seleccionables. No constituyen autenticación real. Los trabajadores solo consultan su propio calendario. La gestión requiere el permiso manageTeam. Los registros se guardan en preferencias locales del dispositivo, separados por empresa, centro, categoría, trabajador y fecha. El historial conserva autor, hora UTC, días modificados y valores publicados anteriores. Los destinatarios pendientes quedan registrados para una futura integración. No hay sincronización entre dispositivos, envío de notificaciones, Firebase ni gestión de solicitudes. Antes de usar datos reales hacen falta autenticación y autorización en servidor, almacenamiento transaccional y auditoría protegida.

## Mi cuadrante privado · mensual y anual

Desde Gestión abre el icono PDF de **Mi cuadrante** o **Importar cuadrantes → PDF mensual o anual privado**. En Android selecciona un PDF de texto, horizontal, con cabecera en español. Se leen las posiciones de los días y los códigos conocidos. La plantilla mensual usa parejas PROG / REAL. El anual usa dos meses consecutivos por página, con filas de códigos alineados en una línea y al menos la mitad de los días reconocibles. Los formatos anuales de los cuatro grupos se identifican por cabeceras de terminal (T123 o T4/T4S) y categoría (coordinación o conducción). Verifica los datos en cada PDF. Distribuciones distintas pueden requerir ajustes.

Elige mes y fila por su posición en el PDF. Al cambiar de mes se sugiere la misma posición si existe. Verifica siempre la fila, pues la posición no acredita identidad. El calendario de lunes a domingo muestra código y terminal alternativa. Pulsa una fecha para ver el horario, si está disponible, y las horas. El resumen cuenta las horas conocidas, las jornadas por tipo y los días pendientes. Un guion indica hueco y ? un valor desconocido.

La tabla de horarios de esta plantilla en `lib/core/private_schedule.dart` distingue m, t, N, MG, MG1, m10, tp, TG, TG1, tr y NG. Los códigos de vacaciones conservan el sufijo. Una franja amarilla en la columna de personal indica posible restricción. Se buscan excepciones escritas como código y rango HH:MM-HH:MM en la fila. Si faltan datos en una fila marcada o para m8, el total es parcial. Pulsa el día y revisa el horario pendiente para ese código, fila y mes antes de comparar. La revisión es temporal.

**Comparar** abre el documento complementario. Solo se ofrecen filas del mismo año, mes, categoría y terminal habitual. Selecciona manualmente la de la misma persona. El mensual prevalece sobre turnos orientativos, los huecos conservan el anual y las vacaciones, LV, festivos y LC anuales se mantienen ante discrepancias. El punto indica cambio y la exclamación indica conflicto o revisión. Pulsa el día para consultar ambas versiones. No se tramitan excepciones ni autorizaciones.

Para probarlo descarga [anual 2028](../android/app/src/androidTest/assets/annual.pdf) y [febrero 2028](../android/app/src/androidTest/assets/february.pdf). Abre el anual, selecciona febrero y la primera fila, compara con el mensual y selecciona su primera fila. El día 1 debe mostrar t con T4 debajo. El día 3 debe conservar LC frente a t. El 29 debe aparecer. Los PDF de años distintos se consultan por separado.

La consulta privada funciona en memoria y no publica ni escribe en el historial. Pulsa **Descartar vista previa** o vuelve atrás. El archivo original permanece en el teléfono. Aunque la vista omite nombres, las secuencias de turnos pueden ser identificables. No compartas capturas con datos de terceros. Reserva **Elegir archivo** para las pruebas ficticias del lector general.

Para los archivos ficticios del importador general, Anual guarda la base orientativa separada del mensual. El calendario marca las jornadas anuales orientativas con un reloj. Los conflictos con concesiones anuales impiden publicar el lote. Una importación anterior a esta actualización, sin información sobre el origen, se conserva como mensual. La protección es local a la demo.
