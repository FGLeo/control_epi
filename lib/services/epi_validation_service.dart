import 'dart:async';
import 'dart:convert';
import 'dart:ui';

import 'package:http/http.dart' as http;
import 'package:ultralytics_yolo/ultralytics_yolo.dart';

import '../core/constants/class_names.dart';
import '../models/detection_result.dart';
import '../models/epi_status.dart';
import 'history_service.dart';

enum _TipoElementoEpi {
  casco,
  chaleco,
  botas,
}

class _DeteccionClasificada {
  const _DeteccionClasificada({
    required this.className,
    required this.confidence,
    required this.normalizedBox,
    required this.tipo,
    required this.zonaCorporal,
    required this.esEvidenciaNegativa,
  });

  final String className;
  final double confidence;
  final Rect normalizedBox;
  final _TipoElementoEpi tipo;
  final ZonaCorporal zonaCorporal;
  final bool esEvidenciaNegativa;
}

class EpiValidationService {
  EpiValidationService._();

  static final EpiValidationService instance = EpiValidationService._();
  static const String _debugServerUrl = String.fromEnvironment(
    'DEBUG_SERVER_URL',
    defaultValue: 'http://192.168.12.211:7777/event',
  );
  static const String _debugRunId = 'post-fix';
  static const String _debugSessionId = String.fromEnvironment(
    'DEBUG_SESSION_ID',
    defaultValue: 'helmet-person-association',
  );
  static const double _proporcionZonaSuperior = 0.28;
  static const double _proporcionZonaMedia = 0.36;
  static const double _margenResolucion = 0.08;
  static const double _bonificacionMaximaPorConteo = 0.08;
  static const double _bonificacionPorDeteccionExtra = 0.04;
  static const double _solapeMinimoPersona = 0.22;
  static const double _solapeMinimoZona = 0.12;

  DetectionResult validate(
    List<YOLOResult> results,
    double confidenceThreshold, {
    Map<String, double> classThresholds = const <String, double>{},
  }) {
    final List<YOLOResult> filtered = results
        .where((YOLOResult result) {
          final String key = canonicalThresholdKey(result.className);
          final double threshold = HistoryService.instance.normalizeConfidenceThreshold(
            classThresholds[key] ?? confidenceThreshold,
          );
          return result.confidence >= threshold;
        })
        .toList();
    final List<YOLOResult> personas = filtered.where(_esPersona).toList()
      ..sort((YOLOResult a, YOLOResult b) {
        return a.normalizedBox.left.compareTo(b.normalizedBox.left);
      });
    final List<_DeteccionClasificada> deteccionesEpi = filtered
        .map(_clasificarDeteccion)
        .whereType<_DeteccionClasificada>()
        .toList();
    // #region debug-point A:validate-entry
    unawaited(
      _enviarEventoDebug(<String, Object?>{
        'sessionId': _debugSessionId,
        'runId': _debugRunId,
        'hypothesisId': 'A',
        'location': 'epi_validation_service.dart:validate',
        'msg': '[DEBUG] Frame filtrado para validacion EPI',
        'data': <String, Object?>{
          'resultsTotal': results.length,
          'filteredTotal': filtered.length,
          'personCount': personas.length,
          'helmetRaw': filtered.where((YOLOResult item) {
            return helmetAliases.contains(normalizeClassName(item.className));
          }).length,
          'helmetNegativeRaw': filtered.where((YOLOResult item) {
            return missingHelmetAliases.contains(normalizeClassName(item.className));
          }).length,
          'confidenceThreshold': confidenceThreshold,
          'classThresholds': classThresholds,
        },
        'ts': DateTime.now().millisecondsSinceEpoch,
      }),
    );
    // #endregion

    final List<EstadoPersonaEpi> personStates = <EstadoPersonaEpi>[];
    final Set<String> detectedItems = <String>{};
    final Set<String> missingItems = <String>{};
    final Set<String> ambiguousItems = <String>{};
    final Set<String> insufficientEvidenceItems = <String>{};

    for (int index = 0; index < personas.length; index++) {
      final YOLOResult persona = personas[index];
      final Rect personBox = _normalizarRect(persona.normalizedBox);
      final ZonasCorporalesPersona zonasCorporales = _dividirZonasCorporales(personBox);
      final EstadoPersonaEpi estado = _evaluarPersona(
        indicePersona: index + 1,
        zonasCorporales: zonasCorporales,
        deteccionesEpi: deteccionesEpi,
      );
      personStates.add(estado);
      detectedItems.addAll(estado.detectedItems);
      missingItems.addAll(estado.missingItems);
      ambiguousItems.addAll(estado.ambiguousItems);
      insufficientEvidenceItems.addAll(estado.insufficientEvidenceItems);
    }

    final int personCount = personStates.length;
    final int personasConAlerta = personStates.where((EstadoPersonaEpi item) => item.tieneAlerta).length;
    final int personasConAmbiguedad = personStates.where((EstadoPersonaEpi item) => item.esAmbiguo).length;
    final EpiStatus status;
    final String message;

    if (personCount == 0) {
      status = EpiStatus.sinPersonas;
      message = 'Sin personas detectadas';
    } else if (personasConAlerta == 0) {
      if (personasConAmbiguedad > 0) {
        status = EpiStatus.ambiguo;
        if (personasConAmbiguedad == 1) {
          message = personStates.firstWhere((EstadoPersonaEpi item) => item.esAmbiguo).alertMessage;
        } else {
          message = '$personasConAmbiguedad trabajadores con validacion ambigua';
        }
      } else {
        status = EpiStatus.correcto;
        message = 'Equipo completo';
      }
    } else if (personasConAlerta == 1) {
      status = EpiStatus.alerta;
      message = personStates.firstWhere((EstadoPersonaEpi item) => item.tieneAlerta).alertMessage;
    } else {
      status = EpiStatus.alerta;
      message = '$personasConAlerta trabajadores con EPI incompleto';
    }

    return DetectionResult(
      personCount: personCount,
      detectedItems: detectedItems.toList()..sort(),
      missingItems: missingItems.toList()..sort(),
      ambiguousItems: ambiguousItems.toList()..sort(),
      insufficientEvidenceItems: insufficientEvidenceItems.toList()..sort(),
      alertMessage: message,
      status: status,
      timestamp: DateTime.now(),
      detections: filtered
          .map(
            (YOLOResult result) => DetectionSnapshot(
              className: result.className,
              confidence: result.confidence,
              normalizedBox: result.normalizedBox,
            ),
          )
          .toList(),
      confidenceThreshold: confidenceThreshold,
      personStates: personStates,
    );
  }

