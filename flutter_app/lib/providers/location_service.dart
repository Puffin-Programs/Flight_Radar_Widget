// providers/location_service.dart
// Wraps geolocator 11.x with permission handling and fallback.
// Uses direct parameters for getCurrentPosition() as required by v11 API.

import 'dart:async';
import 'package:geolocator/geolocator.dart';

class LocationResult {
  final double latitude;
  final double longitude;
  final double? accuracyMetres;
  final LocationResultStatus status;
  final String? errorMessage;

  const LocationResult._({
    required this.latitude,
    required this.longitude,
    this.accuracyMetres,
    required this.status,
    this.errorMessage,
  });

  factory LocationResult.success(Position position) => LocationResult._(
        latitude: position.latitude,
        longitude: position.longitude,
        accuracyMetres: position.accuracy,
        status: LocationResultStatus.success,
      );

  factory LocationResult.error(LocationResultStatus status, String message) =>
      LocationResult._(
        latitude: 0,
        longitude: 0,
        status: status,
        errorMessage: message,
      );

  bool get isSuccess => status == LocationResultStatus.success;

  String get accuracyLabel {
    if (accuracyMetres == null) return '';
    if (accuracyMetres! < 1000) return '±${accuracyMetres!.toStringAsFixed(0)} m';
    return '±${(accuracyMetres! / 1000).toStringAsFixed(1)} km';
  }
}

enum LocationResultStatus {
  success,
  permissionDenied,
  permissionDeniedForever,
  serviceDisabled,
  timeout,
  unavailable,
}

class LocationService {
  static Future<LocationResult> getCurrentLocation() async {
    // 1. Check whether location services are enabled at the OS level
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      return LocationResult.error(
        LocationResultStatus.serviceDisabled,
        'Location services are disabled. Enable them in System Settings → Privacy & Security → Location Services.',
      );
    }

    // 2. Check / request permission
    LocationPermission permission = await Geolocator.checkPermission();

    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        return LocationResult.error(
          LocationResultStatus.permissionDenied,
          'Location permission was denied. Tap "Use my location" again and allow access when prompted.',
        );
      }
    }

    if (permission == LocationPermission.deniedForever) {
      return LocationResult.error(
        LocationResultStatus.permissionDeniedForever,
        'Location permission is permanently denied. Enable it in System Settings → Privacy & Security → Location Services → flight_radar_widget.',
      );
    }

    // 3. Fetch position — geolocator 11.x API uses direct parameters
    try {
      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 15),
      );
      return LocationResult.success(position);
    } on LocationServiceDisabledException {
      return LocationResult.error(
        LocationResultStatus.serviceDisabled,
        'Location services were disabled while fetching position.',
      );
    } on TimeoutException {
      // High accuracy timed out — retry with lower accuracy
      try {
        final position = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.low,
          timeLimit: const Duration(seconds: 10),
        );
        return LocationResult.success(position);
      } catch (e) {
        return LocationResult.error(
          LocationResultStatus.timeout,
          'Location request timed out. Check that Wi-Fi or GPS is available.',
        );
      }
    } catch (e) {
      return LocationResult.error(
        LocationResultStatus.unavailable,
        'Could not determine location: ${e.toString()}',
      );
    }
  }

  static Future<bool> hasPermission() async {
    final permission = await Geolocator.checkPermission();
    return permission == LocationPermission.always ||
        permission == LocationPermission.whileInUse;
  }

  static Future<void> openSettings() async {
    await Geolocator.openLocationSettings();
  }
}
