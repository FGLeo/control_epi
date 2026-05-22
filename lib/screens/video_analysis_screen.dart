import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';

import '../core/constants/app_colors.dart';
import '../models/history_item.dart';
import '../models/video_analysis_result.dart';
import '../services/history_service.dart';
import '../services/video_analysis_service.dart';

class VideoAnalysisScreen extends StatefulWidget {
  const VideoAnalysisScreen({super.key});

  static const String routeName = '/video';

  @override
  State<VideoAnalysisScreen> createState() => _VideoAnalysisScreenState();
}

class _VideoAnalysisScreenState extends State<VideoAnalysisScreen> {
  final ImagePicker _picker = ImagePicker();
  final VideoAnalysisService _service = VideoAnalysisService.instance;
  final HistoryService _historyService = HistoryService.instance;

  XFile? _videoFile;
  VideoPlayerController? _videoController;
  bool _loadingVideo = false;
  bool _analyzing = false;
  VideoAnalysisResult? _result;

  @override
  void dispose() {
    _videoController?.dispose();
    super.dispose();
  }

  Future<void> _pickVideo() async {
    setState(() {
      _loadingVideo = true;
    });

    final XFile? selected = await _picker.pickVideo(source: ImageSource.gallery);

    if (selected == null) {
      if (mounted) {
        setState(() {
          _loadingVideo = false;
        });
      }
      return;
    }

    await _videoController?.dispose();
    final VideoPlayerController controller = VideoPlayerController.file(File(selected.path));
    await controller.initialize();

    if (!mounted) {
      return;
    }

    setState(() {
      _videoFile = selected;
      _videoController = controller;
      _loadingVideo = false;
      _result = null;
    });
  }

  Future<void> _analyzeVideo() async {
    if (_videoFile == null || _videoController == null) {
      return;
    }

    setState(() {
      _analyzing = true;
    });

    final double threshold = _historyService.settingsNotifier.value.confidenceThreshold;
    final VideoAnalysisResult result = await _service.analyzeVideo(
      videoFile: _videoFile!,
      duration: _videoController!.value.duration,
      confidenceThreshold: threshold,
    );

    await _historyService.addHistoryItem(
      HistoryItem(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        timestamp: DateTime.now(),
        analysisType: 'video',
        detectedItems: const <String>[],
        missingItems: result.missingElements,
        status: result.status,
        message: result.summary,
      ),
    );

    if (mounted) {
      setState(() {
        _result = result;
        _analyzing = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Analisis de video')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          ElevatedButton.icon(
            onPressed: _loadingVideo ? null : _pickVideo,
            icon: const Icon(Icons.video_file_rounded),
            label: Text(_loadingVideo ? 'Cargando video...' : 'Seleccionar video'),
          ),
          const SizedBox(height: 16),
          if (_videoController != null)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: AppColors.outline),
              ),
              child: Column(
                children: <Widget>[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: AspectRatio(
                      aspectRatio: _videoController!.value.aspectRatio,
                      child: VideoPlayer(_videoController!),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: <Widget>[
                      IconButton(
                        onPressed: () {
                          final bool isPlaying = _videoController!.value.isPlaying;
                          if (isPlaying) {
                            _videoController!.pause();
                          } else {
                            _videoController!.play();
                          }
                          setState(() {});
                        },
                        icon: Icon(
                          _videoController!.value.isPlaying
                              ? Icons.pause_circle_filled_rounded
                              : Icons.play_circle_fill_rounded,
                        ),
                      ),
                      Expanded(
                        child: VideoProgressIndicator(
                          _videoController!,
                          allowScrubbing: true,
                          colors: const VideoProgressColors(
                            playedColor: AppColors.tertiary,
                            backgroundColor: AppColors.outline,
                            bufferedColor: AppColors.secondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: _videoFile == null || _analyzing ? null : _analyzeVideo,
            icon: const Icon(Icons.analytics_rounded),
            label: Text(_analyzing ? 'Analizando...' : 'Ejecutar analisis'),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: AppColors.outline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text('VideoAnalysisService', style: textTheme.titleMedium),
                const SizedBox(height: 8),
                const Text(
                  'Servicio preparado para analisis local por frames y para envio futuro a una API FastAPI cuando se requiera un procesamiento completo del video.',
                ),
              ],
            ),
          ),
          if (_result != null) ...<Widget>[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: AppColors.outline),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text('Resultado general', style: textTheme.titleMedium),
                  const SizedBox(height: 14),
                  _ResultRow(label: 'Total de alertas', value: '${_result!.totalAlerts}'),
                  _ResultRow(
                    label: 'Elementos faltantes detectados',
                    value: _result!.missingElements.isEmpty
                        ? 'Ninguno'
                        : _result!.missingElements.join(', '),
                  ),
                  _ResultRow(
                    label: 'Tiempo aproximado donde aparece la alerta',
                    value: _result!.alertMoments.isEmpty ? 'Sin alertas' : _result!.alertMoments.join(', '),
                  ),
                  _ResultRow(label: 'Estado general', value: _result!.summary),
                  if (_result!.note != null) ...<Widget>[
                    const SizedBox(height: 12),
                    Text(
                      _result!.note!,
                      style: textTheme.bodySmall?.copyWith(color: AppColors.muted),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ResultRow extends StatelessWidget {
  const _ResultRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.muted),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
        ],
      ),
    );
  }
}