  EstadoPersonaEpi _evaluarPersona({
    required int indicePersona,
    required ZonasCorporalesPersona zonasCorporales,
    required List<_DeteccionClasificada> deteccionesEpi,
  }) {
    final Map<_TipoElementoEpi, List<_DeteccionClasificada>> agrupadas =
        <_TipoElementoEpi, List<_DeteccionClasificada>>{
          _TipoElementoEpi.casco: <_DeteccionClasificada>[],
          _TipoElementoEpi.chaleco: <_DeteccionClasificada>[],
          _TipoElementoEpi.botas: <_DeteccionClasificada>[],
        };

    for (final _DeteccionClasificada deteccion in deteccionesEpi) {
      if (_perteneceAPersona(zonasCorporales, deteccion)) {
        agrupadas[deteccion.tipo]!.add(deteccion);
      }
    }
    // #region debug-point B:person-evaluation
    unawaited(
      _enviarEventoDebug(<String, Object?>{
        'sessionId': _debugSessionId,
        'runId': _debugRunId,
        'hypothesisId': 'B',
        'location': 'epi_validation_service.dart:_evaluarPersona',
        'msg': '[DEBUG] Persona evaluada con zonas y asociaciones',
        'data': <String, Object?>{
          'indicePersona': indicePersona,
          'personBox': _rectToMap(zonasCorporales.completa),
          'zonaSuperior': _rectToMap(zonasCorporales.superior),
          'zonaMedia': _rectToMap(zonasCorporales.media),
          'zonaInferior': _rectToMap(zonasCorporales.inferior),
          'cascoAsociado': agrupadas[_TipoElementoEpi.casco]!.length,
          'chalecoAsociado': agrupadas[_TipoElementoEpi.chaleco]!.length,
          'botasAsociadas': agrupadas[_TipoElementoEpi.botas]!.length,
        },
        'ts': DateTime.now().millisecondsSinceEpoch,
      }),
    );
    // #endregion

    final Set<String> detectados = <String>{};
    final Set<String> faltantes = <String>{};
    final Set<String> ambiguos = <String>{};
    final Set<String> sinEvidencia = <String>{};
    final List<EvaluacionElementoEpi> evaluaciones = <EvaluacionElementoEpi>[];
    final List<DeteccionAsociada> deteccionesAsociadas = <DeteccionAsociada>[];

    for (final _TipoElementoEpi tipo in _TipoElementoEpi.values) {
      final List<_DeteccionClasificada> detecciones = agrupadas[tipo]!
        ..sort((a, b) => b.confidence.compareTo(a.confidence));
      final List<_DeteccionClasificada> positivas = detecciones
          .where((item) => !item.esEvidenciaNegativa)
          .toList();
      final List<_DeteccionClasificada> negativas = detecciones
          .where((item) => item.esEvidenciaNegativa)
          .toList();

      deteccionesAsociadas.addAll(
        detecciones.map(
          (_DeteccionClasificada item) => DeteccionAsociada(
            className: item.className,
            confidence: item.confidence,
            normalizedBox: item.normalizedBox,
            zonaCorporal: item.zonaCorporal,
            esEvidenciaNegativa: item.esEvidenciaNegativa,
          ),
        ),
      );

      final String etiqueta = _etiquetaElemento(tipo);
      final EvaluacionElementoEpi evaluacion = _resolverEvaluacionElemento(
        etiqueta: etiqueta,
        zonaCorporal: detecciones.isNotEmpty ? detecciones.first.zonaCorporal : _zonaDeTipo(tipo),
        positivas: positivas,
        negativas: negativas,
      );
      evaluaciones.add(evaluacion);

      switch (evaluacion.estado) {
        case EstadoRevisionEpi.cumple:
          detectados.add(etiqueta);
        case EstadoRevisionEpi.incumple:
          faltantes.add(etiqueta);
        case EstadoRevisionEpi.ambiguo:
          ambiguos.add(etiqueta);
        case EstadoRevisionEpi.sinEvidencia:
          sinEvidencia.add(etiqueta);
      }
    }

    final List<String> detectadosOrdenados = detectados.toList()..sort();
    final List<String> faltantesOrdenados = faltantes.toList()..sort();
    final List<String> ambiguosOrdenados = ambiguos.toList()..sort();
    final List<String> sinEvidenciaOrdenados = sinEvidencia.toList()..sort();
    final EpiStatus status = faltantesOrdenados.isNotEmpty || sinEvidenciaOrdenados.isNotEmpty
        ? EpiStatus.alerta
        : ambiguosOrdenados.isNotEmpty
        ? EpiStatus.ambiguo
        : EpiStatus.correcto;

    return EstadoPersonaEpi(
      indicePersona: indicePersona,
      personBox: zonasCorporales.completa,
      zonasCorporales: zonasCorporales,
      detectedItems: detectadosOrdenados,
      missingItems: faltantesOrdenados,
      ambiguousItems: ambiguosOrdenados,
      insufficientEvidenceItems: sinEvidenciaOrdenados,
      alertMessage: _mensajePersona(
        indicePersona,
        faltantes: faltantesOrdenados,
        ambiguos: ambiguosOrdenados,
        sinEvidencia: sinEvidenciaOrdenados,
      ),
      status: status,
      evaluaciones: evaluaciones,
      deteccionesAsociadas: deteccionesAsociadas,
    );
  }

