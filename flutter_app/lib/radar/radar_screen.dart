// radar/radar_screen.dart
// Main radar widget screen.
// Hosts the animated sweep canvas, aircraft detail panel,
// and the floating toolbar.

import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/aircraft.dart';
import '../models/radar_settings.dart';
import '../models/theme.dart';
import '../providers/radar_view_model.dart';
import 'radar_painter.dart';
import '../settings/settings_panel.dart';
import 'map_radar_screen.dart';

class RadarScreen extends StatefulWidget {
  const RadarScreen({super.key});

  @override
  State<RadarScreen> createState() => _RadarScreenState();
}

class _RadarScreenState extends State<RadarScreen>
    with TickerProviderStateMixin {
  late AnimationController _sweepController;
  bool _showSettings = false;

  @override
  void initState() {
    super.initState();
    _sweepController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    )..repeat();
  }

  @override
  void dispose() {
    _sweepController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<RadarSettings>();
    final vm = context.watch<RadarViewModel>();
    final colours = settings.colours;

    return Scaffold(
      backgroundColor: colours.background,
      body: Stack(
        children: [
          // =========================================================
          // Main radar canvas
          // =========================================================
          Positioned.fill(
            child: GestureDetector(
              onTapUp: (details) => _handleTap(context, details),
              child: AnimatedBuilder(
                animation: _sweepController,
                builder: (context, _) {
                  final sweepAngle = _sweepController.value * 2 * math.pi;
                  return CustomPaint(
                    painter: RadarPainter(
                      aircraft: vm.aircraft,
                      sweepAngle: sweepAngle,
                      settings: settings,
                      colours: colours,
                      selectedIcao: vm.selectedIcao,
                    ),
                    size: Size.infinite,
                  );
                },
              ),
            ),
          ),

          // =========================================================
          // Top toolbar (theme picker, range, refresh, settings)
          // =========================================================
          Positioned(
            top: 6,
            left: 0,
            right: 0,
            child: _Toolbar(
              onSettingsTap: () => setState(() => _showSettings = !_showSettings),
              onRefreshTap: () => vm.refresh(),
              onMapTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const MapRadarScreen()),
              ),
              loading: vm.loading,
              colours: colours,
            ),
          ),

          // =========================================================
          // Error banner
          // =========================================================
          if (vm.error != null)
            Positioned(
              bottom: 24,
              left: 12,
              right: 12,
              child: _ErrorBanner(message: vm.error!, colours: colours),
            ),

          // =========================================================
          // Selected aircraft info panel
          // =========================================================
          if (vm.selectedAircraft != null)
            Positioned(
              bottom: 24,
              right: 12,
              child: _AircraftDetailPanel(
                aircraft: vm.selectedAircraft!,
                colours: colours,
                onClose: () => vm.selectAircraft(null),
              ),
            ),

          // =========================================================
          // Settings panel overlay
          // =========================================================
          if (_showSettings)
            Positioned.fill(
              child: SettingsPanel(
                colours: colours,
                onClose: () => setState(() => _showSettings = false),
              ),
            ),
        ],
      ),
    );
  }

  void _handleTap(BuildContext context, TapUpDetails details) {
    final vm = context.read<RadarViewModel>();
    final settings = context.read<RadarSettings>();

    final size = (context.findRenderObject() as RenderBox).size;
    final radius = math.min(size.width, size.height) / 2.0;
    final center = Offset(size.width / 2, size.height / 2);

    // Find the nearest aircraft within 16px of tap
    Aircraft? nearest;
    double nearestDist = 16;

    for (final a in vm.aircraft) {
      final pos = center + Offset(a.radarX * radius, -a.radarY * radius);
      final d = (details.localPosition - pos).distance;
      if (d < nearestDist) {
        nearestDist = d;
        nearest = a;
      }
    }

    vm.selectAircraft(nearest?.icao24);
  }
}

// =========================================================
// Toolbar
// =========================================================

class _Toolbar extends StatelessWidget {
  final VoidCallback onSettingsTap;
  final VoidCallback onRefreshTap;
  final VoidCallback onMapTap;
  final bool loading;
  final ThemeColours colours;

  const _Toolbar({
    required this.onSettingsTap,
    required this.onRefreshTap,
    required this.onMapTap,
    required this.loading,
    required this.colours,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        if (loading)
          Padding(
            padding: const EdgeInsets.all(8.0),
            child: SizedBox(
              width: 12, height: 12,
              child: CircularProgressIndicator(
                strokeWidth: 1.5,
                color: colours.sweep,
              ),
            ),
          ),
        _ToolbarButton(
          icon: Icons.refresh,
          colours: colours,
          onTap: onRefreshTap,
          tooltip: 'Refresh',
        ),
        _ToolbarButton(
          icon: Icons.map_outlined,
          colours: colours,
          onTap: onMapTap,
          tooltip: 'Map view',
        ),
        _ToolbarButton(
          icon: Icons.settings,
          colours: colours,
          onTap: onSettingsTap,
          tooltip: 'Settings',
        ),
        const SizedBox(width: 4),
      ],
    );
  }
}

