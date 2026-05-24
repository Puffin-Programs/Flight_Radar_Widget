// radar/radar_painter.dart
// PPI (Plan Position Indicator) radar renderer.
// Renders: background disc, range rings, bearing lines, rotating sweep,
// sweep fade trail, aircraft blips, heading vectors, position trails,
// and aircraft labels.

import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../models/aircraft.dart';
import '../models/radar_settings.dart';
import '../models/theme.dart';

class RadarPainter extends CustomPainter {
  final List<Aircraft> aircraft;
  final double sweepAngle;        // 0 → 2π (current sweep beam angle)
  final RadarSettings settings;
  final String? selectedIcao;
  final ThemeColours colours;

  RadarPainter({
    required this.aircraft,
    required this.sweepAngle,
    required this.settings,
    required this.colours,
    this.selectedIcao,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final radius = math.min(size.width, size.height) / 2.0;
    final center = Offset(size.width / 2, size.height / 2);

    // Clip everything to the circular radar disc
    final discPath = Path()..addOval(Rect.fromCircle(center: center, radius: radius));
    canvas.save();
    canvas.clipPath(discPath);

    _drawBackground(canvas, center, radius);
    _drawRangeRings(canvas, center, radius);
    _drawBearingLines(canvas, center, radius);
    _drawSweepFade(canvas, center, radius);
    _drawSweepBeam(canvas, center, radius);
    _drawTrails(canvas, center, radius);
    _drawAircraft(canvas, center, radius);

    canvas.restore();

    // Disc border — drawn outside clip so it appears over edge blips
    _drawDiscBorder(canvas, center, radius);

    // Labels are drawn outside the clip to allow overflow
    _drawLabels(canvas, center, radius);

    // Compass rose around the edge
    _drawCompass(canvas, center, radius);

    // Status bar at bottom
    _drawStatusBar(canvas, size, center, radius);
  }

  // =========================================================
  // Background
  // =========================================================

  void _drawBackground(Canvas canvas, Offset center, double radius) {
    final paint = Paint()
      ..color = colours.background
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, radius, paint);
  }

  // =========================================================
  // Range rings
  // =========================================================

  void _drawRangeRings(Canvas canvas, Offset center, double radius) {
    if (!settings.showRangeRings) return;
    final n = settings.numberOfRings;
    final ringPaint = Paint()
      ..color = colours.ring
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.5;

    for (int i = 1; i <= n; i++) {
      final r = radius * i / n;
      canvas.drawCircle(center, r, ringPaint);
    }

    // Range ring labels
    final labelStyle = TextStyle(
      color: colours.ring.withOpacity(0.8),
      fontSize: 9,
      fontFamily: 'monospace',
    );
    for (int i = 1; i <= n; i++) {
      final r = radius * i / n;
      final nm = (settings.rangeNm * i / n).toStringAsFixed(0);
      _drawText(canvas, '$nm nm', Offset(center.dx + 2, center.dy - r + 2), labelStyle);
    }
  }

  // =========================================================
  // Bearing lines (cardinal + intercardinal)
  // =========================================================