  EvaluacionElementoEpi _resolverEvaluacionElemento({
    required String etiqueta,
    required ZonaCorporal zonaCorporal,
    required List<_DeteccionClasificada> positivas,
    required List<_DeteccionClasificada> negativas,
  }) {
    final double? confianzaPositivaMaxima = positivas.isEmpty ? null : positivas.first.confidence;
    final double? confianzaNegativaMaxima = negativas.isEmpty ? null : negativas.first.confidence;

    if (positivas.isEmpty && negativas.isEmpty) {
      return EvaluacionElementoEpi(
        etiqueta: etiqueta,
        zonaCorporal: zonaCorporal,
        estado: EstadoRevisionEpi.sinEvidencia,
        confianzaPositivaMaxima: null,
        confianzaNegativaMaxima: null,
        totalDeteccionesPositivas: 0,
        totalDeteccionesNegativas: 0,
      );
    }

    if (positivas.isEmpty) {
      return EvaluacionElementoEpi(
        etiqueta: etiqueta,
        zonaCorporal: zonaCorporal,
        estado: EstadoRevisionEpi.incumple,
        confianzaPositivaMaxima: null,
        confianzaNegativaMaxima: confianzaNegativaMaxima,
        totalDeteccionesPositivas: 0,
        totalDeteccionesNegativas: negativas.length,
      );
    }

    if (negativas.isEmpty) {
      return EvaluacionElementoEpi(
        etiqueta: etiqueta,
        zonaCorporal: zonaCorporal,
        estado: EstadoRevisionEpi.cumple,
        confianzaPositivaMaxima: confianzaPositivaMaxima,
        confianzaNegativaMaxima: null,
        totalDeteccionesPositivas: positivas.length,
        totalDeteccionesNegativas: 0,
      );
    }

    final double puntajePositivo = _calcularPuntajeEvidencia(positivas);
    final double puntajeNegativo = _calcularPuntajeEvidencia(negativas);
    final double diferencia = puntajePositivo - puntajeNegativo;

    final EstadoRevisionEpi estado = diferencia.abs() < _margenResolucion
        ? EstadoRevisionEpi.ambiguo
        : diferencia > 0
        ? EstadoRevisionEpi.cumple
        : EstadoRevisionEpi.incumple;
    // #region debug-point D:evidence-resolution
    unawaited(
      _enviarEventoDebug(<String, Object?>{
        'sessionId': _debugSessionId,
        'runId': _debugRunId,
        'hypothesisId': 'D',
        'location': 'epi_validation_service.dart:_resolverEvaluacionElemento',
        'msg': '[DEBUG] Resolucion de evidencia positiva vs negativa',
        'data': <String, Object?>{
          'etiqueta': etiqueta,
          'zonaCorporal': zonaCorporal.name,
          'positivas': positivas.length,
          'negativas': negativas.length,
          'mejorPositiva': confianzaPositivaMaxima,
          'mejorNegativa': confianzaNegativaMaxima,
          'puntajePositivo': puntajePositivo,
          'puntajeNegativo': puntajeNegativo,
          'diferencia': diferencia,
          'estado': estado.name,
        },
        'ts': DateTime.now().millisecondsSinceEpoch,
      }),
    );
    // #endregion

    return EvaluacionElementoEpi(
      etiqueta: etiqueta,
      zonaCorporal: zonaCorporal,
      estado: estado,
      confianzaPositivaMaxima: confianzaPositivaMaxima,
      confianzaNegativaMaxima: confianzaNegativaMaxima,
      totalDeteccionesPositivas: positivas.length,
      totalDeteccionesNegativas: negativas.length,
    );
  }

