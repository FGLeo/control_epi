import 'epi_status.dart';

class VideoAnalysisResult {
  const VideoAnalysisResult({
    required this.totalAlerts,
    required this.missingElements,
    required this.alertMoments,
    required this.status,
    required this.summary,
    required this.usedLocalFrames,
    required this.usedBackend,
    this.note,
  });

  final int totalAlerts;
  final List<String> missingElements;
  final List<String> alertMoments;
  final EpiStatus status;
  final String summary;
  final bool usedLocalFrames;
  final bool usedBackend;
  final String? note;
}
