import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '/core/app/app.dart';
import '/core/config/app_binding.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

  AppBinding().dependencies();
  await AppBinding.init();

  runApp(const MyApp());
}
