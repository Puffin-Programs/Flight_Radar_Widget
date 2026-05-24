// models/radar_settings.dart

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'aircraft.dart';
import '../utils/logger.dart';
import 'theme.dart';

class RefreshPreset {
  final int seconds;
  final String label;
  final String note;
  const RefreshPreset({
    required this.seconds,
    required this.label,
    required this.note,
  });
}

const List<RefreshPreset> kRefreshPresets = [
  RefreshPreset(seconds: 10,  label: '10 s',  note: '~8 640 calls/day — needs credentials'),
  RefreshPreset(seconds: 20,  label: '20 s',  note: '~4 320 calls/day — needs credentials'),
  RefreshPreset(seconds: 30,  label: '30 s',  note: '~2 880 calls/day — needs credentials'),
  RefreshPreset(seconds: 60,  label: '1 min', note: '~1 440 calls/day — needs credentials'),
  RefreshPreset(seconds: 120, label: '2 min', note: '~720 calls/day — safe with credentials'),
  RefreshPreset(seconds: 300, label: '5 min', note: '~288 calls/day — safe without credentials'),
  RefreshPreset(seconds: 600, label: '10 min',note: '~144 calls/day — safe without credentials'),
];

class _K {
  static const centerLat           = 'centerLat';
  static const centerLon           = 'centerLon';
  static const rangeNm             = 'rangeNm';
  static const theme               = 'theme';
  static const labelMode           = 'labelMode';
  static const showTrails          = 'showTrails';
  static const trailLength         = 'trailLength';
  static const showRangeRings      = 'showRangeRings';
  static const numberOfRings       = 'numberOfRings';
  static const alwaysOnTop         = 'alwaysOnTop';
  static const windowOpacity       = 'windowOpacity';
  static const dataProvider        = 'dataProvider';
  static const openSkyClientId     = 'openSkyClientId';
  static const openSkyClientSecret = 'openSkyClientSecret';
  static const airLabsApiKey      = 'airLabsApiKey';
  static const refreshIntervalSecs = 'refreshIntervalSecs';
  static const showCommercial      = 'showCommercial';
  static const showCargo           = 'showCargo';
  static const showMilitary        = 'showMilitary';
  static const showHelicopter      = 'showHelicopter';
  static const showLightAircraft   = 'showLightAircraft';
  static const showOnGround        = 'showOnGround';
  static const debugLogging        = 'debugLogging';
}

class RadarSettings extends ChangeNotifier {
  double centerLat;
  double centerLon;
  double rangeNm;
  RadarTheme theme;
  LabelMode labelMode;
  bool showTrails;
  int trailLength;
  bool showRangeRings;
  int numberOfRings;
  double widgetSize;
  bool alwaysOnTop;
  double windowOpacity;
  DataProvider dataProvider;

  // OAuth2 credentials — clientId and clientSecret replace username/password
  String? openSkyClientId;
  String? openSkyClientSecret;

  // AirLabs credentials
  String? airLabsApiKey;

  int refreshIntervalSecs;
  bool showCommercial;
  bool showCargo;
  bool showMilitary;
  bool showHelicopter;
  bool showLightAircraft;
  bool showOnGround;

  bool debugLogging;
  SharedPreferences? _prefs;

  RadarSettings({
    this.centerLat = 55.9533,
    this.centerLon = -3.1883,
    this.rangeNm = 50.0,
    this.theme = RadarTheme.classicGreen,
    this.labelMode = LabelMode.callsign,
    this.showTrails = true,
    this.trailLength = 10,
    this.showRangeRings = true,
    this.numberOfRings = 4,
    this.widgetSize = 480,
    this.alwaysOnTop = true,
    this.windowOpacity = 0.92,
    this.dataProvider = DataProvider.openSky,
    this.openSkyClientId,
    this.openSkyClientSecret,
    this.airLabsApiKey,
    this.refreshIntervalSecs = 300,
    this.showCommercial = true,
    this.showCargo = true,
    this.showMilitary = true,
    this.showHelicopter = true,
    this.showLightAircraft = true,
    this.showOnGround = false,
    this.debugLogging = false,
  });

