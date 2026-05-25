import '../core/constants/class_names.dart';
import '../models/detection_result.dart';
import '../models/epi_status.dart';

class EstabilizacionEpiService {
  EstabilizacionEpiService._();

  static final EstabilizacionEpiService instance = EstabilizacionEpiService._();

  static const int _maxMuestras = 24;
  static const Duration _retencionPositiva = Duration(seconds: 4);
  static const Duration _retencionNegativa = Duration(seconds: 2);
  static const Duration _edadMaximaMuestra = Duration(seconds: 4);
  static const Duration _retencionConfirmada = Duration(seconds: 8);

  final List<_MuestraTemporalEpi> _muestras = <_MuestraTemporalEpi>[];
  final Map<String, _EstadoTemporalConfirmado> _estadosConfirmados = <String, _EstadoTemporalConfirmado>{};

  void reiniciar() {
    _muestras.clear();
    _estadosConfirmados.clear();
  }

  DetectionResult estabilizar(DetectionResult detection) {
    _registrarMuestra(detection);
    final DateTime ahora = DateTime.now();

    if (detection.personCount == 0) {
      return detection;
    }

    final Set<String> detectados = <String>{};
    final Set<String> faltantes = <String>{};
    final Set<String> ambiguos = <String>{};
    final Set<String> sinEvidencia = <String>{};

    for (final String etiqueta in _etiquetasEpi) {
      final int positivos = _muestras.where((item) => item.positivos.contains(etiqueta)).length;
      final int negativos = _muestras.where((item) => item.negativos.contains(etiqueta)).length;
      final bool personaReciente = _muestras.any((item) => item.personaPresente);
      final DateTime? ultimoPositivo = _ultimoTimestamp(etiqueta, esPositivo: true);
      final DateTime? ultimoNegativo = _ultimoTimestamp(etiqueta, esPositivo: false);
      final bool positivoVigente =
          ultimoPositivo != null && ahora.difference(ultimoPositivo) <= _retencionPositiva;
      final bool negativoVigente =
          ultimoNegativo != null && ahora.difference(ultimoNegativo) <= _retencionNegativa;
      final _EstadoTemporalConfirmado? confirmado = _estadosConfirmados[etiqueta];
      final bool confirmadoVigente = confirmado != null && ahora.difference(confirmado.timestamp) <= _retencionConfirmada;

      if (negativoVigente && negativos >= 2 && negativos > positivos && !_positivoMasReciente(ultimoPositivo, ultimoNegativo)) {
        _estadosConfirmados[etiqueta] = _EstadoTemporalConfirmado(
          estado: EstadoRevisionEpi.incumple,
          timestamp: ultimoNegativo,
        );
        faltantes.add(etiqueta);
        continue;
      }

      if (positivoVigente && (positivos >= 1 || (negativos == 0 && personaReciente))) {
        _estadosConfirmados[etiqueta] = _EstadoTemporalConfirmado(
          estado: EstadoRevisionEpi.cumple,
          timestamp: ultimoPositivo,
        );
        detectados.add(etiqueta);
        continue;
      }

      if (confirmadoVigente && confirmado.estado == EstadoRevisionEpi.cumple && !negativoVigente) {
        detectados.add(etiqueta);
        continue;
      }

      if (confirmadoVigente && confirmado.estado == EstadoRevisionEpi.incumple && !positivoVigente) {
        faltantes.add(etiqueta);
        continue;
      }

      if ((positivos > 0 && negativos > 0) || (positivoVigente && negativoVigente)) {
        ambiguos.add(etiqueta);
        continue;
      }

      sinEvidencia.add(etiqueta);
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

    final String mensaje = _crearMensajeGlobal(
      personCount: detection.personCount,
      faltantes: faltantesOrdenados,
      ambiguos: ambiguosOrdenados,
      sinEvidencia: sinEvidenciaOrdenados,
    );

    final List<EstadoPersonaEpi> personStates = detection.personStates.isEmpty
        ? detection.personStates
        : detection.personStates
            .map(
              (EstadoPersonaEpi item) => item.copyWith(
                detectedItems: detectadosOrdenados,
                missingItems: faltantesOrdenados,
                ambiguousItems: ambiguosOrdenados,
                insufficientEvidenceItems: sinEvidenciaOrdenados,
                alertMessage: _crearMensajePersona(
                  item.indicePersona,
                  faltantes: faltantesOrdenados,
                  ambiguos: ambiguosOrdenados,
                  sinEvidencia: sinEvidenciaOrdenados,
                ),
                status: status,
              ),
            )
            .toList();

    return detection.copyWith(
      detectedItems: detectadosOrdenados,
      missingItems: faltantesOrdenados,
      ambiguousItems: ambiguosOrdenados,
      insufficientEvidenceItems: sinEvidenciaOrdenados,
      alertMessage: mensaje,
      status: status,
      personStates: personStates,
    );
  }

  void _registrarMuestra(DetectionResult detection) {
    final Set<String> positivos = <String>{};
    final Set<String> negativos = <String>{};

    for (final DetectionSnapshot snapshot in detection.detections) {
      final String className = normalizeClassName(snapshot.className);

      if (helmetAliases.contains(className)) {
        positivos.add('Casco');
      }
      if (vestAliases.contains(className)) {
        positivos.add('Chaleco reflectante');
      }
      if (bootsAliases.contains(className)) {
        positivos.add('Botas de seguridad');
      }
      if (missingHelmetAliases.contains(className)) {
        negativos.add('Casco');
      }
      if (missingVestAliases.contains(className)) {
        negativos.add('Chaleco reflectante');
      }
      if (missingBootsAliases.contains(className)) {
        negativos.add('Botas de seguridad');
      }
    }

    _muestras.add(
      _MuestraTemporalEpi(
        timestamp: DateTime.now(),
        personaPresente: detection.personCount > 0,
        positivos: positivos,
        negativos: negativos,
      ),
    );

    _muestras.removeWhere((item) => DateTime.now().difference(item.timestamp) > _edadMaximaMuestra);
    while (_muestras.length > _maxMuestras) {
      _muestras.removeAt(0);
    }
  }

  DateTime? _ultimoTimestamp(String etiqueta, {required bool esPositivo}) {
    for (int index = _muestras.length - 1; index >= 0; index--) {
      final _MuestraTemporalEpi muestra = _muestras[index];
      final bool contiene = esPositivo
          ? muestra.positivos.contains(etiqueta)
          : muestra.negativos.contains(etiqueta);
      if (contiene) {
        return muestra.timestamp;
      }
    }
    return null;
  }

  bool _positivoMasReciente(DateTime? ultimoPositivo, DateTime? ultimoNegativo) {
    if (ultimoPositivo == null) {
      return false;
    }
    if (ultimoNegativo == null) {
      return true;
    }
    return !ultimoPositivo.isBefore(ultimoNegativo);
  }

  String _crearMensajeGlobal({
    required int personCount,
    required List<String> faltantes,
    required List<String> ambiguos,
    required List<String> sinEvidencia,
  }) {
    if (faltantes.isEmpty && ambiguos.isEmpty && sinEvidencia.isEmpty) {
      return 'Equipo completo';
    }

    if (faltantes.isNotEmpty) {
      if (personCount > 1) {
        return '$personCount trabajadores con EPI incompleto';
      }
      if (faltantes.length == 1) {
        return _mensajeFaltante(faltantes.first);
      }
      return 'EPI incompleto';
    }

    if (sinEvidencia.isNotEmpty) {
      return 'Validando evidencia de EPI';
    }

    return 'Validacion ambigua';
  }

  String _crearMensajePersona(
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
      return 'Persona $indicePersona: ${_mensajeFaltante(faltantes.first).toLowerCase()}';
    }

    if (sinEvidencia.isNotEmpty) {
      return 'Persona $indicePersona: validando evidencia temporal';
    }

    return 'Persona $indicePersona: validacion ambigua';
  }

  String _mensajeFaltante(String item) {
    if (item == 'Casco') {
      return 'Falta casco';
    }
    if (item == 'Chaleco reflectante') {
      return 'Falta chaleco';
    }
    return 'Faltan botas';
  }
}

const List<String> _etiquetasEpi = <String>[
  'Casco',
  'Chaleco reflectante',
  'Botas de seguridad',
];

class _MuestraTemporalEpi {
  const _MuestraTemporalEpi({
    required this.timestamp,
    required this.personaPresente,
    required this.positivos,
    required this.negativos,
  });

  final DateTime timestamp;
  final bool personaPresente;
  final Set<String> positivos;
  final Set<String> negativos;
}

class _EstadoTemporalConfirmado {
  const _EstadoTemporalConfirmado({
    required this.estado,
    required this.timestamp,
  });

  final EstadoRevisionEpi estado;
  final DateTime timestamp;
}
