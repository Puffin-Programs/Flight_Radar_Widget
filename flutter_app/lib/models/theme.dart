// models/theme.dart
// Radar colour themes — centralised so every file imports from one place.

import 'package:flutter/material.dart';

class ThemeColours {
  final Color background;
  final Color grid;
  final Color sweep;
  final Color sweepFade;
  final Color target;
  final Color targetHighlight;
  final Color label;
  final Color ring;

  const ThemeColours({
    required this.background,
    required this.grid,
    required this.sweep,
    required this.sweepFade,
    required this.target,
    required this.targetHighlight,
    required this.label,
    required this.ring,
  });
}

ThemeColours themeColours(dynamic theme) {
  switch (theme.toString().split('.').last) {
    case 'modernBlue':
      return ThemeColours(
        background: const Color(0xFF000818),
        grid:       const Color(0xFF1040a0),
        sweep:      const Color(0xFF3080ff),
        sweepFade:  const Color(0xFF000820),
        target:     const Color(0xFF60c0ff),
        targetHighlight: Colors.white,
        label:      const Color(0xFFa0d8ff),
        ring:       const Color(0xFF102050),
      );
    case 'amber':
      return ThemeColours(
        background: const Color(0xFF100800),
        grid:       const Color(0xFFc06000),
        sweep:      const Color(0xFFffaa00),
        sweepFade:  const Color(0xFF180a00),
        target:     const Color(0xFFffcc44),
        targetHighlight: Colors.white,
        label:      const Color(0xFFffe080),
        ring:       const Color(0xFF502800),
      );
    case 'redAlert':
      return ThemeColours(
        background: const Color(0xFF100000),
        grid:       const Color(0xFF880000),
        sweep:      const Color(0xFFff2020),
        sweepFade:  const Color(0xFF200000),
        target:     const Color(0xFFff6060),
        targetHighlight: Colors.white,
        label:      const Color(0xFFffaaaa),
        ring:       const Color(0xFF400000),
      );
    case 'whitePhosphor':
      return ThemeColours(
        background: const Color(0xFF080808),
        grid:       const Color(0xFF606060),
        sweep:      const Color(0xFFe0e0e0),
        sweepFade:  const Color(0xFF101010),
        target:     Colors.white,
        targetHighlight: const Color(0xFF88ccff),
        label:      const Color(0xFFcccccc),
        ring:       const Color(0xFF303030),
      );
    case 'monochrome':
      return ThemeColours(
        background: Colors.black,
        grid:       const Color(0xFF333333),
        sweep:      const Color(0xFF888888),
        sweepFade:  const Color(0xFF111111),
        target:     Colors.white,
        targetHighlight: const Color(0xFFaaaaaa),
        label:      const Color(0xFFbbbbbb),
        ring:       const Color(0xFF222222),
      );
    case 'classicGreen':
    default:
      return ThemeColours(
        background: const Color(0xFF001408),
        grid:       const Color(0xFF00a844),
        sweep:      const Color(0xFF00ff88),
        sweepFade:  const Color(0xFF002208),
        target:     const Color(0xFF00ff44),
        targetHighlight: Colors.white,
        label:      const Color(0xFFaaffcc),
        ring:       const Color(0xFF005522),
      );
  }
}
