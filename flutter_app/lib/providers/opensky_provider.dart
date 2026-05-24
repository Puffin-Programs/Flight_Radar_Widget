// providers/opensky_provider.dart
// OpenSky Network REST client — OAuth2 client credentials flow.

import 'dart:convert';
import '../utils/logger.dart';
import 'dart:math' as math;
import 'package:http/http.dart' as http;
import '../models/aircraft.dart';

// =========================================================
// OAuth2 token manager
// =========================================================

class _OAuthToken {
  final String accessToken;
  final DateTime expiresAt;
  _OAuthToken({required this.accessToken, required this.expiresAt});
  bool get needsRefresh =>
      DateTime.now().isAfter(expiresAt.subtract(const Duration(seconds: 60)));
}

class _TokenManager {
  static const _tokenUrl =
      'https://auth.opensky-network.org/auth/realms/opensky-network'
      '/protocol/openid-connect/token';

  final http.Client _client;
  _OAuthToken? _cached;

  _TokenManager(this._client);

  Future<String> getToken(String clientId, String clientSecret) async {
    if (_cached != null && !_cached!.needsRefresh) {
      return _cached!.accessToken;
    }

    // Log exactly what we're sending to help diagnose auth failures
    final sanitisedId = clientId.trim();
    RadarLogger.log('[OpenSky] Requesting token for clientId: "$sanitisedId" '
        '(length: ${sanitisedId.length})');

    final response = await _client.post(
      Uri.parse(_tokenUrl),
      headers: {'Content-Type': 'application/x-www-form-urlencoded'},
      body: {
        'grant_type': 'client_credentials',
        'client_id': sanitisedId,
        'client_secret': clientSecret.trim(),
      },
    ).timeout(const Duration(seconds: 15));

    RadarLogger.log('[OpenSky] Token endpoint status: ${response.statusCode}');

    if (response.statusCode == 401 || response.statusCode == 400) {
      // Log the response body — it often contains the specific error reason
      String detail = '';
      try {
        final body = json.decode(response.body) as Map<String, dynamic>;
        detail = body['error_description'] ?? body['error'] ?? response.body;
      } catch (_) {
        detail = response.body;
      }
      RadarLogger.log('[OpenSky] Auth error detail: $detail');
      throw Exception(
        'OpenSky authentication failed ($detail). '
        'Check your Client ID and Secret in Settings — '
        'verify the exact value shown on the OpenSky Account → API Clients page.',
      );
    }

    if (response.statusCode != 200) {
      throw Exception(
          'OpenSky token endpoint returned HTTP ${response.statusCode}');
    }

    final data = json.decode(response.body) as Map<String, dynamic>;
    final token = data['access_token'] as String?;
    final expiresIn = (data['expires_in'] as num?)?.toInt() ?? 300;

    if (token == null || token.isEmpty) {
      throw Exception('OpenSky returned an empty access token');
    }

    RadarLogger.log('[OpenSky] Token acquired, expires in ${expiresIn}s');
    _cached = _OAuthToken(
      accessToken: token,
      expiresAt: DateTime.now().add(Duration(seconds: expiresIn)),
    );
    return token;
  }

  void invalidate() => _cached = null;
}

// =========================================================
// OpenSky client
// =========================================================

class OpenSkyClient {
  final http.Client _client;
  final _TokenManager _tokenManager;

  static const _baseUrl = 'https://opensky-network.org/api';
  static const _timeout = Duration(seconds: 20);

  OpenSkyClient()
      : _client = http.Client(),
        _tokenManager = _TokenManager(http.Client());

