// providers/airlabs_provider.dart
// AirLabs real-time flights API client.
// Docs: https://airlabs.co/docs/flights
//
// Free tier: 1,000 calls/month
// Recommended refresh: 15 min (2,880/month) with a paid plan,
//                      or 30 min (1,440/month) on a paid plan.
//
// Key advantage over OpenSky + route enrichment:
//   dep_iata, arr_iata, reg_number, aircraft_icao all come in one call —
//   no separate route lookups needed.
//
// API endpoint:
//   GET https://airlabs.co/api/v9/flights
//       ?api_key=YOUR_KEY
//       &bbox=lat_sw,lng_sw,lat_ne,lng_ne
//
// Response fields used:
//   hex           ICAO24 address
//   flight_iata   IATA callsign  (e.g. "EZY351")
//   flight_icao   ICAO callsign  (e.g. "EZY351")
//   reg_number    Registration / tail number (e.g. "G-EZTS")
//   dep_iata      Departure airport IATA code
//   arr_iata      Arrival airport IATA code
//   dep_icao      Departure airport ICAO code
//   arr_icao      Arrival airport ICAO code
//   lat / lng     Position
//   alt           Altitude in metres
//   dir           True track degrees
//   speed         Ground speed in km/h
//   v_speed       Vertical speed in m/s
//   status        "en-route" | "landed" | "scheduled" | etc.
//   aircraft_icao Aircraft type (e.g. "B738")

import 'dart:convert';
import '../utils/logger.dart';
import 'dart:math' as math;
import 'package:http/http.dart' as http;
import '../models/aircraft.dart';

class AirLabsClient {
  final http.Client _client;
  static const _baseUrl = 'https://airlabs.co/api/v9';
  static const _timeout = Duration(seconds: 20);

  AirLabsClient() : _client = http.Client();

  Future<List<Aircraft>> fetchInRadius({
    required double centerLat,
    required double centerLon,
    required double radiusNm,
    required String apiKey,
  }) async {
    if (apiKey.trim().isEmpty) {
      throw Exception('AirLabs API key is required. Add it in Settings.');
    }

    final bbox = _boundingBox(centerLat, centerLon, radiusNm);

    // AirLabs bbox format: lat_sw,lng_sw,lat_ne,lng_ne
    final uri = Uri.parse(
      '$_baseUrl/flights'
      '?api_key=${apiKey.trim()}'
      '&bbox=${bbox['minLat']!.toStringAsFixed(4)}'
      ',${bbox['minLon']!.toStringAsFixed(4)}'
      ',${bbox['maxLat']!.toStringAsFixed(4)}'
      ',${bbox['maxLon']!.toStringAsFixed(4)}',
    );

    RadarLogger.log('[AirLabs] Fetching flights in radius ${radiusNm.toStringAsFixed(0)} nm');
    final response = await _client.get(uri).timeout(_timeout);
    RadarLogger.log('[AirLabs] Status: ${response.statusCode}');

    if (response.statusCode == 401 || response.statusCode == 403) {
      throw Exception(
        'AirLabs authentication failed — check your API key in Settings.',
      );
    }
    if (response.statusCode == 429) {
      throw Exception(
        'AirLabs rate limit reached. Reduce the refresh interval or upgrade your plan.',
      );
    }
    if (response.statusCode != 200) {
      throw Exception('AirLabs returned HTTP ${response.statusCode}');
    }

    final body = json.decode(response.body) as Map<String, dynamic>;

    // AirLabs wraps results in { "response": [...], "error": null }
    if (body.containsKey('error') && body['error'] != null) {
      final err = body['error'] as Map<String, dynamic>?;
      throw Exception('AirLabs error: ${err?['message'] ?? body['error']}');
    }

    final flights = body['response'] as List<dynamic>?;
    if (flights == null || flights.isEmpty) return [];

    final List<Aircraft> result = [];
    for (final f in flights) {
      final aircraft = _parse(f as Map<String, dynamic>);
      if (aircraft == null) continue;
      // Secondary circular filter
      final dist = _haversineNm(centerLat, centerLon, aircraft.radarY, aircraft.radarX);
      if (dist > radiusNm) continue;
      result.add(aircraft);
    }

    RadarLogger.log('[AirLabs] Returned ${result.length} aircraft within ${radiusNm.toStringAsFixed(0)} nm');
    return result;
  }

  Aircraft? _parse(Map<String, dynamic> f) {
    try {
      final hex = f['hex'] as String?;
      if (hex == null || hex.isEmpty) return null;

      final lat = (f['lat'] as num?)?.toDouble();
      final lon = (f['lng'] as num?)?.toDouble();
      if (lat == null || lon == null) return null;
      if (lat == 0.0 && lon == 0.0) return null;

      // Prefer IATA callsign, fall back to ICAO
      final callsign = (f['flight_iata'] as String?)?.trim().isNotEmpty == true
          ? (f['flight_iata'] as String).trim()
          : (f['flight_icao'] as String?)?.trim();

      final tailNumber = (f['reg_number'] as String?)?.trim();

      // AirLabs provides IATA codes directly — no conversion needed
      final depIata = (f['dep_iata'] as String?)?.trim();
      final arrIata = (f['arr_iata'] as String?)?.trim();
      // Fall back to ICAO if IATA absent
      final depIcao = (f['dep_icao'] as String?)?.trim();
      final arrIcao = (f['arr_icao'] as String?)?.trim();

      final origin      = depIata?.isNotEmpty == true ? depIata : icaoToIata(depIcao);
      final destination = arrIata?.isNotEmpty == true ? arrIata : icaoToIata(arrIcao);

      // AirLabs altitude is in metres
      final altM  = (f['alt'] as num?)?.toDouble();
      final altFt = altM != null ? altM * 3.28084 : null;

      // Speed in km/h → knots
      final speedKmh = (f['speed'] as num?)?.toDouble();
      final speedKts = speedKmh != null ? speedKmh * 0.539957 : null;

      final heading = (f['dir'] as num?)?.toDouble();

      // v_speed in m/s → ft/min
      final vspeedMs  = (f['v_speed'] as num?)?.toDouble();
      final vspeedFpm = vspeedMs != null ? vspeedMs * 196.85 : null;

      final status    = (f['status'] as String?)?.toLowerCase();
      final onGround  = status == 'landed' || status == 'on_ground';

      // Store raw lat/lon in radarX/Y — RadarViewModel will project them
      return Aircraft(
        icao24:           hex.toLowerCase(),
        callsign:         callsign?.isEmpty ?? true ? null : callsign,
        tailNumber:       tailNumber?.isEmpty ?? true ? null : tailNumber,
        originAirport:    origin?.isEmpty ?? true ? null : origin,
        destinationAirport: destination?.isEmpty ?? true ? null : destination,
        radarX:           lon,
        radarY:           lat,
        distanceNm:       0,
        bearingDeg:       0,
        altitudeFt:       altFt,
        headingDeg:       heading,
        speedKts:         speedKts,
        verticalRateFpm:  vspeedFpm,
        onGround:         onGround,
      );
    } catch (e) {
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