  bool _esPersona(YOLOResult result) {
    return personAliases.contains(normalizeClassName(result.className));
  }

  _DeteccionClasificada? _clasificarDeteccion(YOLOResult result) {
    final String className = normalizeClassName(result.className);

    if (personAliases.contains(className)) {
      return null;
    }

    if (helmetAliases.contains(className)) {
      return _DeteccionClasificada(
        className: result.className,
        confidence: result.confidence,
        normalizedBox: _normalizarRect(result.normalizedBox),
        tipo: _TipoElementoEpi.casco,
        zonaCorporal: ZonaCorporal.superior,
        esEvidenciaNegativa: false,
      );
    }
    if (missingHelmetAliases.contains(className)) {
      return _DeteccionClasificada(
        className: result.className,
        confidence: result.confidence,
        normalizedBox: _normalizarRect(result.normalizedBox),
        tipo: _TipoElementoEpi.casco,
        zonaCorporal: ZonaCorporal.superior,
        esEvidenciaNegativa: true,
      );
    }
    if (vestAliases.contains(className)) {
      return _DeteccionClasificada(
        className: result.className,
        confidence: result.confidence,
        normalizedBox: _normalizarRect(result.normalizedBox),
        tipo: _TipoElementoEpi.chaleco,
        zonaCorporal: ZonaCorporal.media,
        esEvidenciaNegativa: false,
      );
    }
    if (missingVestAliases.contains(className)) {
      return _DeteccionClasificada(
        className: result.className,
        confidence: result.confidence,
        normalizedBox: _normalizarRect(result.normalizedBox),
        tipo: _TipoElementoEpi.chaleco,
        zonaCorporal: ZonaCorporal.media,
        esEvidenciaNegativa: true,
      );
    }
    if (bootsAliases.contains(className)) {
      return _DeteccionClasificada(
        className: result.className,
        confidence: result.confidence,
        normalizedBox: _normalizarRect(result.normalizedBox),
        tipo: _TipoElementoEpi.botas,
        zonaCorporal: ZonaCorporal.inferior,
        esEvidenciaNegativa: false,
      );
    }
    if (missingBootsAliases.contains(className)) {
      return _DeteccionClasificada(
        className: result.className,
        confidence: result.confidence,
        normalizedBox: _normalizarRect(result.normalizedBox),
        tipo: _TipoElementoEpi.botas,
        zonaCorporal: ZonaCorporal.inferior,
        esEvidenciaNegativa: true,
      );
    }

    return null;
  }

