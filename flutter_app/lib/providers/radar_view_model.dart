// providers/radar_view_model.dart

import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../models/aircraft.dart';
import '../models/radar_settings.dart';
import 'opensky_provider.dart';
import 'airlabs_provider.dart';
import 'route_enrichment.dart';

class RadarViewModel extends ChangeNotifier {
  final RadarSettings settings;

  List<Aircraft> _aircraft = [];
  List<Aircraft> get aircraft => _aircraft;

  String? _error;
  String? get error => _error;

  bool _loading = false;
  bool get loading => _loading;

  DateTime? _lastUpdate;
  DateTime? get lastUpdate => _lastUpdate;

  String? _selectedIcao;
  String? get selectedIcao => _selectedIcao;

  Aircraft? get selectedAircraft =>
      _aircraft.where((a) => a.icao24 == _selectedIcao).firstOrNull;

  final Map<String, List<(double, double)>> _trailHistory = {};

  Timer? _refreshTimer;

  // Long-lived HTTP clients — one per provider
  final OpenSkyClient _openSkyClient = OpenSkyClient();
  final AirLabsClient _airLabsClient = AirLabsClient();

  RouteEnrichmentService? _routeService;

  RadarViewModel({required this.settings}) {
    settings.addListener(_onSettingsChanged);
    _buildRouteService();
    _scheduleRefresh();
    // Delay the first fetch by 1 second so shared_preferences has
    // fully propagated credentials into settings before we hit the API.
    Future.delayed(const Duration(seconds: 1), _fetch);
  }

  // =========================================================
  // Settings change handler
  // =========================================================

  void _onSettingsChanged() {
    // Rebuild route service if credentials changed
    _buildRouteService();
    // Reschedule timer with (possibly new) interval
    _scheduleRefresh();
    notifyListeners();
  }

  void _buildRouteService() {
    _routeService?.dispose();
    _routeService = RouteEnrichmentService(
      clientId: settings.openSkyClientId,
      clientSecret: settings.openSkyClientSecret,
    );
  }

  void _scheduleRefresh() {
    _refreshTimer?.cancel();
    _refreshTimer = Timer.periodic(
      Duration(seconds: settings.refreshIntervalSecs),
      (_) => _fetch(),
    );
  }

  // =========================================================
  // Data fetch
  // =========================================================

