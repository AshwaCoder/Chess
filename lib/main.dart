import 'package:flutter/material.dart';

import 'screens/home_screen.dart';
import 'services/settings_service.dart';
import 'services/sound_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final settingsService = SettingsService();
  await settingsService.init();
  SoundService.instance.soundEnabled = settingsService.settings.soundEnabled;
  SoundService.instance.hapticsEnabled =
      settingsService.settings.hapticsEnabled;
  runApp(ChessApp(settingsService: settingsService));
}

class ChessApp extends StatelessWidget {
  final SettingsService settingsService;

  const ChessApp({super.key, required this.settingsService});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Offline Chess',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true).copyWith(
        colorScheme:
            ColorScheme.fromSeed(
              seedColor: const Color(0xFF81B64C),
              brightness: Brightness.dark,
            ).copyWith(
              primary: const Color(0xFF81B64C),
              secondary: const Color(0xFF81B64C),
              surface: const Color(0xFF272522),
            ),
        scaffoldBackgroundColor: const Color(0xFF302E2B),
        cardColor: const Color(0xFF272522),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF262421),
          foregroundColor: Colors.white,
          elevation: 0,
        ),
      ),
      home: HomeScreen(settingsService: settingsService),
    );
  }
}
