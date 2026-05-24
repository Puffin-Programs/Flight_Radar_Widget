// main.dart

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:window_manager/window_manager.dart';
import 'models/radar_settings.dart';
import 'utils/logger.dart';
import 'providers/radar_view_model.dart';
import 'radar/radar_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final settings = await RadarSettings.load();

  // Apply persisted debug logging preference before anything else runs
  RadarLogger.setEnabled(settings.debugLogging);

  await windowManager.ensureInitialized();

  final windowOptions = WindowOptions(
    size: const Size(520, 560),      // slightly taller to accommodate title bar
    minimumSize: const Size(300, 340),
    center: true,
    backgroundColor: Colors.transparent,
    skipTaskbar: false,
    // Use normal title bar — macOS native controls (close/min/zoom) remain visible
    // and don't overlap the radar canvas.
    titleBarStyle: TitleBarStyle.normal,
    title: 'Flight Radar',
  );

  await windowManager.waitUntilReadyToShow(windowOptions, () async {
    await windowManager.show();
    await windowManager.focus();
    await windowManager.setAlwaysOnTop(settings.alwaysOnTop);
    await windowManager.setOpacity(settings.windowOpacity);
    await windowManager.setResizable(true);
  });

  runApp(FlightRadarApp(settings: settings));
}

class FlightRadarApp extends StatelessWidget {
  final RadarSettings settings;
  const FlightRadarApp({super.key, required this.settings});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider.value(
      value: settings,
      child: ChangeNotifierProxyProvider<RadarSettings, RadarViewModel>(
        create: (context) => RadarViewModel(
          settings: context.read<RadarSettings>(),
        ),
        update: (context, settings, previous) =>
            previous ?? RadarViewModel(settings: settings),
        child: const _App(),
      ),
    );
  }
}

class _App extends StatelessWidget {
  const _App();

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<RadarSettings>();
    final colours  = settings.colours;

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Flight Radar Widget',
      theme: ThemeData(
        colorScheme: ColorScheme.dark(
          primary: colours.sweep,
          surface: colours.background,
        ),
        scaffoldBackgroundColor: colours.background,
      ),
      // No DragToMoveArea wrapper — native title bar handles window dragging
      home: const RadarScreen(),
    );
  }
}
