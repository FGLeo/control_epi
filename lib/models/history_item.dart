import 'epi_status.dart';

class HistoryItem {
  const HistoryItem({
    required this.id,
    required this.timestamp,
    required this.analysisType,
    required this.detectedItems,
    required this.missingItems,
    required this.status,
    required this.message,
  });

  final String id;
  final DateTime timestamp;
  final String analysisType;
  final List<String> detectedItems;
  final List<String> missingItems;
  final EpiStatus status;
  final String message;

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'id': id,
      'timestamp': timestamp.toIso8601String(),
      'analysisType': analysisType,
      'detectedItems': detectedItems,
      'missingItems': missingItems,
      'status': status.name,
      'message': message,
    };
  }

  factory HistoryItem.fromMap(Map<String, dynamic> map) {
    return HistoryItem(
      id: map['id'] as String? ?? '',
      timestamp: DateTime.tryParse(map['timestamp'] as String? ?? '') ?? DateTime.now(),
      analysisType: map['analysisType'] as String? ?? 'camara',
      detectedItems: List<String>.from(map['detectedItems'] as List? ?? const <String>[]),
      missingItems: List<String>.from(map['missingItems'] as List? ?? const <String>[]),
      status: EpiStatus.values.firstWhere(
        (EpiStatus item) => item.name == map['status'],
        orElse: () => EpiStatus.modeloPendiente,
      ),
      message: map['message'] as String? ?? '',
    );
  }
}
