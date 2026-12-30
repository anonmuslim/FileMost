import 'package:flutter/widgets.dart';

import 'app.dart';
import 'app_config.dart';
import 'services/filemost_api.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await AppConfig.load();
  await FileMostApi.instance.restoreSession();

  runApp(const FileMostApp());
}
