# Bloque 2 · Mi cuadrante e importación

## Probar el calendario

Actualiza el APK firmado anterior sin desinstalar. En la bienvenida elige español o inglés. En el acceso ficticio selecciona el perfil y la empresa.

| Empresa | Centro | Categoría | Trabajadores | Mañana | Tarde | Noche | Desturne |
|---|---|---|---|---|---|---|---|
| Órbita | Atlas | OP-1 | A101, A102 | 07–15 | 15–23 | 23–07 | 10–14 |
| Zenit | Nova | SUP-2 | Z101, Z102 | 06–14 | 14–22 | 22–06 | 09–13 |

En **Mi cuadrante** alterna mes y semana. Las flechas simples cambian el periodo y las dobles cambian el año. **Hoy** centra el periodo en la fecha actual, resaltada en naranja. Pulsa un día para consultar sus datos. La semana empieza el lunes. Si atraviesa dos meses, el resumen corresponde al mes de la fecha de referencia.

Los códigos de la leyenda son M mañana, T tarde, N noche, L libre, V vacaciones, F festivo, P permiso, B baja y D desturne. Cada jornada con horario suma un día trabajado y sus minutos programados. D también tiene contador propio. Las noches se computan enteras en el día de inicio y muestran (+1). Son horas nominales de reloj, sin ajustes por horario de verano. Las demás jornadas sin horario no suman horas. Los perfiles de horarios y tipos se definen en `lib/core/roster.dart` por empresa, centro y categoría.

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

## Consulta privada de una tabla mensual PROG / REAL

En Gestión → Importar cuadrantes, usa **PDF mensual privado** para un PDF horizontal con texto, mes en español, año, días consecutivos y filas PROG y REAL. El lector conserva la posición de cada día y presenta cada fila por página y posición, sin buscar apellidos en el directorio de la demo. Una terminal alternativa aparece bajo el código. Los huecos se muestran con una raya y los códigos desconocidos con ?. Comprueba las celdas frente al original. Una fila sin marcador PROG no se interpreta como trabajador.

Esta vista procesa el documento en memoria, no publica ni escribe en el historial. Pulsa **Descartar vista previa** o vuelve atrás. El archivo original permanece en el teléfono. Las secuencias de turnos pueden ser identificables aunque se oculten los nombres. No compartas capturas con datos de terceros. La consulta privada no admite documentos escaneados ni el formato anual. Reserva **Elegir archivo** para las pruebas ficticias del lector general.