  Future<void> _fetch() async {
    _loading = true;
    notifyListeners();

    try {
      List<Aircraft> raw;

      if (settings.dataProvider == DataProvider.mock) {
        raw = _generateMockAircraft();
      } else {
        // Credentials are read from settings here — always current,
        // even if the user just updated them in the settings panel.
        if (settings.dataProvider == DataProvider.airLabs) {
          raw = await _airLabsClient.fetchInRadius(
            centerLat: settings.centerLat,
            centerLon: settings.centerLon,
            radiusNm: settings.rangeNm,
            apiKey: settings.airLabsApiKey ?? '',
          );
          // AirLabs returns IATA codes directly — skip route enrichment
        } else {
          raw = await _openSkyClient.fetchInRadius(
            centerLat: settings.centerLat,
            centerLon: settings.centerLon,
            radiusNm: settings.rangeNm,
            clientId: settings.openSkyClientId,
            clientSecret: settings.openSkyClientSecret,
          );
        }
      }

      final projected = _projectAll(raw);

      // Background route enrichment — only needed for OpenSky
      // (AirLabs returns dep/arr IATA codes directly in the flight record)
      if (settings.dataProvider != DataProvider.airLabs) {
        _routeService?.enrichAll(projected.map((a) => a.callsign));
      }

      // Update trails and attach cached routes
      final enriched = projected.map((a) {
        final history = _trailHistory.putIfAbsent(a.icao24, () => []);
        history.add((a.radarX, a.radarY));
        if (history.length > settings.trailLength) history.removeAt(0);

        final route = a.callsign != null
            ? _routeService?.getCached(a.callsign!)
            : null;

        final trail = settings.showTrails
            ? List<(double, double)>.from(_trailHistory[a.icao24] ?? [])
            : <(double, double)>[];

        return Aircraft(
          icao24: a.icao24,
          callsign: a.callsign,
          tailNumber: a.tailNumber,
          originAirport: route?.originIata,
          destinationAirport: route?.destinationIata,
          routeSource: route?.source,
          radarX: a.radarX,
          radarY: a.radarY,
          distanceNm: a.distanceNm,
          bearingDeg: a.bearingDeg,
          altitudeFt: a.altitudeFt,
          headingDeg: a.headingDeg,
          speedKts: a.speedKts,
          verticalRateFpm: a.verticalRateFpm,
          onGround: a.onGround,
          trail: trail,
        );
      }).toList();

      // Prune trails for aircraft no longer in range
      final currentIcaos = enriched.map((a) => a.icao24).toSet();
      _trailHistory.removeWhere((k, _) => !currentIcaos.contains(k));

      _aircraft = _applyFilters(enriched);
      _error = null;
      _lastUpdate = DateTime.now();

      // Schedule repeated route attachment attempts — route lookups
      // are async and may arrive well after the main fetch completes.
      // We try at 5s, 10s, 20s, 40s after each fetch.
      for (final delay in [5, 10, 20, 40]) {
        Future.delayed(Duration(seconds: delay), _attachCachedRoutes);
      }
    } catch (e) {
      _error = e.toString().replaceFirst('Exception: ', '');
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  void _attachCachedRoutes() {
    bool changed = false;
    _aircraft = _aircraft.map((a) {
      // Skip only if both airports already known
      if (a.originAirport != null && a.destinationAirport != null) return a;
      final route = a.callsign != null
          ? _routeService?.getCached(a.callsign!)
          : null;
      if (route?.originIata == null) return a;
      changed = true;
      return Aircraft(
        icao24: a.icao24,
        callsign: a.callsign,
        tailNumber: a.tailNumber,
        originAirport: route!.originIata,
        destinationAirport: route.destinationIata,
        radarX: a.radarX,
          routeSource: route.source,
        radarY: a.radarY,
        distanceNm: a.distanceNm,
        bearingDeg: a.bearingDeg,
        altitudeFt: a.altitudeFt,
        headingDeg: a.headingDeg,
        speedKts: a.speedKts,
        verticalRateFpm: a.verticalRateFpm,
        onGround: a.onGround,
        trail: a.trail,
      );
    }).toList();
    if (changed) notifyListeners();
  }

  Future<void> refresh() => _fetch();

  void selectAircraft(String? icao24) {
    _selectedIcao = icao24;
    notifyListeners();
  }

  // =========================================================
  // Coordinate projection
  // =========================================================

  List<Aircraft> _projectAll(List<Aircraft> raw) {
    return raw.map((a) {
      final lat = a.radarY;
      final lon = a.radarX;
      if (lat == 0 && lon == 0) return null;

      final dist =
          _haversineNm(settings.centerLat, settings.centerLon, lat, lon);
      if (dist > settings.rangeNm) return null;

      final brg =
          _bearingDeg(settings.centerLat, settings.centerLon, lat, lon);
      final r = (dist / settings.rangeNm).clamp(0.0, 1.0);
      final theta = brg * math.pi / 180.0;

      return Aircraft(
        icao24: a.icao24,
        callsign: a.callsign,
        tailNumber: a.tailNumber,
        originAirport: a.originAirport,
        destinationAirport: a.destinationAirport,
        radarX: r * math.sin(theta),
        radarY: r * math.cos(theta),
        distanceNm: dist,
        bearingDeg: brg,
        altitudeFt: a.altitudeFt,
        headingDeg: a.headingDeg,
        speedKts: a.speedKts,
        verticalRateFpm: a.verticalRateFpm,
        onGround: a.onGround,
      );
    }).whereType<Aircraft>().toList();
  }

  List<Aircraft> _applyFilters(List<Aircraft> aircraft) {
    return aircraft.where((a) {
      if (!settings.showOnGround && a.onGround) return false;
      return true;
    }).toList();
  }

  // =========================================================
  // Mock data
  // =========================================================

  int _mockTick = 0;

  List<Aircraft> _generateMockAircraft() {
    _mockTick++;
    final callsigns = [
      'BAW123', 'EZY456', 'RYR789', 'VIR001',
      'TOM234', 'DLH567', 'AFR123', 'KLM456',
      'IBE789', 'SAS001',
    ];
    final origins = ['EGPH', 'EGLL', 'EGKK', 'EGCC', 'EHAM', 'LFPG'];
    final dests = ['EGLL', 'KJFK', 'OMDB', 'VHHH', 'YSSY', 'EGPH'];

    return List.generate(callsigns.length, (i) {
      final baseAngle = (i / callsigns.length) * 2 * math.pi;
      final angle =
          baseAngle + _mockTick * 0.01 * (i % 2 == 0 ? 1 : -1);
      final frac = 0.15 + (i % 4) * 0.18;
      final r = frac * settings.rangeNm;
      final lat = settings.centerLat + r / 60.0 * math.cos(angle);
      final lon = settings.centerLon +
          r / 60.0 * math.sin(angle) /
              math.cos(settings.centerLat * math.pi / 180.0);

      return Aircraft(
        icao24: 'MOCK${i.toRadixString(16).padLeft(2, '0').toUpperCase()}',
        callsign: callsigns[i],
        tailNumber: 'G-MK${i.toString().padLeft(2, '0')}',
        originAirport: icaoToIata(origins[i % origins.length]),
        destinationAirport: icaoToIata(dests[i % dests.length]),
        radarX: lon,
        radarY: lat,
        distanceNm: 0,
        bearingDeg: 0,
        altitudeFt: 5000.0 + i * 3500.0,
        headingDeg: (angle * 180 / math.pi + 90) % 360,
        speedKts: 220.0 + i * 28.0,
        verticalRateFpm: i % 3 == 0 ? 800 : i % 3 == 1 ? -600 : 0,
        onGround: false,
      );
    });
  }

  // =========================================================
  // Geo helpers
  // =========================================================

  static double _haversineNm(
      double lat1, double lon1, double lat2, double lon2) {
    const r = 3440.065;
    final dlat = (lat2 - lat1) * math.pi / 180;
    final dlon = (lon2 - lon1) * math.pi / 180;
    final a = math.pow(math.sin(dlat / 2), 2) +
        math.cos(lat1 * math.pi / 180) *
            math.cos(lat2 * math.pi / 180) *
            math.pow(math.sin(dlon / 2), 2);
    return 2 * r * math.asin(math.sqrt(a.toDouble()));
  }

  static double _bearingDeg(
      double lat1, double lon1, double lat2, double lon2) {
    final rlat1 = lat1 * math.pi / 180;
    final rlat2 = lat2 * math.pi / 180;
    final dlon = (lon2 - lon1) * math.pi / 180;
    final y = math.sin(dlon) * math.cos(rlat2);
    final x = math.cos(rlat1) * math.sin(rlat2) -
        math.sin(rlat1) * math.cos(rlat2) * math.cos(dlon);
    return (math.atan2(y, x) * 180 / math.pi + 360) % 360;
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _openSkyClient.dispose();
    _airLabsClient.dispose();
    _routeService?.dispose();
    settings.removeListener(_onSettingsChanged);
    super.dispose();
  }
}
