// providers/route_enrichment.dart
//
// Multi-source route enrichment — tries sources in priority order:
//
//   1. adsbdb.com  — no key, no rate limit stated, richest data
//      GET https://api.adsbdb.com/v0/callsign/{CALLSIGN}
//      Returns full airport objects with IATA/ICAO codes, name, municipality.
//      Route data by David Taylor (Edinburgh) & Jim Mason (Glasgow).
//
//   2. hexdb.io    — no key, simple plain-text IATA route endpoint
//      GET https://hexdb.io/callsign-route-iata?callsign={CALLSIGN}
//      Returns e.g. "EDI-LHR" directly as text.
//
//   3. OpenSky     — authenticated, slower, less complete
//      GET https://opensky-network.org/api/routes?callsign={CALLSIGN}
//      Returns ICAO codes only, requires conversion.
//
// Callsign normalisation strips trailing non-numeric characters added by
// ADS-B transponders (e.g. EZY351Q → EZY351) before querying each source.
//
// All results are cached for the session. fire-and-forget calls via enrichAll().

import 'dart:convert';
import '../utils/logger.dart';
import 'package:http/http.dart' as http;
import '../models/aircraft.dart' show icaoToIata;

// =========================================================
// Route data model
// =========================================================

class AirportInfo {
  final String icaoCode;
  final String iataCode;
  final String name;
  final String municipality;
  final String countryName;

  const AirportInfo({
    required this.icaoCode,
    required this.iataCode,
    required this.name,
    required this.municipality,
    required this.countryName,
  });

  /// Short display string: "EDI" or if IATA missing, "EGPH"
  String get displayCode => iataCode.isNotEmpty ? iataCode : icaoCode;

  factory AirportInfo.fromAdsbdb(Map<String, dynamic> json) {
    return AirportInfo(
      icaoCode:    (json['icao_code']    as String? ?? '').trim(),
      iataCode:    (json['iata_code']    as String? ?? '').trim(),
      name:        (json['name']         as String? ?? '').trim(),
      municipality:(json['municipality'] as String? ?? '').trim(),
      countryName: (json['country_name'] as String? ?? '').trim(),
    );
  }
}

/// Confidence level of the route data.
/// Historical lookups by callsign suffix are inherently unreliable for
/// carriers that rotate suffixes daily (EasyJet, Ryanair, TUI etc).
enum RouteConfidence {
  /// Real-time flight plan data — not yet implemented (requires paid API)
  realtime,
  /// adsbdb matched the exact callsign — likely correct for stable callsigns
  historical,
  /// adsbdb matched after stripping the suffix — less certain
  historicalStripped,
  /// hexdb or OpenSky fallback — lowest confidence
  fallback,
}

class RouteInfo {
  final String callsign;
  final String? originIata;
  final String? destinationIata;
  final AirportInfo? originFull;
  final AirportInfo? destinationFull;
  final String? airlineName;
  final String? source;
  final RouteConfidence confidence;

  const RouteInfo({
    required this.callsign,
    this.originIata,
    this.destinationIata,
    this.originFull,
    this.destinationFull,
    this.airlineName,
    this.source,
    this.confidence = RouteConfidence.historical,
  });

  /// Display string e.g. "EDI → LHR"
  String? get displayRoute {
    final o = originIata;
    final d = destinationIata;
    if (o != null && o.isNotEmpty && d != null && d.isNotEmpty) {
      return '$o → $d';
    }
    return null;
  }

  /// Full display e.g. "Edinburgh → London Heathrow"
  String? get fullRoute {
    final o = originFull?.name ?? originFull?.municipality;
    final d = destinationFull?.name ?? destinationFull?.municipality;
    if (o != null && d != null) return '$o → $d';
    return null;
  }

  /// Short label shown in the UI to indicate data quality
  String get confidenceLabel {
    switch (confidence) {
      case RouteConfidence.realtime:          return 'live';
      case RouteConfidence.historical:        return 'sched';
      case RouteConfidence.historicalStripped:return 'approx';
      case RouteConfidence.fallback:          return 'est';
    }
  }

  /// Tooltip explaining what the confidence label means
  String get confidenceTooltip {
    switch (confidence) {
      case RouteConfidence.realtime:
        return 'Real-time flight plan data';
      case RouteConfidence.historical:
        return 'Scheduled route — reliable for regular services';
      case RouteConfidence.historicalStripped:
        return 'Approximate — callsign suffix stripped; may differ for '
               'low-cost carriers that rotate suffixes daily';
      case RouteConfidence.fallback:
        return 'Estimated — from secondary source; treat with caution';
    }
  }
}

// =========================================================
// Token cache (for OpenSky fallback)
// =========================================================

