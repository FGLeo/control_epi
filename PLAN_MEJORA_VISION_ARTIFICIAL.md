# Plan De Mejora De Vision Artificial Para EPI Control

## Objetivo

Este documento define un plan tecnico y operativo de mejora inmediata para el sistema de deteccion de EPP/EPI en `EPI Control`, con foco en:

- mejorar la deteccion de casco, chaleco y botas;
- corregir la validacion de cumplimiento por persona;
- reducir falsos positivos y falsos negativos;
- mantener el sistema utilizable en tiempo real;
- dejar una ruta clara de implementacion para completar hoy.

## Estado Actual Del Sistema

Actualmente la aplicacion carga un modelo YOLO TFLite y detecta clases de:

- `person`
- `helmet`
- `helmet on`
- `no helmet`
- `vest`
- `no vest`
- `boots`
- `no boots`

La app ya:

- carga el modelo desde `assets/models/ppt.tflite`;
- lee las labels desde `assets/labels.txt`;
- muestra cajas y confianza;
- permite ajustar `confidence threshold`;
- genera alertas visuales;
- guarda historial;
- hace un analisis basico de video por muestreo.

## Problema Principal

El sistema no esta fallando solamente por el modelo. La principal debilidad esta en la capa de logica de vision artificial y validacion.

Hoy la app:

- evalua el EPP a nivel global del frame y no por trabajador individual;
- no relaciona geometricamente casco, chaleco o botas con la caja de cada persona;
- convierte ausencia de deteccion positiva en ausencia de EPP, lo cual no es una inferencia robusta;
- no usa estabilidad temporal entre frames;
- usa un threshold global unico para clases muy distintas;
- no tiene un mecanismo de analisis estructurado de errores.

## Principios Tecnicos Que Debe Cumplir El Sistema

Para que el sistema sea tecnicamente solido en un entorno real de construccion, debe cumplir al menos estos criterios:

1. Validar el EPP por persona, no por escena.
2. Asociar cada pieza de EPP a una persona concreta mediante geometria espacial.
3. Respetar zonas anatomicas esperadas:
   - casco en zona superior;
   - chaleco en torso;
   - botas en zona inferior.
4. Usar clases negativas entrenadas (`no helmet`, `no vest`, `no boots`) como evidencia fuerte de incumplimiento.
5. No convertir automaticamente un falso negativo del detector en una alerta definitiva.
6. Suavizar la decision entre varios frames.
7. Medir la calidad del sistema con evidencia y no solo con percepcion visual.

## Objetivo De La Mejora Inmediata

La mejora inmediata no debe centrarse en reentrenar primero, sino en corregir la arquitectura de decision sobre el modelo existente.

Orden correcto para hoy:

1. corregir validacion por persona;
2. agregar reglas espaciales por zonas corporales;
3. agregar estabilidad temporal;
4. separar thresholds por clase;
5. registrar evidencia de errores;
6. dejar listo el sistema para una fase posterior de reentrenamiento si hace falta.

## Plan Ejecutable Para Hoy

## Fase 1. Corregir La Logica De Validacion

### Meta

Pasar de validacion global por frame a validacion individual por persona.

### Problema actual

Hoy si en el frame aparece una persona y en cualquier parte aparece un casco, el sistema puede interpretar que el cumplimiento es correcto aunque el casco pertenezca a otra persona.

### Cambio requerido

Por cada deteccion `person`, crear una evaluacion independiente:

- persona 1
- persona 2
- persona 3

Y para cada una calcular:

- casco presente
- chaleco presente
- botas presentes
- falta casco
- falta chaleco
- faltan botas
- estado final

### Regla base

La salida final del frame debe ser una agregacion de estados por persona, no una suma global de clases.

## Fase 2. Asociacion Espacial Persona-EPP

### Meta

Relacionar cada item detectado con la persona correcta.

### Metodo recomendado

Usar la caja de `person` como contenedor principal y evaluar que otras detecciones caen:

- dentro;
- parcialmente dentro;
- o con solape significativo.

### Heuristica minima recomendada

Para un objeto EPP, considerar que pertenece a una persona si:

- el centro del bounding box del objeto cae dentro de la caja de la persona; o
- el IoU entre objeto y zona corporal esperada supera un umbral minimo.

### Resultado esperado

Esto evita que:

- un casco de una persona valide a otra;
- unas botas aisladas en otra parte del frame generen cumplimiento falso;
- una alerta negativa se mezcle con personas equivocadas.

## Fase 3. Zonas Corporales Esperadas

### Meta

Aprovechar que el EPP normalmente se usa en regiones anatómicas predecibles.

### Division recomendada de una caja de persona

Para cada `person`, dividir la caja en tres regiones:

- zona superior: cabeza y casco;
- zona media: torso y chaleco;
- zona inferior: piernas y botas.

### Reglas recomendadas

- `helmet` y `no helmet` solo deben contarse si caen en la zona superior.
- `vest` y `no vest` solo deben contarse si caen en la zona media.
- `boots` y `no boots` solo deben contarse si caen en la zona inferior.

### Beneficio

Esto mejora mucho la consistencia de la decision incluso cuando el modelo no es perfecto.

## Fase 4. Prioridad Entre Clases Positivas Y Negativas

### Meta

Resolver conflictos entre clases del tipo:

- `helmet` y `no helmet`
- `vest` y `no vest`
- `boots` y `no boots`

### Regla recomendada

Para cada persona y cada region anatomica:

1. si hay evidencia negativa fuerte y consistente, marcar incumplimiento;
2. si hay evidencia positiva fuerte y consistente, marcar cumplimiento;
3. si hay conflicto en el mismo frame, marcar estado ambiguo temporal;
4. resolver el ambiguo usando historial de varios frames.