  void _drawBearingLines(Canvas canvas, Offset center, double radius) {
    final paint = Paint()
      ..color = colours.grid.withOpacity(0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.4;

    for (int deg = 0; deg < 360; deg += 45) {
      final rad = deg * math.pi / 180;
      final dx = radius * math.sin(rad);
      final dy = -radius * math.cos(rad);
      canvas.drawLine(center, center + Offset(dx, dy), paint);
    }
  }

  // =========================================================
  // Sweep fade (the decaying green afterglow behind the beam)
  // =========================================================

  void _drawSweepFade(Canvas canvas, Offset center, double radius) {
    // The fade is a wedge swept behind the current beam over ~300°
    const trailArc = 5 * math.pi / 3; // 300°
    const steps = 60;

    for (int i = 0; i < steps; i++) {
      final frac = i / steps; // 0 = oldest, 1 = newest
      final angle = sweepAngle - trailArc * (1 - frac);
      final sweepSize = trailArc / steps;

      final opacity = frac * frac * 0.35; // quadratic fade

      final paint = Paint()
        ..style = PaintingStyle.fill
        ..color = colours.sweep.withOpacity(opacity);

      final rect = Rect.fromCircle(center: center, radius: radius);
      // Dart angles: 0 = East, we use North=0 so subtract π/2
      canvas.drawArc(rect, angle - math.pi / 2, sweepSize, true, paint);
    }
  }

  // =========================================================
  // Sweep beam
  // =========================================================

  void _drawSweepBeam(Canvas canvas, Offset center, double radius) {
    final beamWidth = 0.28; // radians — ~16°

    // Bright leading edge
    final shader = ui.Gradient.sweep(
      center,
      [
        colours.sweep.withOpacity(0.0),
        colours.sweep.withOpacity(0.85),
        colours.sweep.withOpacity(0.0),
      ],
      [0.0, 0.85, 1.0],
      TileMode.clamp,
      sweepAngle - math.pi / 2 - beamWidth,
      sweepAngle - math.pi / 2 + 0.05,
    );

    final paint = Paint()
      ..shader = shader
      ..style = PaintingStyle.fill;

    final rect = Rect.fromCircle(center: center, radius: radius);
    canvas.drawArc(
      rect,
      sweepAngle - math.pi / 2 - beamWidth,
      beamWidth,
      true,
      paint,
    );
  }

  // =========================================================
  // Aircraft trails
  // =========================================================

  void _drawTrails(Canvas canvas, Offset center, double radius) {
    if (!settings.showTrails) return;

    for (final a in aircraft) {
      if (a.trail.length < 2) continue;

      for (int i = 0; i < a.trail.length - 1; i++) {
        final frac = i / a.trail.length;
        final opacity = frac * 0.6;

        final paint = Paint()
          ..color = colours.target.withOpacity(opacity)
          ..strokeWidth = 1.0
          ..style = PaintingStyle.stroke;

        final (x0, y0) = a.trail[i];
        final (x1, y1) = a.trail[i + 1];

        // y is North = positive, but screen y increases downward → flip y
        final p0 = center + Offset(x0 * radius, -y0 * radius);
        final p1 = center + Offset(x1 * radius, -y1 * radius);
        canvas.drawLine(p0, p1, paint);
      }
    }
  }

  // =========================================================
  // Aircraft blips + heading vectors
  // =========================================================

  void _drawAircraft(Canvas canvas, Offset center, double radius) {
    for (final a in aircraft) {
      final isSelected = a.icao24 == selectedIcao;

      // Screen position (flip Y — screen Y grows downward)
      final pos = center + Offset(a.radarX * radius, -a.radarY * radius);

      // Blip glow (selected aircraft gets a highlight ring)
      if (isSelected) {
        final glowPaint = Paint()
          ..color = colours.targetHighlight.withOpacity(0.4)
          ..style = PaintingStyle.fill;
        canvas.drawCircle(pos, 10, glowPaint);
      }

      // Main blip
      final blipPaint = Paint()
        ..color = isSelected ? colours.targetHighlight : colours.target
        ..style = PaintingStyle.fill;
      canvas.drawCircle(pos, isSelected ? 5 : 3.5, blipPaint);

      // Heading vector (if known)
      if (a.headingDeg != null) {
        final hdg = a.headingDeg! * math.pi / 180.0;
        final vectorLen = 14.0;
        final dx = vectorLen * math.sin(hdg);
        final dy = -vectorLen * math.cos(hdg); // flip Y for screen
        final vectorPaint = Paint()
          ..color = colours.target.withOpacity(0.7)
          ..strokeWidth = 1.0
          ..style = PaintingStyle.stroke;
        canvas.drawLine(pos, pos + Offset(dx, dy), vectorPaint);
      }

      // Altitude indicator — small chevron above or below based on vertical rate
      if (a.verticalRateFpm != null && a.verticalRateFpm!.abs() > 100) {
        final up = a.verticalRateFpm! > 0;
        _drawAltitudeTick(canvas, pos, up, colours.label);
      }
    }
  }

  void _drawAltitudeTick(Canvas canvas, Offset pos, bool up, Color color) {
    final paint = Paint()
      ..color = color.withOpacity(0.8)
      ..strokeWidth = 1.0
      ..style = PaintingStyle.stroke;
    final yOffset = up ? -7.0 : 7.0;
    final p1 = pos + Offset(-3, yOffset + (up ? 3 : -3));
    final p2 = pos + Offset(0, yOffset);
    final p3 = pos + Offset(3, yOffset + (up ? 3 : -3));
    canvas.drawLine(p1, p2, paint);
    canvas.drawLine(p2, p3, paint);
  }

  // =========================================================
  // Labels
  // =========================================================

  void _drawLabels(Canvas canvas, Offset center, double radius) {
    if (settings.labelMode == LabelMode.none) return;

    for (final a in aircraft) {
      final text = a.label(settings.labelMode);
      if (text.isEmpty) continue;

      final pos = center + Offset(a.radarX * radius, -a.radarY * radius);
      final labelOffset = Offset(7, -14);

      final style = TextStyle(
        color: colours.label,
        fontSize: 9,
        fontFamily: 'monospace',
        fontWeight: a.icao24 == selectedIcao ? FontWeight.bold : FontWeight.normal,
        height: 1.3,
      );

      _drawText(canvas, text, pos + labelOffset, style);
    }
  }

  // =========================================================
  // Disc border
  // =========================================================

  void _drawDiscBorder(Canvas canvas, Offset center, double radius) {
    final paint = Paint()
      ..color = colours.grid
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas.drawCircle(center, radius, paint);
  }

  // =========================================================
  // Compass rose (N/S/E/W markers)
  // =========================================================

  void _drawCompass(Canvas canvas, Offset center, double radius) {
    const labels = ['N', 'E', 'S', 'W'];
    const angles = [0.0, math.pi / 2, math.pi, 3 * math.pi / 2];
    final style = TextStyle(
      color: colours.grid,
      fontSize: 10,
      fontWeight: FontWeight.bold,
      fontFamily: 'monospace',
    );

    for (int i = 0; i < 4; i++) {
      final angle = angles[i];
      final dx = (radius + 14) * math.sin(angle);
      final dy = -(radius + 14) * math.cos(angle);
      _drawText(canvas, labels[i], center + Offset(dx - 4, dy - 7), style);
    }
  }

  // =========================================================
  // Status bar
  // =========================================================

  void _drawStatusBar(Canvas canvas, Size size, Offset center, double radius) {
    final style = TextStyle(
      color: colours.label.withOpacity(0.7),
      fontSize: 9,
      fontFamily: 'monospace',
    );

    final acCount = '${aircraft.length} AC';
    final range = '${settings.rangeNm.toStringAsFixed(0)} nm';
    _drawText(canvas, '$acCount  |  $range', Offset(8, size.height - 14), style);
  }

  // =========================================================
  // Text helper
  // =========================================================

  void _drawText(Canvas canvas, String text, Offset position, TextStyle style) {
    final spans = text.split('\n');
    double yOff = 0;
    for (final span in spans) {
      final tp = TextPainter(
        text: TextSpan(text: span, style: style),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, position + Offset(0, yOff));
      yOff += (style.fontSize ?? 10) * (style.height ?? 1.3);
    }
  }

  @override
  bool shouldRepaint(covariant RadarPainter oldDelegate) => true;
}
