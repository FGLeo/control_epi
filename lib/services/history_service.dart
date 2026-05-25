import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants/class_names.dart';
import '../models/history_item.dart';

class AppSettings {
  const AppSettings({
    required this.confidenceThreshold,
    required this.classThresholds,
    required this.saveHistory,
    required this.modelPath,
    required this.expectedClasses,
  });

  final double confidenceThreshold;
  final Map<String, double> classThresholds;
  final bool saveHistory;
  final String modelPath;
  final List<String> expectedClasses;

  AppSettings copyWith({
    double? confidenceThreshold,
    Map<String, double>? classThresholds,
    bool? saveHistory,
    String? modelPath,
    List<String>? expectedClasses,
  }) {
    return AppSettings(
      confidenceThreshold: confidenceThreshold ?? this.confidenceThreshold,
      classThresholds: classThresholds ?? this.classThresholds,
      saveHistory: saveHistory ?? this.saveHistory,
      modelPath: modelPath ?? this.modelPath,
      expectedClasses: expectedClasses ?? this.expectedClasses,
    );
  }
}

class HistoryService {
  HistoryService._();

  static final HistoryService instance = HistoryService._();

  static const String _historyKey = 'epi_history';
  static const String _confidenceKey = 'epi_confidence_threshold';
  static const String _classThresholdsKey = 'epi_class_thresholds';
  static const String _saveHistoryKey = 'epi_save_history';

  final ValueNotifier<List<HistoryItem>> historyNotifier = ValueNotifier<List<HistoryItem>>(<HistoryItem>[]);
  final ValueNotifier<AppSettings> settingsNotifier = ValueNotifier<AppSettings>(
    const AppSettings(
      confidenceThreshold: 0.35,
      classThresholds: defaultClassConfidenceThresholds,
      saveHistory: true,
      modelPath: 'assets/models/ppt.tflite',
      expectedClasses: fallbackExpectedClassNames,
    ),
  );

  SharedPreferences? _prefs;

  Future<void> initialize() async {
    _prefs = await SharedPreferences.getInstance();
    final List<String> expectedClasses = await loadExpectedClassNames();
    final List<String> rawHistory = _prefs?.getStringList(_historyKey) ?? const <String>[];
    final List<HistoryItem> items = rawHistory
        .map((String item) => HistoryItem.fromMap(jsonDecode(item) as Map<String, dynamic>))
        .toList()
      ..sort((HistoryItem a, HistoryItem b) => b.timestamp.compareTo(a.timestamp));

    final AppSettings settings = settingsNotifier.value.copyWith(
      confidenceThreshold: normalizeConfidenceThreshold(
        _prefs?.getDouble(_confidenceKey) ?? settingsNotifier.value.confidenceThreshold,
      ),
      classThresholds: _loadStoredClassThresholds(
        _prefs?.getString(_classThresholdsKey),
        fallbackValue: settingsNotifier.value.classThresholds,
      ),
      saveHistory: _prefs?.getBool(_saveHistoryKey) ?? settingsNotifier.value.saveHistory,
      expectedClasses: expectedClasses,
    );

    historyNotifier.value = items;
    settingsNotifier.value = settings;
  }

  Future<void> updateConfidenceThreshold(double value) async {
    final double normalizedValue = normalizeConfidenceThreshold(value);
    settingsNotifier.value = settingsNotifier.value.copyWith(confidenceThreshold: normalizedValue);
    await _prefs?.setDouble(_confidenceKey, normalizedValue);
  }

  Future<void> updateClassThreshold(String classKey, double value) async {
    final String canonicalKey = canonicalThresholdKey(classKey);
    final Map<String, double> updated = <String, double>{
      ...settingsNotifier.value.classThresholds,
      canonicalKey: normalizeConfidenceThreshold(value),
    };
    settingsNotifier.value = settingsNotifier.value.copyWith(classThresholds: updated);
    await _prefs?.setString(_classThresholdsKey, jsonEncode(updated));
  }

  Future<void> updateSaveHistory(bool value) async {
    settingsNotifier.value = settingsNotifier.value.copyWith(saveHistory: value);
    await _prefs?.setBool(_saveHistoryKey, value);
  }

  void updateExpectedClasses(List<String> value) {
    final List<String> normalized = value.where((String item) => item.trim().isNotEmpty).toList();
    settingsNotifier.value = settingsNotifier.value.copyWith(
      expectedClasses: normalized.isEmpty ? fallbackExpectedClassNames : normalized,
    );
  }

  Future<void> addHistoryItem(HistoryItem item) async {
    if (!settingsNotifier.value.saveHistory) {
      return;
    }

    final List<HistoryItem> updated = <HistoryItem>[item, ...historyNotifier.value];
    historyNotifier.value = updated;
    await _persistHistory(updated);
  }

  Future<void> clearHistory() async {
    historyNotifier.value = <HistoryItem>[];
    await _prefs?.remove(_historyKey);
  }

  int get totalAlerts =>
      historyNotifier.value.where((HistoryItem item) => item.status.name == 'alerta').length;

  HistoryItem? get lastItem => historyNotifier.value.isEmpty ? null : historyNotifier.value.first;

  double normalizeConfidenceThreshold(double value) {
    return value.clamp(0.10, 0.95).toDouble();
  }

  double thresholdForClass(String className, {AppSettings? settings}) {
    final AppSettings activeSettings = settings ?? settingsNotifier.value;
    final String canonicalKey = canonicalThresholdKey(className);
    final double? specific = activeSettings.classThresholds[canonicalKey];
    return normalizeConfidenceThreshold(specific ?? activeSettings.confidenceThreshold);
  }

  double minimumRealtimeThreshold({AppSettings? settings}) {
    final AppSettings activeSettings = settings ?? settingsNotifier.value;
    final Iterable<double> values = <double>[
      activeSettings.confidenceThreshold,
      ...activeSettings.classThresholds.values,
    ];
    return values.reduce((double a, double b) => a < b ? a : b);
  }

  Map<String, double> _loadStoredClassThresholds(
    String? raw, {
    required Map<String, double> fallbackValue,
  }) {
    if (raw == null || raw.trim().isEmpty) {
      return Map<String, double>.from(fallbackValue);
    }

    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is! Map) {
        return Map<String, double>.from(fallbackValue);
      }

      final Map<String, double> normalized = <String, double>{
        ...fallbackValue,
      };

      for (final MapEntry<Object?, Object?> entry in decoded.entries) {
        final String? key = entry.key?.toString();
        final Object? value = entry.value;
        if (key == null) {
          continue;
        }

        final double? numeric = value is num ? value.toDouble() : double.tryParse(value.toString());
        if (numeric == null) {
          continue;
        }

        normalized[canonicalThresholdKey(key)] = normalizeConfidenceThreshold(numeric);
      }

      return normalized;
    } catch (_) {
      return Map<String, double>.from(fallbackValue);
    }
  }

  Future<void> _persistHistory(List<HistoryItem> items) async {
    final List<String> raw = items.map((HistoryItem item) => jsonEncode(item.toMap())).toList();
    await _prefs?.setStringList(_historyKey, raw);
  }
}