  static Future<RadarSettings> load() async {
    final prefs = await SharedPreferences.getInstance();
    final s = RadarSettings(
      centerLat:  prefs.getDouble(_K.centerLat)  ?? 55.9533,
      centerLon:  prefs.getDouble(_K.centerLon)  ?? -3.1883,
      rangeNm:    prefs.getDouble(_K.rangeNm)    ?? 50.0,
      theme:      RadarTheme.values[prefs.getInt(_K.theme) ?? 0],
      labelMode:  LabelMode.values[prefs.getInt(_K.labelMode) ?? 1],
      showTrails:        prefs.getBool(_K.showTrails)        ?? true,
      trailLength:       prefs.getInt(_K.trailLength)        ?? 10,
      showRangeRings:    prefs.getBool(_K.showRangeRings)    ?? true,
      numberOfRings:     prefs.getInt(_K.numberOfRings)      ?? 4,
      alwaysOnTop:       prefs.getBool(_K.alwaysOnTop)       ?? true,
      windowOpacity:     prefs.getDouble(_K.windowOpacity)   ?? 0.92,
      dataProvider: DataProvider.values[prefs.getInt(_K.dataProvider) ?? 0],
      openSkyClientId:     prefs.getString(_K.openSkyClientId),
      airLabsApiKey:       prefs.getString(_K.airLabsApiKey),
      openSkyClientSecret: prefs.getString(_K.openSkyClientSecret),
      refreshIntervalSecs: prefs.getInt(_K.refreshIntervalSecs) ?? 300,
      showCommercial:    prefs.getBool(_K.showCommercial)    ?? true,
      showCargo:         prefs.getBool(_K.showCargo)         ?? true,
      showMilitary:      prefs.getBool(_K.showMilitary)      ?? true,
      showHelicopter:    prefs.getBool(_K.showHelicopter)    ?? true,
      showLightAircraft: prefs.getBool(_K.showLightAircraft) ?? true,
      showOnGround:      prefs.getBool(_K.showOnGround)      ?? false,
      debugLogging:      prefs.getBool(_K.debugLogging)      ?? false,
    );
    s._prefs = prefs;
    return s;
  }

  Future<void> _save() async {
    final prefs = _prefs ?? await SharedPreferences.getInstance();
    _prefs = prefs;
    await Future.wait([
      prefs.setDouble(_K.centerLat, centerLat),
      prefs.setDouble(_K.centerLon, centerLon),
      prefs.setDouble(_K.rangeNm, rangeNm),
      prefs.setInt(_K.theme, theme.index),
      prefs.setInt(_K.labelMode, labelMode.index),
      prefs.setBool(_K.showTrails, showTrails),
      prefs.setInt(_K.trailLength, trailLength),
      prefs.setBool(_K.showRangeRings, showRangeRings),
      prefs.setInt(_K.numberOfRings, numberOfRings),
      prefs.setBool(_K.alwaysOnTop, alwaysOnTop),
      prefs.setDouble(_K.windowOpacity, windowOpacity),
      prefs.setInt(_K.dataProvider, dataProvider.index),
      prefs.setInt(_K.refreshIntervalSecs, refreshIntervalSecs),
      prefs.setBool(_K.showCommercial, showCommercial),
      prefs.setBool(_K.showCargo, showCargo),
      prefs.setBool(_K.showMilitary, showMilitary),
      prefs.setBool(_K.showHelicopter, showHelicopter),
      prefs.setBool(_K.showLightAircraft, showLightAircraft),
      prefs.setBool(_K.showOnGround, showOnGround),
      prefs.setBool(_K.debugLogging, debugLogging),
      if (openSkyClientId != null)
        prefs.setString(_K.openSkyClientId, openSkyClientId!)
      else
        prefs.remove(_K.openSkyClientId),
      if (openSkyClientSecret != null)
        prefs.setString(_K.openSkyClientSecret, openSkyClientSecret!)
      else
        prefs.remove(_K.openSkyClientSecret),
      if (airLabsApiKey != null)
        prefs.setString(_K.airLabsApiKey, airLabsApiKey!)
      else
        prefs.remove(_K.airLabsApiKey),
    ]);
  }