  bool _perteneceAPersona(ZonasCorporalesPersona zonasCorporales, _DeteccionClasificada deteccion) {
    final Rect personBox = _expandirRect(
      zonasCorporales.completa,
      horizontal: 0.04,
      top: deteccion.tipo == _TipoElementoEpi.casco ? 0.08 : 0.02,
      bottom: deteccion.tipo == _TipoElementoEpi.botas ? 0.06 : 0.03,
    );
    final Rect zonaEsperada = _expandirRect(
      zonasCorporales.deZona(deteccion.zonaCorporal),
      horizontal: deteccion.tipo == _TipoElementoEpi.casco ? 0.06 : 0.04,
      top: deteccion.tipo == _TipoElementoEpi.casco ? 0.10 : 0.01,
      bottom: deteccion.tipo == _TipoElementoEpi.botas ? 0.08 : 0.03,
    );
    final Offset centro = deteccion.normalizedBox.center;
    final bool centroDentroPersona = personBox.contains(centro);
    final bool centroDentroZona = zonaEsperada.contains(centro);
    final double solapePersona = _interseccionSobreAreaMenor(deteccion.normalizedBox, personBox);
    final double solapeZona = _interseccionSobreAreaMenor(deteccion.normalizedBox, zonaEsperada);

    final bool coincideConPersona = centroDentroPersona || solapePersona >= _solapeMinimoPersona;
    final bool coincideConZona = centroDentroZona || solapeZona >= _solapeMinimoZona;
    if (deteccion.tipo == _TipoElementoEpi.casco) {
      // #region debug-point C:helmet-association
      unawaited(
        _enviarEventoDebug(<String, Object?>{
          'sessionId': _debugSessionId,
          'runId': _debugRunId,
          'hypothesisId': 'C',
          'location': 'epi_validation_service.dart:_perteneceAPersona',
          'msg': '[DEBUG] Evaluacion de asociacion casco-persona',
          'data': <String, Object?>{
            'className': deteccion.className,
            'confidence': deteccion.confidence,
            'deteccionBox': _rectToMap(deteccion.normalizedBox),
            'personBox': _rectToMap(personBox),
            'zonaEsperada': _rectToMap(zonaEsperada),
            'centroDentroPersona': centroDentroPersona,
            'centroDentroZona': centroDentroZona,
            'solapePersona': solapePersona,
            'solapeZona': solapeZona,
            'coincideConPersona': coincideConPersona,
            'coincideConZona': coincideConZona,
          },
          'ts': DateTime.now().millisecondsSinceEpoch,
        }),
      );
      // #endregion
    }
    return coincideConPersona && coincideConZona;
  }

  ZonasCorporalesPersona _dividirZonasCorporales(Rect personBox) {
    final double altura = personBox.height;
    final double corteSuperior = personBox.top + (altura * _proporcionZonaSuperior);
    final double corteInferior = personBox.top + (altura * (_proporcionZonaSuperior + _proporcionZonaMedia));

    return ZonasCorporalesPersona(
      completa: personBox,
      superior: Rect.fromLTRB(personBox.left, personBox.top, personBox.right, corteSuperior),
      media: Rect.fromLTRB(personBox.left, corteSuperior, personBox.right, corteInferior),
      inferior: Rect.fromLTRB(personBox.left, corteInferior, personBox.right, personBox.bottom),
    );
  }

  Rect _normalizarRect(Rect source) {
    final double left = source.left.clamp(0.0, 1.0);
    final double top = source.top.clamp(0.0, 1.0);
    final double right = source.right.clamp(0.0, 1.0);
    final double bottom = source.bottom.clamp(0.0, 1.0);
    return Rect.fromLTRB(
      left < right ? left : right,
      top < bottom ? top : bottom,
      right > left ? right : left,
      bottom > top ? bottom : top,
    );
  }