  Future<List<Aircraft>> fetchInRadius({
    required double centerLat,
    required double centerLon,
    required double radiusNm,
    String? clientId,
    String? clientSecret,
  }) async {
    final bbox = _boundingBox(centerLat, centerLon, radiusNm);

    final uri = Uri.parse(
      '$_baseUrl/states/all'
      '?lamin=${bbox['minLat']!.toStringAsFixed(4)}'
      '&lamax=${bbox['maxLat']!.toStringAsFixed(4)}'
      '&lomin=${bbox['minLon']!.toStringAsFixed(4)}'
      '&lomax=${bbox['maxLon']!.toStringAsFixed(4)}',
    );

    final headers = <String, String>{};
    final hasCredentials = clientId != null &&
        clientId.trim().isNotEmpty &&
        clientSecret != null &&
        clientSecret.trim().isNotEmpty;

    if (hasCredentials) {
      final token = await _tokenManager.getToken(clientId!, clientSecret!);
      headers['Authorization'] = 'Bearer $token';
      RadarLogger.log('[OpenSky] Using authenticated request');
    } else {
      RadarLogger.log('[OpenSky] Using anonymous request (no credentials)');
    }

    final response =
        await _client.get(uri, headers: headers).timeout(_timeout);

    RadarLogger.log('[OpenSky] States endpoint status: ${response.statusCode}');

    if (response.statusCode == 429) {
      final mode = hasCredentials
          ? 'authenticated — 4 000 calls/day'
          : 'anonymous — 400 calls/day';
      throw Exception(
        'OpenSky rate limit reached ($mode). '
        '${hasCredentials ? 'Increase the refresh interval.' : 'Add API credentials in Settings or increase the refresh interval.'}',
      );
    }
    if (response.statusCode == 401) {
      _tokenManager.invalidate();
      throw Exception(
        'OpenSky authentication failed — check your Client ID and Secret in Settings.',
      );
    }
    if (response.statusCode != 200) {
      throw Exception('OpenSky returned HTTP ${response.statusCode}');
    }

    final data = json.decode(response.body) as Map<String, dynamic>;
    final states = data['states'] as List<dynamic>?;
    if (states == null || states.isEmpty) return [];

    final List<Aircraft> result = [];
    for (final sv in states) {
      final aircraft = _parseStateVector(sv as List<dynamic>);
      if (aircraft == null) continue;
      final dist =
          _haversineNm(centerLat, centerLon, aircraft.radarY, aircraft.radarX);
      if (dist > radiusNm) continue;
      result.add(aircraft);
    }

    RadarLogger.log('[OpenSky] Returned ${result.length} aircraft within ${radiusNm.toStringAsFixed(0)} nm');
    return result;
  }

  Aircraft? _parseStateVector(List<dynamic> sv) {
    try {
      final icao24 = sv[0] as String?;
      if (icao24 == null || icao24.isEmpty) return null;
      final lon = (sv[5] as num?)?.toDouble();
      final lat = (sv[6] as num?)?.toDouble();
      if (lat == null || lon == null) return null;
      if (lat == 0.0 && lon == 0.0) return null;
      final rawCallsign = (sv[1] as String?)?.trim();
      final callsign = (rawCallsign?.isEmpty ?? true) ? null : rawCallsign;
      final altM = (sv[7] as num?)?.toDouble();
      final altFt = altM != null ? altM * 3.28084 : null;
      final onGround = sv[8] as bool? ?? false;
      final speedMs = (sv[9] as num?)?.toDouble();
      final speedKts = speedMs != null ? speedMs * 1.94384 : null;
      final heading = (sv[10] as num?)?.toDouble();
      final vrateMs = (sv[11] as num?)?.toDouble();
      final vrateFpm = vrateMs != null ? vrateMs * 196.85 : null;
      return Aircraft(
        icao24: icao24,
        callsign: callsign,
        tailNumber: null,
        originAirport: null,
        destinationAirport: null,
        radarX: lon,
        radarY: lat,
        distanceNm: 0,
        bearingDeg: 0,
        altitudeFt: altFt,
        headingDeg: heading,
        speedKts: speedKts,
        verticalRateFpm: vrateFpm,
        onGround: onGround,
      );
    } catch (_) {
      return null;
    }
  }

  static Map<String, double> _boundingBox(
      double lat, double lon, double radiusNm) {
    const earthRadiusNm = 3440.065;
    final deltaLat = radiusNm / earthRadiusNm * (180.0 / math.pi);
    final deltaLon =
        deltaLat / math.cos(lat * math.pi / 180.0).clamp(0.001, 1.0);
    return {
      'minLat': (lat - deltaLat).clamp(-90.0, 90.0),
      'maxLat': (lat + deltaLat).clamp(-90.0, 90.0),
      'minLon': lon - deltaLon,
      'maxLon': lon + deltaLon,
    };
  }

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

  void dispose() => _client.close();
}