class _Token {
  final String value;
  final DateTime expiresAt;
  _Token(this.value, this.expiresAt);
  bool get isValid =>
      DateTime.now().isBefore(expiresAt.subtract(const Duration(seconds: 60)));
}

// =========================================================
// Service
// =========================================================

class RouteEnrichmentService {
  final http.Client _client;
  final String? _openSkyClientId;
  final String? _openSkyClientSecret;

  final Map<String, RouteInfo> _cache   = {};
  final Set<String>            _inflight = {};
  final Set<String>            _failed   = {};

  _Token? _openSkyToken;

  static const _adsbdbBase  = 'https://api.adsbdb.com/v0';
  static const _hexdbBase   = 'https://hexdb.io';
  static const _openSkyBase = 'https://opensky-network.org/api';
  static const _tokenUrl    =
      'https://auth.opensky-network.org/auth/realms/opensky-network'
      '/protocol/openid-connect/token';

  RouteEnrichmentService({
    String? clientId,
    String? clientSecret,
    http.Client? client,
  })  : _openSkyClientId     = clientId,
        _openSkyClientSecret = clientSecret,
        _client              = client ?? http.Client();

  RouteInfo? getCached(String callsign) =>
      _cache[callsign.trim().toUpperCase()];

  /// Kick off background lookups for all callsigns not already known.
  void enrichAll(Iterable<String?> callsigns) {
    for (final cs in callsigns) {
      if (cs == null) continue;
      final key = cs.trim().toUpperCase();
      if (key.isEmpty)            continue;
      if (_cache.containsKey(key)) continue;
      if (_inflight.contains(key)) continue;
      if (_failed.contains(key))  continue;
      _inflight.add(key);
      _fetchOne(key);
    }
  }

  // =========================================================
  // Callsign normalisation
  // =========================================================

  /// Returns candidates to try, from most-specific to least.
  /// EZY351Q → [EZY351Q, EZY351]
  /// TOM23V  → [TOM23V,  TOM23]
  List<String> _candidates(String callsign) {
    final results = <String>[callsign];
    final firstDigit = callsign.indexOf(RegExp(r'[0-9]'));
    if (firstDigit < 0) return results;

    final prefix     = callsign.substring(0, firstDigit);
    final numPart    = callsign.substring(firstDigit);
    final digitsOnly = numPart.replaceAll(RegExp(r'[^0-9]'), '');

    if (digitsOnly.isNotEmpty) {
      final stripped = prefix + digitsOnly;
      if (stripped != callsign && !results.contains(stripped)) {
        results.add(stripped);
      }
    }

    // Also try removing just the last letter
    if (callsign.length > 1 &&
        RegExp(r'[A-Z]').hasMatch(callsign[callsign.length - 1])) {
      final oneLess = callsign.substring(0, callsign.length - 1);
      if (!results.contains(oneLess)) results.add(oneLess);
    }

    return results;
  }

  // =========================================================
  // Main fetch orchestrator
  // =========================================================

  Future<void> _fetchOne(String callsign) async {
    try {
      final candidates = _candidates(callsign);
      RouteInfo? result;

      for (final candidate in candidates) {
        // Source 1: adsbdb.com — richest data, no auth needed
        result = await _tryAdsbdb(callsign, candidate);
        if (result != null) break;

        // Source 2: hexdb.io — simple IATA route, no auth needed
        result = await _tryHexdb(callsign, candidate);
        if (result != null) break;

        // Source 3: OpenSky routes — slower, ICAO codes only
        result = await _tryOpenSky(callsign, candidate);
        if (result != null) break;
      }

      if (result != null) {
        _cache[callsign] = result;
        RadarLogger.log('[Route] $callsign → ${result.displayRoute ?? "no route"}'
            ' [${result.source}]');
      } else {
        RadarLogger.log('[Route] $callsign → no route found in any source');
        _failed.add(callsign);
      }
    } catch (e) {
      RadarLogger.log('[Route] $callsign error: $e');
    } finally {
      _inflight.remove(callsign);
    }
  }

  // =========================================================
  // Source 1: adsbdb.com
  // =========================================================

