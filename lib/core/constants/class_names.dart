import 'package:flutter/services.dart';

const List<String> fallbackExpectedClassNames = <String>[
  'boots',
  'helmet',
  'helmet on',
  'no boots',
  'no helmet',
  'no vest',
  'person',
  'vest',
];

const Set<String> personAliases = <String>{'persona', 'person'};
const Set<String> helmetAliases = <String>{'casco', 'helmet', 'helmet_on', 'hardhat'};
const Set<String> vestAliases = <String>{
  'chaleco_reflectante',
  'chaleco',
  'reflective_vest',
  'vest',
};
const Set<String> bootsAliases = <String>{
  'botas_seguridad',
  'botas',
  'safety_boots',
  'boots',
};

const Set<String> missingHelmetAliases = <String>{'sin_casco', 'no_helmet'};
const Set<String> missingVestAliases = <String>{'sin_chaleco', 'no_vest'};
const Set<String> missingBootsAliases = <String>{'sin_botas', 'no_boots'};

const Map<String, String> classFriendlyNames = <String, String>{
  'persona': 'Persona',
  'person': 'Persona',
  'casco': 'Casco',
  'helmet': 'Casco',
  'helmet_on': 'Casco colocado',
  'hardhat': 'Casco',
  'chaleco_reflectante': 'Chaleco reflectante',
  'chaleco': 'Chaleco reflectante',
  'reflective_vest': 'Chaleco reflectante',
  'vest': 'Chaleco reflectante',
  'botas_seguridad': 'Botas de seguridad',
  'botas': 'Botas de seguridad',
  'safety_boots': 'Botas de seguridad',
  'boots': 'Botas de seguridad',
  'sin_casco': 'Sin casco',
  'no_helmet': 'Sin casco',
  'sin_chaleco': 'Sin chaleco',
  'no_vest': 'Sin chaleco',
  'sin_botas': 'Sin botas',
  'no_boots': 'Sin botas',
};

String normalizeClassName(String value) {
  return value.trim().toLowerCase().replaceAll(RegExp(r'[\s-]+'), '_');
}

String friendlyClassName(String value) {
  return classFriendlyNames[normalizeClassName(value)] ?? value.replaceAll('_', ' ');
}

Future<List<String>> loadExpectedClassNames() async {
  try {
    final String raw = await rootBundle.loadString('assets/labels.txt');
    final List<String> labels = raw
        .split(RegExp(r'\r?\n'))
        .map((String item) => item.trim())
        .where((String item) => item.isNotEmpty)
        .toList();

    if (labels.isNotEmpty) {
      return labels;
    }
  } catch (_) {
    // Usa fallback si el asset no existe o no pudo leerse.
  }

  return fallbackExpectedClassNames;
}
