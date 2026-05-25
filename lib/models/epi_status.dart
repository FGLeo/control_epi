enum EpiStatus {
  correcto,
  alerta,
  ambiguo,
  sinPersonas,
  modeloPendiente,
  analizando,
}

extension EpiStatusX on EpiStatus {
  String get label {
    switch (this) {
      case EpiStatus.correcto:
        return 'Equipo completo';
      case EpiStatus.alerta:
        return 'EPI incompleto';
      case EpiStatus.ambiguo:
        return 'Validacion ambigua';
      case EpiStatus.sinPersonas:
        return 'Sin personas detectadas';
      case EpiStatus.modeloPendiente:
        return 'Modelo pendiente';
      case EpiStatus.analizando:
        return 'Analizando';
    }
  }

  bool get isAlert => this == EpiStatus.alerta;
  bool get isAmbiguous => this == EpiStatus.ambiguo;
}