  void update({
    double? centerLat,
    double? centerLon,
    double? rangeNm,
    RadarTheme? theme,
    LabelMode? labelMode,
    bool? showTrails,
    int? trailLength,
    bool? showRangeRings,
    int? numberOfRings,
    double? widgetSize,
    bool? alwaysOnTop,
    double? windowOpacity,
    DataProvider? dataProvider,
    String? openSkyClientId,
    String? openSkyClientSecret,
    bool clearOpenSkyClientId = false,
    bool clearOpenSkyClientSecret = false,
    String? airLabsApiKey,
    bool clearAirLabsApiKey = false,
    int? refreshIntervalSecs,
    bool? showCommercial,
    bool? showCargo,
    bool? showMilitary,
    bool? showHelicopter,
    bool? showLightAircraft,
    bool? showOnGround,
    bool? debugLogging,
  }) {
    if (centerLat != null) this.centerLat = centerLat;
    if (centerLon != null) this.centerLon = centerLon;
    if (rangeNm != null) this.rangeNm = rangeNm;
    if (theme != null) this.theme = theme;
    if (labelMode != null) this.labelMode = labelMode;
    if (showTrails != null) this.showTrails = showTrails;
    if (trailLength != null) this.trailLength = trailLength;
    if (showRangeRings != null) this.showRangeRings = showRangeRings;
    if (numberOfRings != null) this.numberOfRings = numberOfRings;
    if (widgetSize != null) this.widgetSize = widgetSize;
    if (alwaysOnTop != null) this.alwaysOnTop = alwaysOnTop;
    if (windowOpacity != null) this.windowOpacity = windowOpacity;
    if (dataProvider != null) this.dataProvider = dataProvider;
    if (clearOpenSkyClientId) this.openSkyClientId = null;
    else if (openSkyClientId != null) this.openSkyClientId = openSkyClientId;
    if (clearOpenSkyClientSecret) this.openSkyClientSecret = null;
    else if (openSkyClientSecret != null) this.openSkyClientSecret = openSkyClientSecret;
    if (clearAirLabsApiKey) this.airLabsApiKey = null;
    else if (airLabsApiKey != null) this.airLabsApiKey = airLabsApiKey;
    if (refreshIntervalSecs != null) this.refreshIntervalSecs = refreshIntervalSecs;
    if (showCommercial != null) this.showCommercial = showCommercial;
    if (showCargo != null) this.showCargo = showCargo;
    if (showMilitary != null) this.showMilitary = showMilitary;
    if (showHelicopter != null) this.showHelicopter = showHelicopter;
    if (showLightAircraft != null) this.showLightAircraft = showLightAircraft;
    if (showOnGround != null) this.showOnGround = showOnGround;
    if (debugLogging != null) { this.debugLogging = debugLogging; RadarLogger.setEnabled(debugLogging); }
    _save();
    notifyListeners();
  }

  bool get hasCredentials {
    switch (dataProvider) {
      case DataProvider.airLabs:
        return airLabsApiKey != null && airLabsApiKey!.trim().isNotEmpty;
      case DataProvider.openSky:
        return openSkyClientId != null &&
            openSkyClientId!.trim().isNotEmpty &&
            openSkyClientSecret != null &&
            openSkyClientSecret!.trim().isNotEmpty;
      case DataProvider.mock:
        return true;
    }
  }

  int get estimatedDailyCallCount =>
      refreshIntervalSecs > 0 ? (86400 / refreshIntervalSecs).floor() : 0;

  String? get rateLimitWarning {
    final daily = estimatedDailyCallCount;
    if (!hasCredentials && daily > 400) {
      return 'Without credentials OpenSky allows ~400 calls/day. '
          'At this interval you will use $daily calls/day. '
          'Add API credentials or increase the interval.';
    }
    if (hasCredentials && daily > 4000) {
      return 'With credentials OpenSky allows ~4 000 calls/day. '
          'At this interval you will use $daily calls/day. '
          'Consider increasing the interval.';
    }
    return null;
  }

  ThemeColours get colours => themeColours(theme);
}