### Regla de seguridad

No declarar `Equipo completo` si falta evidencia suficiente en una o mas regiones.

## Fase 5. Estabilidad Temporal

### Meta

Evitar que la app cambie de estado bruscamente por ruido de un solo frame.

### Problema actual

Cada frame se trata como verdad final.

### Solucion recomendada

Mantener una ventana temporal por persona:

- ultimos 5 frames;
- ultimos 7 frames;
- o ventana de 1 a 2 segundos.

### Regla de confirmacion

Ejemplo:

- marcar `Falta casco` solo si aparece en 3 de los ultimos 5 frames;
- marcar `Equipo completo` solo si las 3 piezas aparecen de forma consistente en 3 de los ultimos 5 frames.

### Beneficio

Reduce:

- flickering de alertas;
- falsos positivos;
- falsos negativos por oclusion momentanea.

## Fase 6. Thresholds Correctos

### Meta

Dejar de depender de un unico `confidence threshold` global.

### Problema actual

`person`, `helmet`, `vest`, `boots`, `no helmet`, `no vest` y `no boots` no tienen el mismo comportamiento estadistico.

### Recomendacion

Definir thresholds por clase:

- `person`
- `helmet`
- `no helmet`
- `vest`
- `no vest`
- `boots`
- `no boots`

### Motivo

Objetos pequenos como `boots` suelen requerir una estrategia diferente a `person`.

### Resultado esperado

Mejor balance entre precision y recall.

## Fase 7. Registro De Evidencia

### Meta

Poder explicar por que falla el sistema y mejorar con datos reales.

### Lo que debe guardar la app

Por frame o por evento:

- timestamp;
- clase;
- confidence;
- bounding box;
- persona asociada;
- zona corporal usada;
- estado final por persona;
- threshold aplicado.

### Casos que deben guardarse

- falso positivo de incumplimiento;
- falso negativo de EPP presente;
- conflicto positivo/negativo en la misma persona;
- escenas con multiples personas;
- escenas con baja iluminacion;
- escenas con distancia grande.

## Fase 8. Analisis De Video Real

### Problema actual

El analisis de video por muestreo de pocas imagenes no representa un verdadero analisis temporal.

### Recomendacion

Para una version mejorada:

- analizar muchos mas frames por clip;
- o procesar uno cada cierto intervalo fijo;
- o enviar el video a un backend especializado si se requiere analisis completo.

### Importancia

Si el incumplimiento aparece solo durante un momento corto, el sistema actual puede no verlo.

## Fase 9. Reentrenamiento Guiado Por Error

### Meta

Solo reentrenar despues de corregir la logica de aplicacion.

### Cuándo reentrenar

Si despues de:

- validacion por persona;
- reglas espaciales;
- thresholds por clase;
- suavizado temporal;

el sistema sigue fallando con frecuencia, entonces el problema si esta mas vinculado al modelo.

### Datos que se deben recolectar para retraining

- personas pequenas o lejanas;
- personas parcialmente ocluidas;
- cascos de colores diversos;
- chalecos doblados o sucios;
- botas con poco contraste;
- escenas nocturnas o con contraluz;
- escenas con muchos trabajadores juntos.

## Criterios De Exito

El sistema mejorado debe aspirar a:

- precision alta por persona;
- recall suficiente en clases negativas y positivas;
- alertas estables;
- pocos falsos positivos;
- uso fluido en tiempo real;
- trazabilidad clara de por que el sistema tomo una decision.

## Implementacion Recomendada En El Proyecto Actual

### Servicios o capas que deben mejorarse

- `lib/services/epi_validation_service.dart`
  - debe pasar a validacion por persona y no por sets globales;
- `lib/services/yolo_service.dart`
  - debe exponer mejor metadata y thresholds por clase;
- `lib/screens/realtime_camera_screen.dart`
  - debe manejar estabilizacion temporal y estado por persona;
- `lib/services/video_analysis_service.dart`
  - debe analizar mas frames o integrarse con backend;
- modelos nuevos sugeridos:
  - `person_detection_state.dart`
  - `person_epi_association.dart`
  - `frame_evaluation_result.dart`

### Nuevas funciones recomendadas

- asociar detecciones EPP a una persona;
- dividir bounding box de persona por zonas;
- resolver conflictos positivo/negativo;
- aplicar voto temporal;
- producir estado final por trabajador.

## Orden De Implementacion Correcto

Para que quede bien hoy, el orden recomendado es:

1. reestructurar validacion por persona;
2. agregar zonas corporales;
3. agregar reglas de asociacion espacial;
4. agregar conflicto entre clases positivas y negativas;
5. agregar suavizado temporal;
6. calibrar thresholds;
7. agregar logs de evidencia;
8. revisar si el modelo necesita retraining.

## Prioridad Maxima Para Hoy

Si el tiempo es limitado, la prioridad real debe ser:

1. validacion por persona;
2. zonas corporales;
3. uso correcto de clases negativas entrenadas;
4. estabilidad temporal;
5. thresholds por clase.

## Conclusión

El sistema ya tiene una base funcional, pero aun no cumple una arquitectura correcta de vision artificial aplicada a cumplimiento EPP por trabajador.

El problema dominante en este momento es de logica de asociacion y validacion, no exclusivamente del modelo.

La mejora eficiente y correcta del sistema debe enfocarse primero en:

- entender a cada persona como una entidad independiente;
- validar el EPP en funcion de su ubicacion anatomica;
- usar evidencia temporal;
- calibrar bien las clases;
- registrar errores para decisiones futuras.

Con estos cambios, la aplicacion puede pasar de una deteccion visual basica a un sistema mucho mas robusto para seguridad industrial.
