// utils/logger.dart
// Centralised debug logging for Flight Radar Widget.
//
// Production builds have debug output OFF by default.
// Enable via Settings → DEBUG → Enable debug logging to diagnose
// data source issues without needing a connected terminal session.
//
// Usage:
//   RadarLogger.log('[OpenSky] Token acquired');

import 'package:flutter/foundation.dart';

class RadarLogger {
  RadarLogger._();

  static bool _enabled = false;
  static bool get isEnabled => _enabled;

  static void setEnabled(bool value) {
    _enabled = value;
    if (value) log('[Logger] Debug logging enabled');
  }

  /// Log if enabled. Also prints to Flutter console in kDebugMode.
  static void log(String message) {
    if (!_enabled) return;
    final ts = DateTime.now().toIso8601String().substring(11, 23);
    final line = '[$ts] $message';
    if (kDebugMode) {
      // ignore: avoid_print
      print(line);
    }
    _buffer.add(line);
    if (_buffer.length > 500) _buffer.removeAt(0);
    _notifyListeners();
  }

  // =========================================================
  // In-app log viewer
  // =========================================================

  static final List<String> _buffer = [];
  static final List<VoidCallback> _listeners = [];

  static List<String> get buffer => List.unmodifiable(_buffer);

  static void addListener(VoidCallback l)    => _listeners.add(l);
  static void removeListener(VoidCallback l) => _listeners.remove(l);
  static void _notifyListeners() { for (final l in _listeners) l(); }

  static void clear() {
    _buffer.clear();
    _notifyListeners();
  }
}