class _ToolbarButton extends StatelessWidget {
  final IconData icon;
  final ThemeColours colours;
  final VoidCallback onTap;
  final String tooltip;

  const _ToolbarButton({
    required this.icon,
    required this.colours,
    required this.onTap,
    required this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          margin: const EdgeInsets.all(3),
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            color: colours.background.withOpacity(0.7),
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: colours.grid.withOpacity(0.4), width: 0.5),
          ),
          child: Icon(icon, color: colours.sweep, size: 16),
        ),
      ),
    );
  }
}

// =========================================================
// Aircraft detail panel
// =========================================================

class _AircraftDetailPanel extends StatelessWidget {
  final Aircraft aircraft;
  final ThemeColours colours;
  final VoidCallback onClose;

  const _AircraftDetailPanel({
    required this.aircraft,
    required this.colours,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 200,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colours.background.withOpacity(0.92),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: colours.grid.withOpacity(0.7), width: 1),
      ),
      child: DefaultTextStyle(
        style: TextStyle(
          color: colours.label,
          fontSize: 11,
          fontFamily: 'monospace',
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  aircraft.displayLabel,
                  style: TextStyle(
                    color: colours.target,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                GestureDetector(
                  onTap: onClose,
                  child: Icon(Icons.close, size: 14, color: colours.label),
                ),
              ],
            ),
            if (aircraft.tailNumber != null) ...[
              const SizedBox(height: 4),
              Text(aircraft.tailNumber!),
            ],
            const SizedBox(height: 6),
            _InfoRow('Altitude', aircraft.altitudeLabel, colours),
            _InfoRow('Speed', aircraft.speedKts != null
                ? '${aircraft.speedKts!.toStringAsFixed(0)} kt'
                : '---', colours),
            _InfoRow('Heading', aircraft.headingDeg != null
                ? '${aircraft.headingDeg!.toStringAsFixed(0)}°'
                : '---', colours),
            _InfoRow('V/S', aircraft.verticalRateFpm != null
                ? '${aircraft.verticalRateFpm! > 0 ? '+' : ''}${aircraft.verticalRateFpm!.toStringAsFixed(0)} fpm'
                : '---', colours),
            _InfoRow('Distance', '${aircraft.distanceNm.toStringAsFixed(1)} nm', colours),
            _InfoRow('Bearing', '${aircraft.bearingDeg.toStringAsFixed(0)}°', colours),
            if (aircraft.routeLabel != null) ...[
              const SizedBox(height: 6),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                decoration: BoxDecoration(
                  color: colours.sweep.withOpacity(0.08),
                  border: Border.all(color: colours.sweep.withOpacity(0.3), width: 0.5),
                  borderRadius: BorderRadius.circular(3),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.flight_takeoff, size: 10, color: colours.sweep),
                        const SizedBox(width: 5),
                        Text(
                          aircraft.routeLabel!,
                          style: TextStyle(
                            color: colours.sweep,
                            fontSize: 11,
                            fontFamily: 'monospace',
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Icon(Icons.flight_land, size: 10, color: colours.sweep),
                      ],
                    ),
                    if (aircraft.routeConfidence != null) ...[
                      const SizedBox(height: 2),
                      Tooltip(
                        message: aircraft.routeConfidenceTooltip ?? '',
                        child: Text(
                          aircraft.routeConfidenceLabel ?? '',
                          style: TextStyle(
                            color: _confidenceColour(
                                aircraft.routeConfidence!, colours),
                            fontSize: 8,
                            fontFamily: 'monospace',
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

Color _confidenceColour(String confidence, ThemeColours colours) {
  switch (confidence) {
    case 'high':   return colours.sweep.withOpacity(0.9);
    case 'medium': return colours.label.withOpacity(0.7);
    case 'low':    return colours.grid.withOpacity(0.8);
    default:       return colours.grid;
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;
  final ThemeColours colours;

  const _InfoRow(this.label, this.value, this.colours);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(color: colours.grid, fontSize: 10)),
          Text(value, style: TextStyle(color: colours.label, fontSize: 10)),
        ],
      ),
    );
  }
}

// =========================================================
// Error banner
// =========================================================

class _ErrorBanner extends StatelessWidget {
  final String message;
  final ThemeColours colours;

  const _ErrorBanner({required this.message, required this.colours});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: colours.background.withOpacity(0.9),
        border: Border.all(color: Colors.red.withOpacity(0.7), width: 1),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        '⚠ $message',
        style: const TextStyle(color: Colors.red, fontSize: 10, fontFamily: 'monospace'),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}
