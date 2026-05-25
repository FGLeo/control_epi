# [OPEN] Debug Session: helmet-person-association

## Sintoma
- Con casco visible, la app detecta `helmet`.
- Cuando aparece `person`, parece que el casco deja de contarse para la validacion.

## Hipotesis
- H1: La asociacion geometrica entre `helmet` y `person` falla por centro/solape.
- H2: La zona superior calculada para la persona no coincide con la posicion real del casco.
- H3: El casco entra en `results` pero se pierde durante la resolucion por persona.
- H4: La normalizacion de bounding boxes altera la geometria al evaluar `person`.
- H5: El threshold o la resolucion de evidencia deja `helmet` fuera aunque el modelo lo detecte.

## Plan
- Instrumentar el flujo de validacion sin cambiar la logica.
- Reproducir el caso con camara en tiempo real.
- Comparar detecciones crudas vs asociaciones por persona.
- Confirmar o descartar hipotesis con evidencia.
- Aplicar el fix minimo solo despues de reunir evidencia.

## Estado
- Sesion iniciada.
- Instrumentacion agregada en `lib/services/epi_validation_service.dart`.
- Reproduccion intentada con `runId=pre-fix`.
- Evidencia actual: `.dbg/trae-debug-log-helmet-person-association.ndjson` sin eventos.

## Analisis Parcial
- H1: Rechazada. En frames con `person`, `helmetRaw` llega como `0`, asi que el casco no se pierde dentro de `_perteneceAPersona()`.
- H2: Rechazada. Las zonas se calculan, pero no reciben casco asociado porque el casco no llega en esos frames.
- H3: Rechazada. El casco no entra a `results` cuando la persona domina el frame; no se pierde despues.
- H4: Rechazada. La normalizacion de bounding boxes no explica la ausencia, porque el problema aparece antes de asociar.
- H5: Confirmada parcialmente. La salida del detector alterna entre `helmet` solo y `person` solo; esto produce perdida de evidencia en tiempo real.
- Observacion del usuario: las otras clases si se detectan visualmente, pero al aparecer `person` dejan de contarse en la validacion.
- Implicacion: el foco se mueve desde el modelo hacia la asociacion espacial y la resolucion por persona.

## Evidencia
- Lineas con `personCount = 1` muestran `helmetRaw = 0` y `resultsTotal = 1`, es decir, solo llega la persona.
- Lineas con `helmetRaw = 1` muestran `personCount = 0`, es decir, el casco aparece en frames alternos sin persona.
- No hubo eventos `C` de asociacion casco/persona en la corrida pre-fix porque no existieron frames con casco y persona juntos.

## Fix Aplicado
- Se agrego estabilizacion temporal en `lib/services/estabilizacion_epi_service.dart`.
- La camara ahora usa una ventana corta de muestras recientes para conservar evidencia positiva/negativa entre frames vecinos.
- Objetivo: si el detector alterna entre `helmet` y `person`, el estado final no debe perder el casco de inmediato.

## Estado
- Instrumentacion mantenida para comparacion `post-fix`.
- Logs limpiados para nueva verificacion.
- Pendiente: prueba del usuario con `hot restart`.

## Siguiente Paso
- Confirmar que la app fue reiniciada con el codigo instrumentado.
- Confirmar que el dispositivo puede alcanzar `http://192.168.12.211:7777/event`.
- Repetir reproduccion con logs limpios.