  Future<RouteInfo?> _tryAdsbdb(String callsign, String candidate) async {
    try {
      final uri = Uri.parse('$_adsbdbBase/callsign/$candidate');
      final response = await _client.get(uri,
          headers: {'User-Agent': 'FlightRadarWidget/1.0'})
          .timeout(const Duration(seconds: 10));

      if (response.statusCode == 404) return null;
      if (response.statusCode != 200) return null;

      final body = json.decode(response.body) as Map<String, dynamic>;
      final resp = body['response'] as Map<String, dynamic>?;
      if (resp == null) return null;

      final flightroute = resp['flightroute'] as Map<String, dynamic>?;
      if (flightroute == null) return null;

      final originJson      = flightroute['origin']      as Map<String, dynamic>?;
      final destinationJson = flightroute['destination'] as Map<String, dynamic>?;
      if (originJson == null || destinationJson == null) return null;

      final origin      = AirportInfo.fromAdsbdb(originJson);
      final destination = AirportInfo.fromAdsbdb(destinationJson);

      if (origin.displayCode.isEmpty || destination.displayCode.isEmpty) {
        return null;
      }

      final airline = flightroute['airline'] as Map<String, dynamic>?;
      final airlineName = airline?['name'] as String?;

      return RouteInfo(
        callsign:         callsign,
        originIata:       origin.displayCode,
        destinationIata:  destination.displayCode,
        originFull:       origin,
        destinationFull:  destination,
        airlineName:      airlineName,
        source:           'adsbdb',
        confidence:       candidate == callsign
            ? RouteConfidence.historical
            : RouteConfidence.historicalStripped,
      );
    } catch (_) {
      return null;
    }
  }

  // =========================================================
  // Source 2: hexdb.io
  // =========================================================

  Future<RouteInfo?> _tryHexdb(String callsign, String candidate) async {
    try {
      // hexdb returns plain text like "EDI-LHR"
      final uri = Uri.parse(
          '$_hexdbBase/callsign-route-iata?callsign=$candidate');
      final response = await _client.get(uri)
          .timeout(const Duration(seconds: 8));

      if (response.statusCode != 200) return null;

      final text = response.body.trim();
      if (text.isEmpty || !text.contains('-')) return null;
      // Some error responses come back as JSON strings
      if (text.startsWith('{') || text.startsWith('[')) return null;

      final parts = text.split('-');
      if (parts.length < 2) return null;

      final origin      = parts[0].trim().toUpperCase();
      final destination = parts[1].trim().toUpperCase();
      if (origin.isEmpty || destination.isEmpty) return null;

      return RouteInfo(
        callsign:        callsign,
        originIata:      origin,
        destinationIata: destination,
        source:          'hexdb',
        confidence:      RouteConfidence.fallback,
      );
    } catch (_) {
      return null;
    }
  }

  // =========================================================
  // Source 3: OpenSky routes (fallback)
  // =========================================================

  Future<RouteInfo?> _tryOpenSky(String callsign, String candidate) async {
    try {
      final headers = await _openSkyAuthHeaders();
      final uri = Uri.parse(
          '$_openSkyBase/routes?callsign=$candidate');
      final response = await _client.get(uri, headers: headers)
          .timeout(const Duration(seconds: 12));

      if (response.statusCode != 200) return null;

      final data  = json.decode(response.body) as Map<String, dynamic>;
      final route = data['route'] as List<dynamic>?;
      if (route == null || route.length < 2) return null;

      final originIcao = route.first  as String?;
      final destIcao   = route.last   as String?;
      if (originIcao == null || destIcao == null) return null;

      final originIata = icaoToIata(originIcao) ?? originIcao;
      final destIata   = icaoToIata(destIcao)   ?? destIcao;

      return RouteInfo(
        callsign:        callsign,
        originIata:      originIata,
        destinationIata: destIata,
        source:          'opensky',
        confidence:      RouteConfidence.fallback,
      );
    } catch (_) {
      return null;
    }
  }

  // =========================================================
  // OpenSky OAuth2 token
  // =========================================================

  Future<Map<String, String>> _openSkyAuthHeaders() async {
    final hasCredentials = _openSkyClientId != null &&
        _openSkyClientId!.trim().isNotEmpty &&
        _openSkyClientSecret != null &&
        _openSkyClientSecret!.trim().isNotEmpty;

    if (!hasCredentials) return {};

    if (_openSkyToken != null && _openSkyToken!.isValid) {
      return {'Authorization': 'Bearer ${_openSkyToken!.value}'};
    }

    try {
      final response = await _client.post(
        Uri.parse(_tokenUrl),
        headers: {'Content-Type': 'application/x-www-form-urlencoded'},
        body: {
          'grant_type':    'client_credentials',
          'client_id':     _openSkyClientId!.trim(),
          'client_secret': _openSkyClientSecret!.trim(),
        },
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final body      = json.decode(response.body) as Map<String, dynamic>;
        final token     = body['access_token'] as String?;
        final expiresIn = (body['expires_in'] as num?)?.toInt() ?? 300;
        if (token != null && token.isNotEmpty) {
          _openSkyToken = _Token(
            token,
            DateTime.now().add(Duration(seconds: expiresIn)),
          );
          return {'Authorization': 'Bearer $token'};
        }
      }
    } catch (_) {}

    return {};
  }

  void dispose() => _client.close();
}