  Rect _expandirRect(
    Rect source, {
    double horizontal = 0,
    double top = 0,
    double bottom = 0,
  }) {
    return Rect.fromLTRB(
      (source.left - horizontal).clamp(0.0, 1.0),
      (source.top - top).clamp(0.0, 1.0),
      (source.right + horizontal).clamp(0.0, 1.0),
      (source.bottom + bottom).clamp(0.0, 1.0),
    );
  }

  double _interseccionSobreAreaMenor(Rect a, Rect b) {
    final Rect interseccion = a.intersect(b);
    if (interseccion.width <= 0 || interseccion.height <= 0) {
      return 0;
    }

    final double areaA = a.width * a.height;
    final double areaB = b.width * b.height;
    final double areaMinima = areaA < areaB ? areaA : areaB;
    if (areaMinima <= 0) {
      return 0;
    }

    final double areaInterseccion = interseccion.width * interseccion.height;
    return areaInterseccion / areaMinima;
  }

  double _calcularPuntajeEvidencia(List<_DeteccionClasificada> detecciones) {
    if (detecciones.isEmpty) {
      return 0;
    }

    final double mejorConfianza = detecciones.first.confidence;
    final double bonificacion = ((detecciones.length - 1) * _bonificacionPorDeteccionExtra)
        .clamp(0.0, _bonificacionMaximaPorConteo);
    return mejorConfianza + bonificacion;
  }

  Map<String, double> _rectToMap(Rect rect) {
    return <String, double>{
      'left': rect.left,
      'top': rect.top,
      'right': rect.right,
      'bottom': rect.bottom,
      'width': rect.width,
      'height': rect.height,
    };
  }

  Future<void> _enviarEventoDebug(Map<String, Object?> payload) async {
    try {
      await http.post(
        Uri.parse(_debugServerUrl),
        headers: const <String, String>{'Content-Type': 'application/json'},
        body: jsonEncode(payload),
      );
    } catch (_) {
      // Mantiene la instrumentacion sin afectar el flujo de deteccion.
    }
  }

  String _etiquetaElemento(_TipoElementoEpi tipo) {
    switch (tipo) {
      case _TipoElementoEpi.casco:
        return 'Casco';
      case _TipoElementoEpi.chaleco:
        return 'Chaleco reflectante';
      case _TipoElementoEpi.botas:
        return 'Botas de seguridad';
    }
  }

  ZonaCorporal _zonaDeTipo(_TipoElementoEpi tipo) {
    switch (tipo) {
      case _TipoElementoEpi.casco:
        return ZonaCorporal.superior;
      case _TipoElementoEpi.chaleco:
        return ZonaCorporal.media;
      case _TipoElementoEpi.botas:
        return ZonaCorporal.inferior;
    }
  }

  String _mensajePersona(
    int indicePersona, {
    required List<String> faltantes,
    required List<String> ambiguos,
    required List<String> sinEvidencia,
  }) {
    if (faltantes.isEmpty && ambiguos.isEmpty && sinEvidencia.isEmpty) {
      return 'Persona $indicePersona: equipo completo';
    }

    if (faltantes.isNotEmpty) {
      if (faltantes.length > 1) {
        return 'Persona $indicePersona: EPI incompleto';
      }

      final String item = faltantes.first;
      if (item == 'Casco') {
        return 'Persona $indicePersona: falta casco';
      }
      if (item == 'Chaleco reflectante') {
        return 'Persona $indicePersona: falta chaleco';
      }
      return 'Persona $indicePersona: faltan botas';
    }

    if (sinEvidencia.isNotEmpty) {
      if (sinEvidencia.length > 1) {
        return 'Persona $indicePersona: evidencia insuficiente de EPI';
      }

      return 'Persona $indicePersona: evidencia insuficiente para ${sinEvidencia.first.toLowerCase()}';
    }

    if (ambiguos.length > 1) {
      return 'Persona $indicePersona: validacion ambigua';
    }

    if (ambiguos.isNotEmpty) {
      return 'Persona $indicePersona: conflicto de deteccion en ${ambiguos.first.toLowerCase()}';
    }

    if (faltantes.length > 1) {
      return 'Persona $indicePersona: EPI incompleto';
    }
    return 'Persona $indicePersona: en revision';
  }
}
