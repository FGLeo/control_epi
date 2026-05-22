import 'package:flutter/material.dart';

import 'app.dart';
import 'services/history_service.dart';
import 'services/yolo_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await HistoryService.instance.initialize();
  await YoloService.instance.refreshModelState();
  runApp(const App());
}
